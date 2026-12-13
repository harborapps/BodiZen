import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'common.dart';
import 'health_common.dart';
import 'planner.dart';
import 'review.dart';
import 'store.dart';
import 'theme.dart';
import 'water.dart' show askNotifyPermission;

/// A quick stretch you can do at a desk.
class DeskStretch {
  final String name, area, how;
  final int secs;
  const DeskStretch(this.name, this.area, this.how, this.secs);
}

const deskStretches = <DeskStretch>[
  DeskStretch('Chin tucks', 'Neck', 'Sit tall. Glide your chin straight back, making a gentle double chin. Hold 3 seconds, relax. Repeat 8 times.', 40),
  DeskStretch('Side neck stretch', 'Neck', 'Drop your right ear toward your right shoulder, shoulders relaxed. Breathe slowly. Switch sides halfway.', 40),
  DeskStretch('Shoulder rolls', 'Shoulders', 'Lift your shoulders to your ears, roll them back and down. Slow circles, 10 back, 5 forward.', 30),
  DeskStretch('Doorway or seated chest opener', 'Chest', 'Clasp your hands behind your back (or hold the chair), lift your chest and gently squeeze your shoulder blades.', 30),
  DeskStretch('Upper-back reach', 'Upper back', 'Clasp your hands in front, push them away and round your upper back. Breathe into the space between your shoulder blades.', 30),
  DeskStretch('Seated twist', 'Back', 'Sit tall, feet flat. Turn your chest to the right, hand on the chair back. Breathe, then switch sides.', 40),
  DeskStretch('Wrist and forearm stretch', 'Wrists', 'Arm straight in front, palm up. Gently pull your fingers back with the other hand. Then palm down. Both arms.', 40),
  DeskStretch('Seated figure four', 'Hips', 'Rest your right ankle on your left knee. Sit tall and lean forward a little until you feel the hip. Switch sides.', 50),
  DeskStretch('Stand and hip flexor stretch', 'Hips', 'Stand, step one foot back, tuck your hips under and press gently forward. Switch sides.', 50),
  DeskStretch('Calf raises', 'Legs', 'Stand behind your chair. Rise up onto your toes, lower slowly. 15 times. Gets blood moving.', 30),
  DeskStretch('Walk and refill', 'Whole body', 'Walk to refill your water or take the long way somewhere. Look at something far away as you go.', 60),
  DeskStretch('Eye break (20-20-20)', 'Eyes', 'Look at something at least 20 feet (6 m) away for 20 seconds. Blink slowly a few times.', 20),
];

const postureChecks = [
  'Feet flat on the floor, knees about level with your hips.',
  'Screen at eye level, about an arm\'s length away.',
  'Shoulders down and relaxed, not up by your ears.',
  'Back supported. Sit all the way back in the chair.',
  'Elbows near your sides, wrists straight while typing.',
  'Ears over shoulders, not poking forward toward the screen.',
];

DeskStretch stretchFor(int k) => deskStretches[k % deskStretches.length];

/// Break reminders during work hours on chosen days, for the next 10 days (ids 5200–5399).
Future<void> scheduleDesk(FlutterLocalNotificationsPlugin n, Store p) async {
  if (kIsWeb) return;
  try {
    await cancelSaved(n, p, 'desk_nids');
    if (p.getBool('desk_on') != true) return;
    final from = p.getInt('desk_from') ?? 9 * 60, to = p.getInt('desk_to') ?? 17 * 60, every = (p.getInt('desk_every') ?? 45).clamp(20, 180);
    final days = (p.getStringList('desk_days') ?? const ['1', '2', '3', '4', '5']).map(int.parse).toSet();
    final paused = p.getString('desk_pause') ?? '';
    final now = tz.TZDateTime.now(tz.local);
    final ids = <String>[];
    var id = 5200, k = 0;
    for (var d = 0; d < 10 && id < 5400; d++) {
      final day = DateTime(now.year, now.month, now.day + d);
      if (!days.contains(day.weekday) || dayKey(day) == paused) continue;
      for (var m = from + every; m <= to && id < 5400; m += every) {
        final when = tz.TZDateTime(tz.local, day.year, day.month, day.day, m ~/ 60, m % 60);
        if (!when.isAfter(now)) continue;
        final s = stretchFor(k + day.day);
        await n.zonedSchedule(id, 'Stretch break: ${s.name}', '${s.how.split('. ').first}. ${postureChecks[k % postureChecks.length]}', when, wellnessDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime);
        ids.add('$id');
        id++;
        k++;
      }
    }
    await p.setStringList('desk_nids', ids);
  } catch (_) {}
}

/// Saves a finished break and ticks "move" goals.
Future<List<String>> logDeskBreak(Store p) async {
  final l = p.getStringList('desk_log') ?? <String>[];
  l.add(DateTime.now().toIso8601String());
  if (l.length > 3000) l.removeRange(0, l.length - 3000);
  await p.setStringList('desk_log', l);
  return autoTick(p, 'desk');
}

class DeskPage extends StatefulWidget {
  final Store prefs;
  const DeskPage({super.key, required this.prefs});
  @override
  State<DeskPage> createState() => _DeskPageState();
}

class _DeskPageState extends State<DeskPage> {
  Store get p => widget.prefs;

  Future<void> _resched() async {
    final n = notifier;
    if (n != null) await scheduleDesk(n, p);
  }

  Future<void> _pickTime(String key, int def) async {
    final m = p.getInt(key) ?? def;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60));
    if (t == null) return;
    await p.setInt(key, t.hour * 60 + t.minute);
    await _resched();
    setState(() {});
  }

  Future<void> _breakNow() async {
    final k = math.Random().nextInt(deskStretches.length);
    final msg = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => DeskBreakPage(prefs: p, stretch: stretchFor(k), posture: postureChecks[k % postureChecks.length])));
    if (!mounted) return;
    setState(() {});
    if (msg != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final on = p.getBool('desk_on') == true;
    final days = (p.getStringList('desk_days') ?? const ['1', '2', '3', '4', '5']).toSet();
    final every = p.getInt('desk_every') ?? 45;
    final today = dayKey(DateTime.now());
    final paused = p.getString('desk_pause') == today;
    final log = p.getStringList('desk_log') ?? <String>[];
    final todayN = log.where((s) => s.startsWith(today)).length;
    const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('Desk breaks', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      Text(todayN == 0 ? 'Sitting still for hours stiffens your neck, back and hips. A one-minute stretch every so often helps.' : 'Breaks today: $todayN. Nice.', style: const TextStyle(color: Colors.grey)),
      const SizedBox(height: 12),
      FilledButton.icon(onPressed: _breakNow, icon: const Icon(Icons.accessibility_new), label: const Text('Take a break now')),
      const SizedBox(height: 16),
      sectionTitle('Break reminders'),
      Card(
        elevation: 0,
        color: cardBg(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Remind me to stretch'),
              subtitle: const Text('Each reminder suggests one quick stretch and a posture check.'),
              value: on,
              onChanged: kIsWeb
                  ? null
                  : (v) async {
                      await p.setBool('desk_on', v);
                      if (v) await askNotifyPermission();
                      await _resched();
                      setState(() {});
                    },
            ),
            if (kIsWeb) const Text('Reminders work in the Android app. You can still take breaks here.', style: TextStyle(fontSize: 12, color: Colors.grey)),
            if (on) ...[
              const SizedBox(height: 4),
              const Text('Every', style: TextStyle(fontWeight: FontWeight.w600)),
              Wrap(spacing: 6, children: [
                for (final m in const [30, 45, 60, 90])
                  ChoiceChip(
                      label: Text('$m min'),
                      selected: every == m,
                      onSelected: (_) async {
                        await p.setInt('desk_every', m);
                        await _resched();
                        setState(() {});
                      }),
              ]),
              const SizedBox(height: 8),
              const Text('On', style: TextStyle(fontWeight: FontWeight.w600)),
              Wrap(spacing: 4, children: [
                for (var i = 1; i <= 7; i++)
                  FilterChip(
                    label: Text(wd[i - 1]),
                    selected: days.contains('$i'),
                    onSelected: (v) async {
                      final s = {...days};
                      v ? s.add('$i') : s.remove('$i');
                      if (s.isEmpty) return;
                      await p.setStringList('desk_days', s.toList()..sort());
                      await _resched();
                      setState(() {});
                    },
                  ),
              ]),
              ListTile(contentPadding: EdgeInsets.zero, title: const Text('Work starts'), trailing: Text(niceTime(context, p.getInt('desk_from') ?? 540)), onTap: () => _pickTime('desk_from', 540)),
              ListTile(contentPadding: EdgeInsets.zero, title: const Text('Work ends'), trailing: Text(niceTime(context, p.getInt('desk_to') ?? 1020)), onTap: () => _pickTime('desk_to', 1020)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Pause for the rest of today'),
                subtitle: const Text('For a day of meetings or time off. They start again tomorrow.'),
                value: paused,
                onChanged: (v) async {
                  if (v) {
                    await p.setString('desk_pause', today);
                  } else {
                    await p.remove('desk_pause');
                  }
                  await _resched();
                  setState(() {});
                },
              ),
            ],
          ]),
        ),
      ),
      const SizedBox(height: 16),
      sectionTitle('Desk stretches', sub: 'Tap one to do it now.'),
      for (var i = 0; i < deskStretches.length; i++)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(backgroundColor: tint(context, const Color(0xFFE3F2EF)), child: Text('${deskStretches[i].secs}s', style: const TextStyle(fontSize: 11, color: teal))),
          title: Text(deskStretches[i].name),
          subtitle: Text(deskStretches[i].area),
          onTap: () async {
            final msg = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => DeskBreakPage(prefs: p, stretch: deskStretches[i], posture: postureChecks[i % postureChecks.length])));
            if (!mounted) return;
            setState(() {});
            if (msg != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
          },
        ),
    ]);
  }
}

/// One guided break: a stretch with a countdown, then a posture check.
class DeskBreakPage extends StatefulWidget {
  final Store prefs;
  final DeskStretch stretch;
  final String posture;
  const DeskBreakPage({super.key, required this.prefs, required this.stretch, required this.posture});
  @override
  State<DeskBreakPage> createState() => _DeskBreakPageState();
}

class _DeskBreakPageState extends State<DeskBreakPage> {
  Timer? _t;
  late int left = widget.stretch.secs;
  bool running = false;

  void _start() {
    setState(() => running = true);
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => left--);
      if (left <= 0) {
        t.cancel();
        HapticFeedback.heavyImpact();
        setState(() => running = false);
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _done() async {
    final t = await logDeskBreak(widget.prefs);
    if (mounted) Navigator.pop(context, 'Break done. Your back thanks you.${tickedNote(t)}');
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.stretch;
    final frac = 1 - left / s.secs;
    return Scaffold(
      appBar: AppBar(title: const Text('Stretch break')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(s.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        Text(s.area, style: const TextStyle(color: Colors.grey)),
        const SizedBox(height: 12),
        Text(s.how, style: const TextStyle(fontSize: 16, height: 1.45)),
        const SizedBox(height: 20),
        Center(
          child: SizedBox(
            width: 170,
            height: 170,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox(width: 170, height: 170, child: CircularProgressIndicator(value: left <= 0 ? 1 : frac, strokeWidth: 10, color: teal, backgroundColor: teal.withValues(alpha: 0.12))),
              Text(left <= 0 ? 'Done' : '${left}s', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        if (!running && left > 0) FilledButton.icon(onPressed: _start, icon: const Icon(Icons.play_arrow), label: const Text('Start')),
        const SizedBox(height: 16),
        Card(
          elevation: 0,
          color: tint(context, const Color(0xFFF6EEDD)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.chair_alt_outlined, color: teal),
              const SizedBox(width: 10),
              Expanded(child: Text('Posture check: ${widget.posture}', style: const TextStyle(height: 1.4))),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: _done, child: Text(left <= 0 ? 'Finish' : 'I did it')),
        const SizedBox(height: 8),
        const Text('Move gently and stay in a comfortable range. Stop if anything hurts.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey)),
      ]),
    );
  }
}
