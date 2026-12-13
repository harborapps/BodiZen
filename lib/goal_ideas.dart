import 'dart:convert';
import 'package:flutter/material.dart';
import 'onboarding.dart';
import 'planner.dart';
import 'store.dart';
import 'theme.dart';

/// A ready-made body or health goal that can be added with one tap.
class GoalIdea {
  final String title, note, rep; // rep: '' (one time), 'daily', 'weekly', 'days'
  final List<int> rdays; // for rep == 'days', 1=Mon..7=Sun
  final int? days; // for one-time goals that stretch over several days
  final int imp;
  final bool adultOnly;
  final String link; // ticks itself when this happens in the app
  const GoalIdea(this.title, this.note, {this.rep = 'daily', this.rdays = const [], this.days, this.imp = 5, this.adultOnly = false, this.link = ''});
}

class IdeaGroup {
  final String name;
  final IconData icon;
  final List<GoalIdea> ideas;
  const IdeaGroup(this.name, this.icon, this.ideas);
}

const _strength3 = GoalIdea('3 strength workouts a week', 'Any workout from the Fitness tab counts. Rest days in between help muscles grow.', rep: 'days', rdays: [1, 3, 5], imp: 7, link: 'workout');
const _morningStretch = GoalIdea('5-minute morning stretch', 'Neck, shoulders, back and hips, gently, after you get up.', imp: 6);
const _walk = GoalIdea('Walk 20 minutes', 'Any pace that feels good. Outside if you can.', imp: 6);
const _weighIn = GoalIdea('Weigh in once a week', 'Same morning routine each time, then log it under Body. Watch the trend, not single days.', rep: 'weekly', imp: 4, adultOnly: true, link: 'weigh');
const _calm = GoalIdea('One calm minute a day', 'Any pattern on the Breathe tab. Slow breaths, nothing else.', imp: 5, link: 'calm');

const ideaGroups = <IdeaGroup>[
  IdeaGroup('Strength', Icons.fitness_center, [
    _strength3,
    GoalIdea('20 push-ups a day, any style', 'Wall or knee push-ups count. Split them into small sets through the day.'),
    GoalIdea('Build up to a 1-minute plank', 'Practice daily for two weeks. Add 5 to 10 seconds when it feels steady.', rep: '', days: 14),
  ]),
  IdeaGroup('Stretch', Icons.self_improvement, [
    _morningStretch,
    GoalIdea('Loosen tight spots before bed', 'Five minutes on whatever feels tight. The Relief section has ideas for each area.', imp: 4),
    GoalIdea('Touch your toes in 30 days', 'A gentle hamstring and back stretch each day. Never bounce or force it.', rep: '', days: 30, imp: 4),
  ]),
  IdeaGroup('Cardio', Icons.directions_walk, [
    _walk,
    GoalIdea('Take the stairs', 'Every time there is a choice between stairs and a lift.', imp: 3),
    GoalIdea('Two brisk walks or bike rides a week', 'Fast enough that talking takes a little effort, for 30 minutes. Log it with Log cardio in the Tracker.', rep: 'days', rdays: [2, 6], link: 'cardio'),
  ]),
  IdeaGroup('Body', Icons.monitor_weight_outlined, [
    _weighIn,
    GoalIdea('Log waist and hips this week', 'Use a soft tape, relaxed, not pulled tight. Add it under Body.', rep: '', days: 7, imp: 3, adultOnly: true, link: 'measure'),
    GoalIdea('Stand up and move every hour', 'Take a desk break (Health tab). Turn on break reminders so you don\'t have to remember.', imp: 4, link: 'desk'),
    GoalIdea('Check blood pressure twice a week', 'Same time of day, seated and rested. Log it under Health, Blood pressure.', rep: 'days', rdays: [2, 6], imp: 5, adultOnly: true, link: 'bp'),
  ]),
  IdeaGroup('Recovery', Icons.bedtime_outlined, [
    GoalIdea('Lights out on time', 'Muscles repair and energy refills while you sleep.', imp: 6),
    GoalIdea('Drink your daily water', 'Tap a glass on the Health tab each time you drink. Ticks itself when you reach your goal.', imp: 4, link: 'water'),
    GoalIdea('One full rest day a week', 'Rest is part of training. Light walking is fine.', rep: 'weekly', imp: 3),
  ]),
  IdeaGroup('Calm', Icons.spa_outlined, [
    _calm,
    GoalIdea('Box breathing before work', 'Three minutes of box breathing on the Breathe tab to start the day focused.', rep: 'days', rdays: [1, 2, 3, 4, 5], imp: 4, link: 'calm'),
    GoalIdea('4-7-8 breathing at bedtime', 'One or two minutes on the Breathe tab to wind down.', imp: 4, link: 'calm'),
    GoalIdea('A walk without headphones', 'Twenty minutes of just noticing what is around you.', rep: 'weekly', imp: 3),
  ]),
];

int _daysSince(String key) {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day).difference(DateTime.parse(key)).inDays;
}

/// Up to three ideas picked from what the person has (or hasn't) logged, each with the reason.
List<(GoalIdea, String)> pickedForYou(Store p) {
  final out = <(GoalIdea, String)>[];
  final teen = ageGroupFor(p) == 'teen';

  final workouts = (p.getStringList('ex_log') ?? <String>[]).where((d) => _daysSince(d) < 7).length;
  if (workouts == 0) {
    out.add((_strength3, 'No workouts logged this week. A steady rhythm is the best place to start.'));
  } else if (workouts < 3) {
    out.add((_strength3, 'You did $workouts workout${workouts == 1 ? '' : 's'} this week. Three a week builds real strength.'));
  } else {
    out.add((_morningStretch, '$workouts workouts this week, nice. A short daily stretch helps you recover.'));
  }

  if (!teen) {
    String? last;
    try {
      final log = (jsonDecode(p.getString('body_log') ?? '[]') as List).map((e) => Map<String, dynamic>.from(e as Map));
      for (final e in log) {
        if (e['weight_kg'] != null && (last == null || '${e['date']}'.compareTo(last) > 0)) last = '${e['date']}';
      }
    } catch (_) {}
    if (last == null) {
      out.add((_weighIn, 'No weigh-ins yet. A weekly check-in shows the real trend over time.'));
    } else if (_daysSince(last) > 14) {
      out.add((_weighIn, 'Your last weigh-in was ${_daysSince(last)} days ago.'));
    }
  }

  final calm = (p.getStringList('calm_log') ?? <String>[]).where((d) => _daysSince(d) < 7).length;
  if (calm == 0) out.add((_calm, 'No breathing sessions this week. One minute a day takes the edge off stress.'));

  if (out.length < 3) out.add((_walk, 'Walking is the simplest way to move more every day.'));
  return out.take(3).toList();
}

/// Explains what Goals is for and offers one-tap body and health goals.
class GoalIdeas extends StatefulWidget {
  final Store prefs;
  final bool hasGoals;
  final Future<void> Function() onAdded;
  const GoalIdeas({super.key, required this.prefs, required this.hasGoals, required this.onAdded});
  @override
  State<GoalIdeas> createState() => _GoalIdeasState();
}

class _GoalIdeasState extends State<GoalIdeas> {
  int group = 0;

  bool _have(GoalIdea i) => loadGoals(widget.prefs).any((g) => !g.done && g.title == i.title);

  Future<void> _add(GoalIdea i) async {
    await addGoal(widget.prefs, title: i.title, note: i.note, imp: i.imp, rep: i.rep, rdays: i.rdays.isEmpty ? null : List<int>.from(i.rdays), days: i.days, link: i.link);
    await widget.onAdded();
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Added: ${i.title}. Tap it any time to change the days or reminders.')));
  }

  String _when(GoalIdea i) {
    const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    switch (i.rep) {
      case 'daily':
        return 'Every day';
      case 'weekly':
        return 'Once a week';
      case 'days':
        return i.rdays.map((d) => wd[d - 1]).join(', ');
      default:
        return 'Over ${i.days ?? 1} days';
    }
  }

  Widget _tile(GoalIdea i, {String? why}) {
    final have = _have(i);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(i.title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text('${why ?? i.note}\n${_when(i)}${i.link.isEmpty ? '' : '  •  ticks itself'}', style: const TextStyle(height: 1.35)),
      isThreeLine: true,
      trailing: have
          ? const Tooltip(message: 'Already in your goals', child: Icon(Icons.check_circle, color: Color(0xFF21877C)))
          : IconButton.filledTonal(tooltip: 'Add to my goals', icon: const Icon(Icons.add), onPressed: () => _add(i)),
    );
  }

  Widget _how() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
        Text('How Goals works', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        SizedBox(height: 8),
        _Step(Icons.flag_outlined, 'Pick something your body will thank you for: a workout rhythm, a stretch habit, a walk, sleep or a calm minute.'),
        _Step(Icons.event_repeat, 'Make it one day, a few weeks, or repeating days. You get gentle reminders, more for the ones that matter most.'),
        _Step(Icons.check_circle_outline, 'Tick it off each time. Workout, breathing, water, desk-break and weigh-in goals tick themselves when you do them in the app. Missing one day is fine; a streak only resets after two missed days in a row.'),
      ]);

  @override
  Widget build(BuildContext context) {
    final teen = ageGroupFor(widget.prefs) == 'teen';
    final picked = pickedForYou(widget.prefs);
    final g = ideaGroups[group];
    final list = g.ideas.where((i) => !(teen && i.adultOnly)).toList();
    final body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!widget.hasGoals) ...[_how(), const SizedBox(height: 14)],
      const Text('Picked for you', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      const Text('Based on what you have logged this week.', style: TextStyle(fontSize: 12, color: Colors.grey)),
      for (final (i, why) in picked) _tile(i, why: why),
      const SizedBox(height: 10),
      const Text('More ideas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (var k = 0; k < ideaGroups.length; k++)
          ChoiceChip(
            avatar: Icon(ideaGroups[k].icon, size: 18),
            label: Text(ideaGroups[k].name),
            selected: group == k,
            showCheckmark: false,
            onSelected: (_) => setState(() => group = k),
          ),
      ]),
      for (final i in list) _tile(i),
    ]);
    return Card(
      elevation: 0,
      color: tint(context, const Color(0xFFF6EEDD)),
      child: widget.hasGoals
          ? ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              leading: const Icon(Icons.lightbulb_outline),
              title: const Text('Goal ideas for your body', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('Picked from your week, plus more by type'),
              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              children: [body],
            )
          : Padding(padding: const EdgeInsets.all(14), child: body),
    );
  }
}

class _Step extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Step(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: const Color(0xFF21877C)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
        ]),
      );
}
