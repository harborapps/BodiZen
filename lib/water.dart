import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'common.dart';
import 'health_common.dart';
import 'planner.dart';
import 'review.dart';
import 'store.dart';
import 'theme.dart';

const _mlPerOz = 29.5735;

/// Water per day: {"YYYY-MM-DD": [ml, ml, ...]}.
Map<String, List<int>> loadWater(Store p) {
  final m = readMap(p, 'water');
  return {for (final e in m.entries) e.key: [for (final v in e.value as List) (v as num).toInt()]};
}

int waterOn(Store p, String day) => (loadWater(p)[day] ?? const <int>[]).fold(0, (a, b) => a + b);
int waterGoal(Store p) => p.getInt('water_goal_ml') ?? 2000;

String waterAmount(Store p, num ml) => metricUnits(p) ? (ml >= 1000 ? '${fmtNum(ml / 1000, 2)} L' : '${ml.round()} ml') : '${(ml / _mlPerOz).round()} oz';

Future<void> askNotifyPermission() async {
  final n = notifier;
  if (kIsWeb || n == null) return;
  await n.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
  await n.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, sound: true);
}

const _waterLines = [
  'A glass of water now keeps you on track.',
  'Quick sip break. Your muscles and focus will thank you.',
  'Time for some water.',
  'Halfway through the day: how is your water going?',
  'Top up your water.',
  'A little water now beats a lot later.',
];

/// Water reminders spread between wake and wind-down times for the next 10 days (ids 5000–5149).
/// Today's are skipped while you are on track, and stop once you reach your goal.
Future<void> scheduleWater(FlutterLocalNotificationsPlugin n, Store p) async {
  if (kIsWeb) return;
  try {
    await cancelSaved(n, p, 'water_nids');
    if (p.getBool('water_rem') != true) return;
    final from = p.getInt('water_from') ?? 8 * 60, to = p.getInt('water_to') ?? 21 * 60, count = (p.getInt('water_n') ?? 6).clamp(1, 12);
    final goal = waterGoal(p), drank = waterOn(p, dayKey(DateTime.now()));
    final now = tz.TZDateTime.now(tz.local);
    final ids = <String>[];
    var id = 5000;
    for (var d = 0; d < 10; d++) {
      final day = DateTime(now.year, now.month, now.day + d);
      for (var k = 0; k < count; k++) {
        final m = count == 1 ? from : from + ((to - from) * k / (count - 1)).round();
        final when = tz.TZDateTime(tz.local, day.year, day.month, day.day, m ~/ 60, m % 60);
        if (!when.isAfter(now)) continue;
        if (d == 0 && (drank >= goal || drank >= goal * (k + 1) / count)) continue;
        await n.zonedSchedule(id, 'Water', _waterLines[(d + k) % _waterLines.length], when, wellnessDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime);
        ids.add('$id');
        id++;
        if (id >= 5150) break;
      }
    }
    await p.setStringList('water_nids', ids);
  } catch (_) {}
}

class WaterPage extends StatefulWidget {
  final Store prefs;
  const WaterPage({super.key, required this.prefs});
  @override
  State<WaterPage> createState() => _WaterPageState();
}

class _WaterPageState extends State<WaterPage> {
  Store get p => widget.prefs;
  bool get metric => metricUnits(p);
  int get glass => metric ? 250 : (8 * _mlPerOz).round();
  int get bottle => metric ? 500 : (16.9 * _mlPerOz).round();

  Future<void> _resched() async {
    final n = notifier;
    if (n != null) await scheduleWater(n, p);
  }

  Future<void> _add(int ml) async {
    final key = dayKey(DateTime.now());
    final all = loadWater(p);
    final before = (all[key] ?? const <int>[]).fold(0, (a, b) => a + b);
    (all[key] ??= []).add(ml);
    final keys = all.keys.toList()..sort();
    for (final k in keys.take(keys.length > 400 ? keys.length - 400 : 0)) {
      all.remove(k);
    }
    await writeMap(p, 'water', all);
    final after = before + ml;
    var note = '';
    if (before < waterGoal(p) && after >= waterGoal(p)) {
      note = 'You reached your water goal today!${tickedNote(await autoTick(p, 'water'))}';
    }
    await _resched();
    if (!mounted) return;
    setState(() {});
    if (note.isNotEmpty) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(note)));
  }

  Future<void> _undo() async {
    final key = dayKey(DateTime.now());
    final all = loadWater(p);
    if ((all[key] ?? const <int>[]).isEmpty) return;
    all[key]!.removeLast();
    await writeMap(p, 'water', all);
    await _resched();
    setState(() {});
  }

  Future<void> _custom() async {
    final c = TextEditingController();
    final v = await showDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Add water'),
              content: TextField(controller: c, autofocus: true, keyboardType: TextInputType.number, decoration: InputDecoration(suffixText: metric ? 'ml' : 'oz')),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                FilledButton(
                    onPressed: () {
                      final x = double.tryParse(c.text.trim().replaceAll(',', '.'));
                      Navigator.pop(ctx, x == null || x <= 0 ? null : (metric ? x : x * _mlPerOz).round());
                    },
                    child: const Text('Add')),
              ],
            ));
    if (v != null && v < 5000) await _add(v);
  }

  Future<void> _setGoal() async {
    final c = TextEditingController(text: metric ? '${waterGoal(p)}' : '${(waterGoal(p) / _mlPerOz).round()}');
    final v = await showDialog<int>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Daily water goal'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: c, keyboardType: TextInputType.number, decoration: InputDecoration(suffixText: metric ? 'ml' : 'oz')),
                const SizedBox(height: 8),
                const Text('Many adults do well with about 2 to 3 litres (68 to 100 oz) a day from drinks, more in heat or when you sweat a lot. If a doctor has given you a fluid limit, use theirs.', style: TextStyle(fontSize: 12, color: Colors.grey)),
              ]),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                FilledButton(
                    onPressed: () {
                      final x = double.tryParse(c.text.trim());
                      Navigator.pop(ctx, x == null || x <= 0 ? null : (metric ? x : x * _mlPerOz).round());
                    },
                    child: const Text('Save')),
              ],
            ));
    if (v == null || v < 250 || v > 8000) return;
    await p.setInt('water_goal_ml', v);
    await _resched();
    setState(() {});
  }

  Future<void> _pickTime(String key, int def) async {
    final m = p.getInt(key) ?? def;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60));
    if (t == null) return;
    await p.setInt(key, t.hour * 60 + t.minute);
    await _resched();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = today0();
    final key = dayKey(t);
    final goal = waterGoal(p);
    final drank = waterOn(p, key);
    final frac = (drank / goal).clamp(0.0, 1.0);
    final week = [for (var i = 6; i >= 0; i--) t.subtract(Duration(days: i))];
    const wd = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final on = p.getBool('water_rem') == true;
    final hit = week.where((d) => waterOn(p, dayKey(d)) >= goal).length;
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('Water', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12),
      Center(
        child: SizedBox(
          width: 190,
          height: 190,
          child: Stack(alignment: Alignment.center, children: [
            SizedBox(width: 190, height: 190, child: CircularProgressIndicator(value: frac, strokeWidth: 14, color: teal, backgroundColor: teal.withValues(alpha: 0.12))),
            Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.water_drop_outlined, color: teal),
              Text(waterAmount(p, drank), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
              TextButton(onPressed: _setGoal, child: Text('of ${waterAmount(p, goal)}')),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 10),
      Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: () => _add(glass), icon: const Icon(Icons.local_drink_outlined), label: Text('Glass (${waterAmount(p, glass)})')),
        FilledButton.tonalIcon(onPressed: () => _add(bottle), icon: const Icon(Icons.sports_bar_outlined), label: Text('Bottle (${waterAmount(p, bottle)})')),
        OutlinedButton(onPressed: _custom, child: const Text('Other amount')),
        if (drank > 0) TextButton.icon(onPressed: _undo, icon: const Icon(Icons.undo, size: 18), label: const Text('Undo last')),
      ]),
      const SizedBox(height: 18),
      sectionTitle('Last 7 days', sub: 'Goal reached on $hit of 7 days. The gold line is your goal.'),
      BarChart(values: [for (final d in week) waterOn(p, dayKey(d)).toDouble()], labels: [for (final d in week) wd[d.weekday - 1]], target: goal.toDouble()),
      const SizedBox(height: 18),
      sectionTitle('Reminders'),
      Card(
        elevation: 0,
        color: cardBg(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Column(children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Remind me to drink water'),
              subtitle: const Text('Skipped while you are on track, and they stop once you reach your goal.'),
              value: on,
              onChanged: kIsWeb
                  ? null
                  : (v) async {
                      await p.setBool('water_rem', v);
                      if (v) await askNotifyPermission();
                      await _resched();
                      setState(() {});
                    },
            ),
            if (kIsWeb) const Text('Reminders work in the Android app.', style: TextStyle(fontSize: 12, color: Colors.grey)),
            if (on) ...[
              ListTile(contentPadding: EdgeInsets.zero, title: const Text('From'), trailing: Text(niceTime(context, p.getInt('water_from') ?? 480)), onTap: () => _pickTime('water_from', 480)),
              ListTile(contentPadding: EdgeInsets.zero, title: const Text('Until'), trailing: Text(niceTime(context, p.getInt('water_to') ?? 1260)), onTap: () => _pickTime('water_to', 1260)),
              Row(children: [
                const Text('Reminders a day'),
                Expanded(
                  child: Slider(
                    min: 2,
                    max: 12,
                    divisions: 10,
                    value: (p.getInt('water_n') ?? 6).clamp(2, 12).toDouble(),
                    label: '${p.getInt('water_n') ?? 6}',
                    onChanged: (v) {
                      p.setInt('water_n', v.round());
                      setState(() {});
                    },
                    onChangeEnd: (_) => _resched(),
                  ),
                ),
                Text('${p.getInt('water_n') ?? 6}'),
              ]),
            ],
          ]),
        ),
      ),
    ]);
  }
}
