import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'checkins.dart';
import 'common.dart';
import 'exercise.dart';
import 'health_common.dart';
import 'muscle_map.dart';
import 'store.dart';
import 'theme.dart';
import 'tracker.dart';

/// A day's focus for the personal-trainer plan.
class TrainFocus {
  final String id, title;
  final Set<String> muscles;
  const TrainFocus(this.id, this.title, this.muscles);
}

const focuses = <TrainFocus>[
  TrainFocus('push', 'Push Day', {'chest', 'shoulders', 'triceps'}),
  TrainFocus('legs', 'Leg Day', {'quads', 'glutes', 'hamstrings', 'calves', 'adductors'}),
  TrainFocus('pull', 'Pull Day', {'lats', 'traps', 'biceps', 'forearms'}),
  TrainFocus('core', 'Core Day', {'abs', 'obliques', 'lowerback'}),
  TrainFocus('full', 'Full Body', {'chest', 'shoulders', 'quads', 'glutes', 'abs', 'lats', 'hamstrings', 'triceps'}),
];

TrainFocus focusById(String id) => focuses.firstWhere((f) => f.id == id, orElse: () => focuses.last);

/// Equipment that some exercises need. Anything else (mat, wall, towel) is assumed available.
const equipmentTags = <String, String>{
  'bar': 'Pull-up bar',
  'backpack': 'Backpack with weight',
  'chair': 'Sturdy chair, couch or table',
  'stairs': 'Stairs or a step',
};

String? _needs(Exercise e) {
  final q = e.equipment.toLowerCase();
  if (q.contains('pull-up bar')) return 'bar';
  if (q.contains('backpack')) return 'backpack';
  if (q.contains('chair') || q.contains('couch') || q.contains('table')) return 'chair';
  if (q.startsWith('stair')) return 'stairs';
  return null;
}

Set<String> equipmentHave(Store p) => (p.getStringList('eq_have') ?? const ['chair', 'stairs']).toSet();

/// When each muscle was last worked, from tracked workouts and checked-off exercises (last 21 days).
Map<String, DateTime> lastTrained(Store p) {
  final out = <String, DateTime>{};
  void mark(Set<String> ms, DateTime d) {
    for (final m in ms) {
      final o = out[m];
      if (o == null || d.isAfter(o)) out[m] = d;
    }
  }

  for (final s in loadSessions(p)) {
    final d = DateTime.tryParse(s.date);
    if (d == null) continue;
    for (final it in s.items) {
      final (a, b) = musclesFor(it.ex, it.name);
      mark({...a, ...b}, d);
    }
  }
  final t = today0();
  for (var i = 0; i < 21; i++) {
    final d = t.subtract(Duration(days: i));
    for (final id in p.getStringList('ex_done_${dayKey(d)}') ?? const <String>[]) {
      final (a, b) = musclesFor(id);
      mark({...a, ...b}, d);
    }
  }
  return out;
}

int daysSince(DateTime? d) => d == null ? 99 : today0().difference(DateTime(d.year, d.month, d.day)).inDays;

int? daysSinceWorkout(Store p) {
  final log = p.getStringList('ex_log') ?? const <String>[];
  if (log.isEmpty) return null;
  final last = (List<String>.from(log)..sort()).last;
  return daysSince(DateTime.tryParse(last));
}

/// Focuses ordered from most to least rested.
List<TrainFocus> rankFocuses(Store p) {
  final lt = lastTrained(p);
  final dw = daysSinceWorkout(p);
  double score(TrainFocus f) {
    if (f.id == 'full') return (dw == null || dw >= 4) ? 9.0 : 0.5;
    final v = f.muscles.map((m) => math.min(daysSince(lt[m]), 7)).toList();
    return v.reduce((a, b) => a + b) / v.length;
  }

  final l = List<TrainFocus>.from(focuses);
  l.sort((a, b) => score(b).compareTo(score(a)));
  return l;
}

class PlanDay {
  final TrainFocus focus;
  final List<String> warm, main, cool;
  PlanDay(this.focus, this.warm, this.main, this.cool);
  List<String> get all => [...warm, ...main, ...cool];
  Map<String, dynamic> toJson() => {'f': focus.id, 'w': warm, 'm': main, 'c': cool};
  static PlanDay? fromJson(String? s) {
    if (s == null) return null;
    try {
      final j = jsonDecode(s) as Map;
      List<String> l(String k) => List<String>.from((j[k] ?? const []) as List);
      return PlanDay(focusById('${j['f']}'), l('w'), l('m'), l('c'));
    } catch (_) {
      return null;
    }
  }
}

/// Builds a workout for [f] from the exercise library, respecting body type, teen mode, level and equipment.
PlanDay? buildPlan(List<Exercise> lib, TrainFocus f, {required String? sex, required bool teen, required int level, required Set<String> have, int? seed}) {
  final rng = math.Random(seed);
  final lv = teen ? math.min(level, 1) : level;
  bool ok(Exercise e) {
    final need = _needs(e);
    return e.level <= lv && !(teen && e.cat == 1) && (e.forWho == 'all' || e.forWho == sex) && (need == null || have.contains(need));
  }

  final pool = lib.where(ok).toList()..shuffle(rng);
  Set<String> prim(Exercise e) => musclesFor(e.id).$1;
  Set<String> sec(Exercise e) => musclesFor(e.id).$2;
  final mains = pool.where((e) => (e.cat == 0 || e.cat == 3) && prim(e).intersection(f.muscles).isNotEmpty).toList();
  if (f.id != 'full' && mains.length < 3) return null;
  final want = lv == 0 ? 4 : 5;
  final main = <Exercise>[];
  final covered = <String>{};
  for (final e in mains) {
    if (main.length >= want) break;
    final add = prim(e).intersection(f.muscles).difference(covered);
    if (add.isNotEmpty) {
      main.add(e);
      covered.addAll(prim(e));
    }
  }
  for (final e in mains) {
    if (main.length >= want) break;
    if (!main.contains(e)) main.add(e);
  }
  if (main.isEmpty) return null;
  bool touches(Exercise e) => {...prim(e), ...sec(e)}.intersection(f.muscles).isNotEmpty;
  final warm = pool.where((e) => (e.cat == 4 || (e.cat == 5 && e.level == 0)) && touches(e)).take(1).toList();
  if (warm.isEmpty) warm.addAll(pool.where((e) => e.cat == 5 && e.level == 0).take(1));
  final cool = pool.where((e) => (e.cat == 2 || e.cat == 4) && touches(e) && !warm.contains(e)).take(1).toList();
  return PlanDay(f, [for (final e in warm) e.id], [for (final e in main) e.id], [for (final e in cool) e.id]);
}

String _planKey() => 'plan_${dayKey(DateTime.now())}';

/// Today's plan: saved if already made, otherwise built for the most rested focus.
PlanDay? todaysPlan(Store p, List<Exercise> lib, {required String? sex, required bool teen, required int level}) {
  final saved = PlanDay.fromJson(p.getString(_planKey()));
  final ids = {for (final e in lib) e.id};
  if (saved != null && saved.all.every(ids.contains)) return saved;
  for (final f in rankFocuses(p)) {
    final plan = buildPlan(lib, f, sex: sex, teen: teen, level: level, have: equipmentHave(p), seed: DateTime.now().day * 31 + f.id.hashCode);
    if (plan != null) {
      p.setString(_planKey(), jsonEncode(plan.toJson())).then((_) => rescheduleCheckins(p));
      return plan;
    }
  }
  return null;
}

/// Estimated minutes: about 5 per main exercise, 2 for warm-up and cool-down.
int planMinutes(PlanDay d) => d.main.length * 5 + (d.warm.length + d.cool.length) * 2;

// ---------------------------------------------------------------- UI

const _italicTitle = TextStyle(fontSize: 30, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic, letterSpacing: -0.5);

class TrainerPlanCard extends StatefulWidget {
  final Store prefs;
  final List<Exercise> lib;
  final String? sex;
  final bool teen;
  final int level;
  final void Function(Exercise) onOpen;
  const TrainerPlanCard({super.key, required this.prefs, required this.lib, required this.sex, required this.teen, required this.level, required this.onOpen});
  @override
  State<TrainerPlanCard> createState() => _TrainerPlanCardState();
}

class _TrainerPlanCardState extends State<TrainerPlanCard> {
  Store get p => widget.prefs;
  bool recovery = false;

  Future<void> _save(PlanDay d) async {
    await p.setString(_planKey(), jsonEncode(d.toJson()));
    await rescheduleCheckins(p);
    setState(() {});
  }

  Future<void> _swap(PlanDay cur) async {
    final ranked = rankFocuses(p);
    final start = ranked.indexWhere((f) => f.id == cur.focus.id);
    for (var k = 1; k <= ranked.length; k++) {
      final f = ranked[(start + k) % ranked.length];
      final d = buildPlan(widget.lib, f, sex: widget.sex, teen: widget.teen, level: widget.level, have: equipmentHave(p), seed: DateTime.now().millisecondsSinceEpoch);
      if (d != null) return _save(d);
    }
  }

  Future<void> _shuffle(PlanDay cur) async {
    final d = buildPlan(widget.lib, cur.focus, sex: widget.sex, teen: widget.teen, level: widget.level, have: equipmentHave(p), seed: DateTime.now().millisecondsSinceEpoch);
    if (d != null) await _save(d);
  }

  Future<void> _equipment() async {
    final have = equipmentHave(p);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Your equipment', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic)),
            const Text('Plans only use what you have. A mat, towel, wall or doorway is assumed.', style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 8),
            for (final e in equipmentTags.entries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: have.contains(e.key),
                title: Text(e.value),
                onChanged: (v) => setS(() => v == true ? have.add(e.key) : have.remove(e.key)),
              ),
          ]),
        ),
      ),
    );
    await p.setStringList('eq_have', have.toList()..sort());
    await p.remove(_planKey());
    setState(() {});
  }

  Future<void> _start(PlanDay d, Map<String, Exercise> byId) async {
    final items = [
      for (final id in d.all)
        if (byId[id] != null) TItem(ex: id, name: byId[id]!.name, kind: byId[id]!.seconds > 0 ? 'hold' : 'reps'),
    ];
    final msg = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => LiveWorkoutPage(prefs: p, title: d.focus.title, items: items)));
    if (!mounted) return;
    setState(() {});
    if (msg != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Widget _row(Exercise e, String label) {
    final (a, b) = musclesFor(e.id);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => widget.onOpen(e),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Container(
            width: 56,
            height: 60,
            decoration: BoxDecoration(color: tint(context, const Color(0xFFEDE6D8)), borderRadius: BorderRadius.circular(10)),
            padding: const EdgeInsets.all(4),
            child: MuscleMap(primary: a, secondary: b, height: 52),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label.toUpperCase(), style: const TextStyle(fontSize: 10, letterSpacing: 1.2, color: teal, fontWeight: FontWeight.w700)),
              Text(e.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              Text('${e.dose}${a.isEmpty ? '' : '  •  ${a.map((m) => muscleNames[m]).join(', ')}'}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ]),
          ),
          const Icon(Icons.chevron_right, color: Colors.grey),
        ]),
      ),
    );
  }

  Widget _stat(String v, String l) => Expanded(
        child: Column(children: [
          Text(v, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, fontStyle: FontStyle.italic)),
          Text(l.toUpperCase(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w600)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final plan = todaysPlan(p, widget.lib, sex: widget.sex, teen: widget.teen, level: widget.level);
    if (plan == null) return const SizedBox.shrink();
    final byId = {for (final e in widget.lib) e.id: e};
    final mainEx = [for (final id in plan.main) if (byId[id] != null) byId[id]!];
    final targets = <String>{for (final e in mainEx) ...musclesFor(e.id).$1};
    final soft = <String>{for (final id in plan.all) ...musclesFor(id).$1, for (final id in plan.all) ...musclesFor(id).$2}.difference(targets);
    final lt = lastTrained(p);
    final sore = {for (final e in lt.entries) if (daysSince(e.value) <= 1) e.key};
    final easing = {for (final e in lt.entries) if (daysSince(e.value) == 2) e.key};
    final fresh = muscleNames.keys.where((m) => daysSince(lt[m]) >= 2).length;
    final dw = daysSinceWorkout(p);
    final doneToday = dw == 0;
    final groups = targets.intersection(plan.focus.muscles).length;
    final usedEq = {for (final id in plan.all) if (byId[id] != null) _needs(byId[id]!)}.whereType<String>().toSet();
    return Card(
      elevation: 0,
      color: cardBg(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.sports_gymnastics, color: teal, size: 18),
            const SizedBox(width: 6),
            const Text('MY PLAN  •  TODAY', style: TextStyle(fontSize: 11, letterSpacing: 1.4, fontWeight: FontWeight.w800, color: teal)),
            const Spacer(),
            if (doneToday) const Chip(avatar: Icon(Icons.check_circle, size: 16, color: teal), label: Text('Done today'), visualDensity: VisualDensity.compact),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(child: Text(plan.focus.title, style: _italicTitle)),
            FilledButton.tonalIcon(onPressed: () => _swap(plan), icon: const Icon(Icons.swap_horiz, size: 18), label: const Text('Swap')),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'mix') _shuffle(plan);
                if (v == 'eq') _equipment();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'mix', child: Text('New mix of exercises')),
                PopupMenuItem(value: 'eq', child: Text('My equipment')),
              ],
            ),
          ]),
          Text('${plan.all.length} exercises  •  $groups muscle group${groups == 1 ? '' : 's'}', style: const TextStyle(color: Colors.grey)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Chip(avatar: const Icon(Icons.timer_outlined, size: 16), label: Text('~${planMinutes(plan)} min'), visualDensity: VisualDensity.compact),
            Chip(avatar: const Icon(Icons.signal_cellular_alt, size: 16), label: Text(exLevels[widget.teen ? math.min(widget.level, 1) : widget.level]), visualDensity: VisualDensity.compact),
            ActionChip(
              avatar: const Icon(Icons.fitness_center, size: 16),
              label: Text(usedEq.isEmpty ? 'No equipment' : usedEq.map((e) => equipmentTags[e]!.split(' ').first).join(', ')),
              visualDensity: VisualDensity.compact,
              onPressed: () => _equipment(),
            ),
          ]),
          const SizedBox(height: 10),
          Center(
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [ButtonSegment(value: false, label: Text('Targets')), ButtonSegment(value: true, label: Text('Recovery'))],
              selected: {recovery},
              onSelectionChanged: (s) => setState(() => recovery = s.first),
            ),
          ),
          const SizedBox(height: 10),
          if (!recovery)
            MuscleMap(primary: targets, secondary: soft, height: 250)
          else
            MuscleMap(primary: sore, secondary: easing, height: 250, hot: coral, warm: coral.withValues(alpha: 0.45)),
          const SizedBox(height: 6),
          Text(
            recovery
                ? (sore.isEmpty && easing.isEmpty ? 'Everything is rested and ready.' : 'Red: worked in the last day or two, still recovering. Faded: almost ready.')
                : 'Bright: main muscles today. Faded: also working.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 10),
          Row(children: [
            _stat(dw == null ? '–' : '$dw', 'days since your\nlast workout'),
            _stat('$fresh', 'fresh muscle\ngroups'),
          ]),
          const Divider(height: 28),
          for (final id in plan.warm)
            if (byId[id] != null) _row(byId[id]!, 'Warm-up'),
          for (final e in mainEx) _row(e, 'Main'),
          for (final id in plan.cool)
            if (byId[id] != null) _row(byId[id]!, 'Cool-down'),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: () => _start(plan, byId),
              icon: const Icon(Icons.play_arrow),
              label: Text(doneToday ? 'Train again' : 'Start ${plan.focus.title}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 4),
          const Text('Your trainer picks the most rested muscles each day. Tap an exercise for how-to steps.', style: TextStyle(fontSize: 11, color: Colors.grey)),
        ]),
      ),
    );
  }
}
