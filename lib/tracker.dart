import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'checkins.dart';
import 'common.dart';
import 'exercise.dart';
import 'health_common.dart';
import 'muscle_map.dart';
import 'planner.dart';
import 'store.dart';
import 'theme.dart';

// ------------------------------------------------------------------ data

/// One set: reps and weight (kg), or seconds held, or both empty until filled in.
class TSet {
  int? r, s;
  double? w;
  bool d;
  TSet({this.r, this.w, this.s, this.d = false});
  Map<String, dynamic> toJson() => {if (r != null) 'r': r, if (w != null) 'w': w, if (s != null) 's': s, if (d) 'd': true};
  factory TSet.fromJson(Map<String, dynamic> j) => TSet(r: (j['r'] as num?)?.toInt(), w: (j['w'] as num?)?.toDouble(), s: (j['s'] as num?)?.toInt(), d: j['d'] == true);
  TSet copy() => TSet(r: r, w: w, s: s);
  bool get filled => (r ?? 0) > 0 || (s ?? 0) > 0 || (w ?? 0) > 0;
}

/// One exercise in a workout. kind: 'reps' (reps + optional weight) or 'hold' (seconds).
class TItem {
  String ex, name, kind;
  List<TSet> sets;
  TItem({this.ex = '', required this.name, this.kind = 'reps', List<TSet>? sets}) : sets = sets ?? [];
  Map<String, dynamic> toJson() => {'ex': ex, 'name': name, 'kind': kind, 'sets': [for (final s in sets) s.toJson()]};
  factory TItem.fromJson(Map<String, dynamic> j) => TItem(
        ex: '${j['ex'] ?? ''}',
        name: '${j['name'] ?? ''}',
        kind: '${j['kind'] ?? 'reps'}',
        sets: [for (final s in (j['sets'] ?? const []) as List) TSet.fromJson(Map<String, dynamic>.from(s as Map))],
      );
}

class TSession {
  String id, date, title, note;
  int minutes;
  List<TItem> items;
  List<Map<String, dynamic>> cardio; // {type, min, km}
  TSession({required this.id, required this.date, this.title = 'Workout', this.note = '', this.minutes = 0, List<TItem>? items, List<Map<String, dynamic>>? cardio})
      : items = items ?? [],
        cardio = cardio ?? [];
  Map<String, dynamic> toJson() => {'id': id, 'date': date, 'title': title, 'note': note, 'min': minutes, 'items': [for (final i in items) i.toJson()], 'cardio': cardio};
  factory TSession.fromJson(Map<String, dynamic> j) => TSession(
        id: '${j['id']}',
        date: '${j['date']}',
        title: '${j['title'] ?? 'Workout'}',
        note: '${j['note'] ?? ''}',
        minutes: (j['min'] as num?)?.toInt() ?? 0,
        items: [for (final i in (j['items'] ?? const []) as List) TItem.fromJson(Map<String, dynamic>.from(i as Map))],
        cardio: [for (final c in (j['cardio'] ?? const []) as List) Map<String, dynamic>.from(c as Map)],
      );
  int get setCount => items.fold(0, (a, i) => a + i.sets.length);
}

List<TSession> loadSessions(Store p) => [for (final m in readList(p, 'wk_sessions')) TSession.fromJson(m)]..sort((a, b) => a.date.compareTo(b.date));
Future<void> saveSessions(Store p, List<TSession> l) => writeList(p, 'wk_sessions', [for (final s in l) s.toJson()]);

List<Map<String, dynamic>> loadRoutines(Store p) => readList(p, 'wk_routines');

/// The most recent time this exercise was logged.
TItem? lastTime(List<TSession> all, String name) {
  for (var i = all.length - 1; i >= 0; i--) {
    for (final it in all[i].items) {
      if (it.name == name && it.sets.isNotEmpty) return it;
    }
  }
  return null;
}

/// Best weight, best reps and longest hold ever logged for an exercise.
(double, int, int) bests(List<TSession> all, String name) {
  var w = 0.0;
  var r = 0, s = 0;
  for (final x in all) {
    for (final it in x.items) {
      if (it.name != name) continue;
      for (final t in it.sets) {
        w = math.max(w, t.w ?? 0.0);
        r = math.max(r, t.r ?? 0);
        s = math.max(s, t.s ?? 0);
      }
    }
  }
  return (w, r, s);
}

const _kgPerLb = 0.45359237;
const cardioTypes = ['Walk', 'Run', 'Bike', 'Swim', 'Row', 'Hike', 'Other'];

String setText(TSet t, String kind, bool metric) {
  if (kind == 'hold') return '${t.s ?? 0}s';
  final w = t.w;
  final wt = w == null || w == 0 ? '' : ' × ${fmtNum(metric ? w : w / _kgPerLb)} ${metric ? 'kg' : 'lb'}';
  return '${t.r ?? 0}$wt';
}

String itemSummary(TItem it, bool metric) => it.sets.map((s) => setText(s, it.kind, metric)).join(', ');

/// Records that a workout happened today and ticks linked goals.
Future<List<String>> markWorkoutDone(Store p, {bool cardio = false}) async {
  final log = p.getStringList('ex_log') ?? <String>[];
  final d = dayKey(DateTime.now());
  if (!log.contains(d)) {
    log.add(d);
    await p.setStringList('ex_log', log);
  }
  final t = await autoTick(p, 'workout');
  if (cardio) t.addAll(await autoTick(p, 'cardio'));
  await rescheduleCheckins(p);
  return t;
}

// ------------------------------------------------------------------ tracker tab

class TrackerPage extends StatefulWidget {
  final Store prefs;
  const TrackerPage({super.key, required this.prefs});
  @override
  State<TrackerPage> createState() => _TrackerPageState();
}

class _TrackerPageState extends State<TrackerPage> {
  Store get p => widget.prefs;
  bool get metric => metricUnits(p);

  Future<void> _start({String title = 'Workout', List<TItem>? items}) async {
    final msg = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => LiveWorkoutPage(prefs: p, title: title, items: items ?? [])));
    if (!mounted) return;
    setState(() {});
    if (msg != null && msg.isNotEmpty) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _cardio() async {
    final msg = await showCardioSheet(context, p);
    if (!mounted) return;
    setState(() {});
    if (msg != null) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _deleteSession(TSession s) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(title: const Text('Delete this workout?'), content: Text('${s.title}, ${niceDate(DateTime.parse(s.date))}'), actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
            ]));
    if (ok != true) return;
    final all = loadSessions(p)..removeWhere((x) => x.id == s.id);
    await saveSessions(p, all);
    setState(() {});
  }

  Future<void> _deleteRoutine(int i) async {
    final r = loadRoutines(p);
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(title: Text('Delete routine "${r[i]['name']}"?'), actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
            ]));
    if (ok != true) return;
    r.removeAt(i);
    await writeList(p, 'wk_routines', r);
    setState(() {});
  }

  void _progress(String name, String kind) {
    final all = loadSessions(p);
    final pts = <double?>[];
    final dates = <String>[];
    for (final s in all) {
      for (final it in s.items) {
        if (it.name != name || it.sets.isEmpty) continue;
        double best;
        if (kind == 'hold') {
          best = it.sets.map((t) => (t.s ?? 0).toDouble()).reduce(math.max);
        } else {
          final mw = it.sets.map((t) => t.w ?? 0.0).reduce(math.max);
          best = mw > 0 ? (metric ? mw : mw / _kgPerLb) : it.sets.map((t) => (t.r ?? 0).toDouble()).reduce(math.max);
        }
        pts.add(best);
        dates.add(niceDate(DateTime.parse(s.date)));
      }
    }
    final (bw, br, bs) = bests(all, name);
    final what = kind == 'hold' ? 'longest hold (seconds)' : bw > 0 ? 'heaviest set (${metric ? 'kg' : 'lb'})' : 'most reps in a set';
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          Text('Your $what each time', style: const TextStyle(color: Colors.grey)),
          const SizedBox(height: 12),
          if (pts.length >= 2) LineChart(series: [pts], colors: const [teal], xLabels: dates) else const Text('Log this exercise a couple more times to see a chart.'),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 6, children: [
            if (bw > 0) Chip(avatar: const Icon(Icons.emoji_events_outlined, size: 18), label: Text('Heaviest: ${fmtNum(metric ? bw : bw / _kgPerLb)} ${metric ? 'kg' : 'lb'}')),
            if (br > 0) Chip(avatar: const Icon(Icons.emoji_events_outlined, size: 18), label: Text('Most reps: $br')),
            if (bs > 0) Chip(avatar: const Icon(Icons.emoji_events_outlined, size: 18), label: Text('Longest hold: ${bs}s')),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = loadSessions(p);
    final routines = loadRoutines(p);
    final t = today0();
    final week = all.where((s) => t.difference(DateTime.parse(s.date)).inDays < 7).toList();
    final cardioMin = week.fold<int>(0, (a, s) => a + s.cardio.fold<int>(0, (b, c) => b + ((c['min'] as num?)?.toInt() ?? 0)));
    final trained = <String, String>{};
    for (final s in all) {
      for (final it in s.items) {
        trained[it.name] = it.kind;
      }
    }
    final recent = all.reversed.take(40).toList();
    return ListView(padding: const EdgeInsets.all(18), children: [
      Text('Tracker', style: pageTitle),
      const Text('Log sets, reps, weights and cardio. See last time\'s numbers and your bests.', style: TextStyle(color: Colors.grey)),
      const SizedBox(height: 12),
      Card(
        elevation: 0,
        color: tint(context, const Color(0xFFF6EEDD)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            _stat('${week.length}', 'workouts\nthis week'),
            _stat('${week.fold<int>(0, (a, s) => a + s.setCount)}', 'sets\nthis week'),
            _stat('$cardioMin', 'cardio min\nthis week'),
          ]),
        ),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: FilledButton.icon(onPressed: () => _start(), icon: const Icon(Icons.play_arrow), label: const Text('Start workout'))),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton.icon(onPressed: _cardio, icon: const Icon(Icons.directions_run), label: const Text('Log cardio'))),
      ]),
      const SizedBox(height: 16),
      sectionTitle('Routines', sub: routines.isEmpty ? 'Finish a workout and save it as a routine to start it in one tap next time.' : 'Tap to start. Long-press to delete.'),
      for (var i = 0; i < routines.length; i++)
        Card(
          elevation: 0,
          color: cardBg(context),
          child: ListTile(
            leading: const Icon(Icons.playlist_play, color: teal),
            title: Text('${routines[i]['name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text([for (final it in (routines[i]['items'] as List)) '${(it as Map)['name']}'].join(', '), maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.play_circle_outline),
            onLongPress: () => _deleteRoutine(i),
            onTap: () {
              final items = <TItem>[];
              for (final raw in routines[i]['items'] as List) {
                final m = Map<String, dynamic>.from(raw as Map);
                final n = (m['sets'] as num?)?.toInt() ?? 3;
                items.add(TItem(ex: '${m['ex'] ?? ''}', name: '${m['name']}', kind: '${m['kind'] ?? 'reps'}', sets: [for (var k = 0; k < n; k++) TSet()]));
              }
              _start(title: '${routines[i]['name']}', items: items);
            },
          ),
        ),
      if (trained.isNotEmpty) ...[
        const SizedBox(height: 8),
        sectionTitle('Progress', sub: 'Tap an exercise for its chart and personal bests.'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final e in (trained.keys.toList()..sort())) ActionChip(avatar: const Icon(Icons.show_chart, size: 18), label: Text(e), onPressed: () => _progress(e, trained[e]!)),
        ]),
      ],
      const SizedBox(height: 8),
      sectionTitle('History', sub: all.isEmpty ? 'Nothing logged yet. Your workouts will show up here.' : null),
      for (final s in recent)
        Card(
          elevation: 0,
          color: cardBg(context),
          margin: const EdgeInsets.only(bottom: 8),
          child: ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            leading: Icon(s.cardio.isNotEmpty && s.items.isEmpty ? Icons.directions_run : Icons.fitness_center, color: teal),
            title: Text(s.title, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text([
              niceDate(DateTime.parse(s.date)),
              if (s.minutes > 0) '${s.minutes} min',
              if (s.items.isNotEmpty) '${s.setCount} sets',
            ].join('  •  ')),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final it in s.items) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('${it.name}: ${itemSummary(it, metric)}')),
              for (final c in s.cardio) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(cardioText(c, metric))),
              if (s.note.isNotEmpty) Text(s.note, style: const TextStyle(fontStyle: FontStyle.italic)),
              Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => _deleteSession(s), icon: const Icon(Icons.delete_outline, size: 18), label: const Text('Delete'))),
            ],
          ),
        ),
    ]);
  }

  Widget _stat(String v, String l) => Column(children: [
        Text(v, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: teal)),
        Text(l, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
      ]);
}

String cardioText(Map<String, dynamic> c, bool metric) {
  final km = (c['km'] as num?)?.toDouble();
  final dist = km == null || km == 0 ? '' : ', ${fmtNum(metric ? km : km / 1.609344, 2)} ${metric ? 'km' : 'mi'}';
  return '${c['type']}: ${c['min'] ?? 0} min$dist';
}

// ------------------------------------------------------------------ cardio

Future<String?> showCardioSheet(BuildContext context, Store p) async {
  final metric = metricUnits(p);
  var type = 'Walk';
  var day = 0; // 0 today, 1 yesterday
  final minC = TextEditingController(), distC = TextEditingController();
  String? err;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Log cardio', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final t in cardioTypes) ChoiceChip(label: Text(t), selected: type == t, onSelected: (_) => setS(() => type = t))]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(controller: minC, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: 'Minutes', border: const OutlineInputBorder(), errorText: err))),
            const SizedBox(width: 10),
            Expanded(child: TextField(controller: distC, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Distance (${metric ? 'km' : 'mi'}, optional)', border: const OutlineInputBorder()))),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 6, children: [
            ChoiceChip(label: const Text('Today'), selected: day == 0, onSelected: (_) => setS(() => day = 0)),
            ChoiceChip(label: const Text('Yesterday'), selected: day == 1, onSelected: (_) => setS(() => day = 1)),
          ]),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
                onPressed: () {
                  final m = int.tryParse(minC.text.trim());
                  if (m == null || m <= 0 || m > 1440) {
                    setS(() => err = 'Enter the minutes');
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: const Text('Save')),
          ),
        ]),
      ),
    ),
  );
  if (ok != true) return null;
  final mins = int.parse(minC.text.trim());
  final d = double.tryParse(distC.text.trim().replaceAll(',', '.'));
  final km = d == null || d <= 0 ? null : (metric ? d : d * 1.609344);
  final date = today0().subtract(Duration(days: day));
  final all = loadSessions(p);
  all.add(TSession(id: '${DateTime.now().microsecondsSinceEpoch}', date: dayKey(date), title: type, minutes: mins, cardio: [
    {'type': type, 'min': mins, if (km != null) 'km': double.parse(km.toStringAsFixed(3))}
  ]));
  await saveSessions(p, all);
  final ticked = day == 0 ? await markWorkoutDone(p, cardio: true) : <String>[];
  return 'Saved: $type, $mins min.${tickedNote(ticked)}';
}

// ------------------------------------------------------------------ live workout

class LiveWorkoutPage extends StatefulWidget {
  final Store prefs;
  final String title;
  final List<TItem> items;
  const LiveWorkoutPage({super.key, required this.prefs, required this.title, required this.items});
  @override
  State<LiveWorkoutPage> createState() => _LiveWorkoutPageState();
}

class _LiveWorkoutPageState extends State<LiveWorkoutPage> {
  Store get p => widget.prefs;
  late final bool metric = metricUnits(p);
  late String title = widget.title;
  late final List<TItem> items = widget.items;
  late final List<TSession> history = loadSessions(p);
  final started = DateTime.now();
  Timer? _tick;
  int restLeft = 0;
  late int restLen = p.getInt('wk_rest') ?? 90;

  @override
  void initState() {
    super.initState();
    // Pre-fill sets from last time so it is easy to repeat or beat.
    for (final it in items) {
      final last = lastTime(history, it.name);
      if (last == null) {
        if (it.sets.isEmpty) it.sets.addAll([TSet(), TSet(), TSet()]);
        continue;
      }
      final n = it.sets.isEmpty ? last.sets.length : it.sets.length;
      it.sets
        ..clear()
        ..addAll([for (var k = 0; k < n; k++) (k < last.sets.length ? last.sets[k] : last.sets.last).copy()]);
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (restLeft > 0) {
          restLeft--;
          if (restLeft == 0) HapticFeedback.heavyImpact();
        }
      });
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  String get _elapsed {
    final s = DateTime.now().difference(started).inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  Future<void> _addExercise() async {
    final picked = await showExercisePicker(context);
    if (picked == null) return;
    final last = lastTime(history, picked.name);
    setState(() {
      picked.sets.addAll(last == null ? [TSet(), TSet(), TSet()] : [for (final s in last.sets) s.copy()]);
      items.add(picked);
    });
  }

  Future<bool> _confirmLeave() async {
    if (!items.any((i) => i.sets.any((s) => s.d))) return true;
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(title: const Text('Leave without saving?'), content: const Text('The sets you checked off in this workout will be lost.'), actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep going')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leave')),
            ]));
    return ok == true;
  }

  Future<void> _finish() async {
    final kept = <TItem>[];
    for (final it in items) {
      final done = it.sets.where((s) => s.d && s.filled).toList();
      if (done.isNotEmpty) kept.add(TItem(ex: it.ex, name: it.name, kind: it.kind, sets: [for (final s in done) TSet(r: s.r, w: s.w, s: s.s)]));
    }
    if (kept.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Check off at least one set to save the workout.')));
      return;
    }
    var saveRoutine = false;
    final noteC = TextEditingController();
    final routineC = TextEditingController(text: title == 'Workout' ? '' : title);
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Finish workout?'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: noteC, decoration: const InputDecoration(labelText: 'How did it feel? (optional)')),
              const SizedBox(height: 8),
              CheckboxListTile(contentPadding: EdgeInsets.zero, value: saveRoutine, onChanged: (v) => setS(() => saveRoutine = v == true), title: const Text('Save as a routine')),
              if (saveRoutine) TextField(controller: routineC, decoration: const InputDecoration(labelText: 'Routine name', hintText: 'For example: Push day')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not yet')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (go != true) return;
    // Personal bests, compared with everything before this workout.
    final prs = <String>[];
    for (final it in kept) {
      final (bw, br, bs) = bests(history, it.name);
      final had = lastTime(history, it.name) != null;
      if (!had) continue;
      final mw = it.sets.map((s) => s.w ?? 0.0).reduce(math.max);
      final mr = it.sets.map((s) => s.r ?? 0).reduce(math.max);
      final ms = it.sets.map((s) => s.s ?? 0).reduce(math.max);
      if (mw > bw && mw > 0) {
        prs.add('${it.name} ${fmtNum(metric ? mw : mw / _kgPerLb)} ${metric ? 'kg' : 'lb'}');
      } else if (mr > br && mr > 0) {
        prs.add('${it.name} $mr reps');
      } else if (ms > bs && ms > 0) {
        prs.add('${it.name} ${ms}s');
      }
    }
    final all = loadSessions(p);
    all.add(TSession(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      date: dayKey(DateTime.now()),
      title: title,
      note: noteC.text.trim(),
      minutes: math.max(1, DateTime.now().difference(started).inMinutes),
      items: kept,
    ));
    await saveSessions(p, all);
    if (saveRoutine) {
      final name = routineC.text.trim().isEmpty ? 'My routine' : routineC.text.trim();
      final r = loadRoutines(p)..removeWhere((x) => x['name'] == name);
      r.add({
        'name': name,
        'items': [for (final it in kept) {'ex': it.ex, 'name': it.name, 'kind': it.kind, 'sets': it.sets.length}]
      });
      await writeList(p, 'wk_routines', r);
    }
    final ticked = await markWorkoutDone(p);
    if (!mounted) return;
    final pr = prs.isEmpty ? '' : ' New best: ${prs.join(', ')}!';
    Navigator.pop(context, 'Workout saved.$pr${tickedNote(ticked)}');
  }

  Widget _field({required String label, required String init, required ValueChanged<String> onChanged, bool decimal = false}) => Expanded(
        child: TextFormField(
          initialValue: init,
          keyboardType: TextInputType.numberWithOptions(decimal: decimal),
          textAlign: TextAlign.center,
          decoration: InputDecoration(isDense: true, labelText: label, border: const OutlineInputBorder()),
          onChanged: onChanged,
        ),
      );

  Widget _card(TItem it) {
    final last = lastTime(history, it.name);
    return Card(
      elevation: 0,
      color: cardBg(context),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            () {
              final (a, b) = musclesFor(it.ex, it.name);
              return a.isEmpty && b.isEmpty ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(right: 10), child: MiniMuscles(primary: a, secondary: b, height: 44));
            }(),
            Expanded(child: Text(it.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontStyle: FontStyle.italic))),
            PopupMenuButton<String>(
              onSelected: (v) => setState(() {
                if (v == 'remove') items.remove(it);
                if (v == 'reps') it.kind = 'reps';
                if (v == 'hold') it.kind = 'hold';
              }),
              itemBuilder: (_) => [
                PopupMenuItem(value: it.kind == 'hold' ? 'reps' : 'hold', child: Text(it.kind == 'hold' ? 'Track reps and weight' : 'Track time held')),
                const PopupMenuItem(value: 'remove', child: Text('Remove exercise')),
              ],
            ),
          ]),
          Text(last == null ? 'First time logging this one.' : 'Last time: ${itemSummary(last, metric)}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 8),
          for (var k = 0; k < it.sets.length; k++)
            Padding(
              key: ObjectKey(it.sets[k]),
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                SizedBox(width: 28, child: Text('${k + 1}', style: const TextStyle(fontWeight: FontWeight.w600))),
                if (it.kind == 'hold')
                  _field(label: 'Seconds', init: it.sets[k].s?.toString() ?? '', onChanged: (v) => it.sets[k].s = int.tryParse(v))
                else ...[
                  _field(label: 'Reps', init: it.sets[k].r?.toString() ?? '', onChanged: (v) => it.sets[k].r = int.tryParse(v)),
                  const SizedBox(width: 8),
                  _field(
                    label: metric ? 'kg' : 'lb',
                    decimal: true,
                    init: it.sets[k].w == null || it.sets[k].w == 0 ? '' : fmtNum(metric ? it.sets[k].w! : it.sets[k].w! / _kgPerLb),
                    onChanged: (v) {
                      final x = double.tryParse(v.replaceAll(',', '.'));
                      it.sets[k].w = x == null ? null : (metric ? x : x * _kgPerLb);
                    },
                  ),
                ],
                Checkbox(
                  value: it.sets[k].d,
                  onChanged: (v) {
                    FocusScope.of(context).unfocus();
                    setState(() {
                      it.sets[k].d = v == true;
                      if (v == true) restLeft = restLen;
                    });
                  },
                ),
              ]),
            ),
          Row(children: [
            TextButton.icon(onPressed: () => setState(() => it.sets.add(it.sets.isEmpty ? TSet() : it.sets.last.copy())), icon: const Icon(Icons.add, size: 18), label: const Text('Add set')),
            if (it.sets.length > 1) TextButton(onPressed: () => setState(() => it.sets.removeLast()), child: const Text('Remove last')),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        if (await _confirmLeave()) nav.pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: GestureDetector(
            onTap: () async {
              final c = TextEditingController(text: title);
              final v = await showDialog<String>(
                  context: context,
                  builder: (ctx) => AlertDialog(title: const Text('Workout name'), content: TextField(controller: c, autofocus: true), actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('OK')),
                      ]));
              if (v != null && v.isNotEmpty) setState(() => title = v);
            },
            child: Text(title),
          ),
          actions: [
            Center(child: Padding(padding: const EdgeInsets.only(right: 8), child: Text(_elapsed, style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])))),
            PopupMenuButton<int>(
              tooltip: 'Rest time',
              icon: const Icon(Icons.timer_outlined),
              onSelected: (v) async {
                setState(() => restLen = v);
                await p.setInt('wk_rest', v);
              },
              itemBuilder: (_) => [for (final v in const [30, 60, 90, 120, 180]) CheckedPopupMenuItem(value: v, checked: restLen == v, child: Text('Rest ${v}s between sets'))],
            ),
          ],
        ),
        body: Column(children: [
          if (restLeft > 0)
            Material(
              color: tint(context, const Color(0xFFE3F2EF)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(children: [
                  const Icon(Icons.hourglass_bottom, color: teal),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Rest ${restLeft ~/ 60}:${(restLeft % 60).toString().padLeft(2, '0')}', style: const TextStyle(fontWeight: FontWeight.w600))),
                  TextButton(onPressed: () => setState(() => restLeft += 15), child: const Text('+15s')),
                  TextButton(onPressed: () => setState(() => restLeft = 0), child: const Text('Skip')),
                ]),
              ),
            ),
          Expanded(
            child: ListView(padding: const EdgeInsets.all(14), children: [
              if (items.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Add your first exercise. Last time\'s numbers fill in for you, so you always know what to beat.', style: TextStyle(color: Colors.grey))),
              for (final it in items) _card(it),
              OutlinedButton.icon(onPressed: _addExercise, icon: const Icon(Icons.add), label: const Text('Add exercise')),
              const SizedBox(height: 80),
            ]),
          ),
        ]),
        floatingActionButton: FloatingActionButton.extended(onPressed: _finish, icon: const Icon(Icons.flag), label: const Text('Finish')),
      ),
    );
  }
}

/// Search the exercise library or type a custom exercise name.
Future<TItem?> showExercisePicker(BuildContext context) async {
  List<Exercise> lib = const [];
  try {
    lib = await loadExercises();
  } catch (_) {}
  if (!context.mounted) return null;
  var q = '';
  return showModalBottomSheet<TItem>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
      final ql = q.toLowerCase();
      final hits = lib.where((e) => ql.isEmpty || e.name.toLowerCase().contains(ql)).take(60).toList();
      return SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.75,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(children: [
            TextField(autofocus: true, decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search or type a new exercise', border: OutlineInputBorder()), onChanged: (v) => setS(() => q = v.trim())),
            if (q.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.add_circle_outline, color: teal),
                title: Text('Add "$q"'),
                subtitle: const Text('Your own exercise, like Bench press or Squat'),
                onTap: () => Navigator.pop(ctx, TItem(name: q)),
              ),
            Expanded(
              child: ListView(children: [
                for (final e in hits)
                  ListTile(
                    title: Text(e.name),
                    subtitle: Text('${exCats[e.cat]}  •  ${e.dose}'),
                    onTap: () => Navigator.pop(ctx, TItem(ex: e.id, name: e.name, kind: e.seconds > 0 ? 'hold' : 'reps')),
                  ),
              ]),
            ),
          ]),
        ),
      );
    }),
  );
}
