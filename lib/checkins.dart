import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'common.dart';
import 'desk.dart' show deskStretches;
import 'health_common.dart';
import 'planner.dart';
import 'review.dart';
import 'store.dart';
import 'theme.dart';
import 'trainer.dart';
import 'water.dart' show askNotifyPermission, waterAmount, waterGoal, waterOn;

const _defaultTimes = ['08:00', '12:30', '18:00'];
const maxCheckins = 6;

List<int> checkinTimes(Store p) {
  final l = [for (final s in p.getStringList('ci_times') ?? _defaultTimes) hmToMin(s, -1)].where((m) => m >= 0).toList()..sort();
  return l.take(maxCheckins).toList();
}

String _goalLine(Store p) {
  final t = today0(), key = dayKey(t);
  final open = <String>[];
  for (final g in loadGoals(p)) {
    if (g.done) continue;
    if (g.repeats) {
      if (g.scheduledOn(t) && !g.dones.contains(key)) open.add(g.title);
    } else if (g.start.compareTo(key) <= 0) {
      open.add(g.title);
    }
  }
  if (open.isEmpty) return '';
  return open.length == 1 ? 'One goal left today: ${open.first}.' : '${open.length} goals left today, starting with ${open.first}.';
}

/// What a check-in says: (title, body). Today's are tailored; later days stay general.
(String, String) _message(Store p, String kind, int day, int k) {
  final today = day == 0;
  final plan = PlanDay.fromJson(p.getString('plan_${dayKey(DateTime.now())}'));
  final worked = today && daysSinceWorkout(p) == 0;
  final s = deskStretches[(day * 7 + k) % deskStretches.length];
  switch (kind) {
    case 'plan':
      if (worked) return ('Nice work today', 'Workout done. Finish with a 1-minute stretch: ${s.name.toLowerCase()}.');
      if (today && plan != null) return ('Today: ${plan.focus.title}', '${plan.all.length} exercises, about ${planMinutes(plan)} minutes. Your muscles are rested and ready.');
      return ('Your plan is ready', 'Your trainer picked today\'s focus based on what\'s rested. Open BodiZen to see it.');
    case 'workout':
      if (worked) return ('Recovery time', 'You trained today. A few slow breaths and some water help you recover.');
      return ('Still time to train', today && plan != null ? '${plan.focus.title} takes about ${planMinutes(plan)} minutes. Even half counts.' : 'Even 15 minutes counts. Your plan is waiting.');
    case 'goals':
      final g = today ? _goalLine(p) : '';
      return ('Goal check-in', g.isNotEmpty ? g : 'Take a look at today\'s goals and tick off what you\'ve done.');
    case 'water':
      if (today) {
        final goal = waterGoal(p), drank = waterOn(p, dayKey(DateTime.now()));
        if (drank >= goal) return ('Water goal reached', 'You hit your water goal. Time for a quick stretch: ${s.name.toLowerCase()}.');
        return ('Water break', 'You\'re at ${waterAmount(p, drank)} of ${waterAmount(p, goal)}. A glass now keeps you on track.');
      }
      return ('Water break', 'A glass of water now keeps you on track.');
    case 'breathe':
      return ('One minute to breathe', 'Try box breathing: in 4, hold 4, out 4, hold 4. It resets your focus.');
    default:
      return ('Stretch break', '${s.name}: ${s.how.split('. ').first}.');
  }
}

/// The type of each check-in in a day with [n] slots: first is the plan, last is the workout nudge, the middle rotate.
String _kind(int k, int n, int day, bool waterReminders) {
  if (k == 0) return 'plan';
  if (k == n - 1) return 'workout';
  final mids = ['goals', if (!waterReminders) 'water', 'stretch', 'breathe'];
  return mids[(k - 1 + day) % mids.length];
}

/// Trainer check-ins at the chosen times for the next 10 days (ids 5400–5469).
Future<void> scheduleCheckins(FlutterLocalNotificationsPlugin n, Store p) async {
  if (kIsWeb) return;
  try {
    await cancelSaved(n, p, 'ci_nids');
    if (p.getBool('ci_on') != true) return;
    final times = checkinTimes(p);
    final waterRem = p.getBool('water_rem') == true;
    final now = tz.TZDateTime.now(tz.local);
    final ids = <String>[];
    var id = 5400;
    for (var d = 0; d < 10; d++) {
      final day = DateTime(now.year, now.month, now.day + d);
      for (var k = 0; k < times.length; k++) {
        final m = times[k];
        final when = tz.TZDateTime(tz.local, day.year, day.month, day.day, m ~/ 60, m % 60);
        if (!when.isAfter(now)) continue;
        final (title, body) = _message(p, _kind(k, times.length, d, waterRem), d, k);
        await n.zonedSchedule(id, title, body, when, wellnessDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime);
        ids.add('$id');
        id++;
      }
    }
    await p.setStringList('ci_nids', ids);
  } catch (_) {}
}

Future<void> rescheduleCheckins(Store p) async {
  final n = notifier;
  if (n != null) await scheduleCheckins(n, p);
}

/// Settings for trainer check-ins: on/off, how many (1–6) and the time of each.
class CheckinsPanel extends StatefulWidget {
  final Store prefs;
  const CheckinsPanel({super.key, required this.prefs});
  @override
  State<CheckinsPanel> createState() => _CheckinsPanelState();
}

class _CheckinsPanelState extends State<CheckinsPanel> {
  Store get p => widget.prefs;

  Future<void> _setTimes(List<int> t) async {
    t.sort();
    await p.setStringList('ci_times', [for (final m in t) minToHm(m)]);
    await rescheduleCheckins(p);
    setState(() {});
  }

  Future<void> _edit(int i) async {
    final t = checkinTimes(p);
    final picked = await showTimePicker(context: context, initialTime: TimeOfDay(hour: t[i] ~/ 60, minute: t[i] % 60));
    if (picked == null) return;
    t[i] = picked.hour * 60 + picked.minute;
    await _setTimes(t.toSet().toList());
  }

  Future<void> _count(int n) async {
    var t = checkinTimes(p);
    if (n < t.length) {
      t = t.take(n).toList();
    } else {
      const spread = [480, 750, 1080, 600, 900, 1230]; // 8:00, 12:30, 18:00, 10:00, 15:00, 20:30
      for (final m in spread) {
        if (t.length >= n) break;
        if (!t.contains(m)) t.add(m);
      }
    }
    await _setTimes(t);
  }

  String _label(int k, int n) => switch (k == 0 ? 'plan' : k == n - 1 ? 'workout' : 'mix') {
        'plan' => "Today's plan",
        'workout' => 'Workout nudge',
        _ => 'Goals, water, stretch or breathing',
      };

  @override
  Widget build(BuildContext context) {
    final on = p.getBool('ci_on') == true;
    final t = checkinTimes(p);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Trainer check-ins', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: const Text('Up to 6 a day at times you choose: today\'s plan, a workout nudge, open goals, water, a stretch or a breathing break.'),
        value: on,
        onChanged: kIsWeb
            ? null
            : (v) async {
                await p.setBool('ci_on', v);
                if (v) await askNotifyPermission();
                await rescheduleCheckins(p);
                setState(() {});
              },
      ),
      if (kIsWeb) const Text('Notifications work in the Android app.', style: TextStyle(fontSize: 12, color: Colors.grey)),
      if (on) ...[
        const SizedBox(height: 6),
        const Text('How many a day', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Wrap(spacing: 6, children: [
          for (var n = 1; n <= maxCheckins; n++) ChoiceChip(label: Text('$n'), selected: t.length == n, onSelected: (_) => _count(n)),
        ]),
        const SizedBox(height: 8),
        for (var i = 0; i < t.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(radius: 16, backgroundColor: tint(context, const Color(0xFFE3F2EF)), child: Text('${i + 1}', style: const TextStyle(color: teal, fontWeight: FontWeight.w800))),
            title: Text(niceTime(context, t[i]), style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(_label(i, t.length)),
            trailing: const Icon(Icons.edit_outlined, size: 20),
            onTap: () => _edit(i),
          ),
        const Text('Messages on the day use what you\'ve done so far, so they won\'t nag you about a workout you already finished.', style: TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    ]);
  }
}
