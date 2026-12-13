import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'common.dart';
import 'health_common.dart';
import 'planner.dart';
import 'store.dart';
import 'theme.dart';

/// One step of a breathing pattern: the circle moves from [from] to [to] size over [secs].
class BreathPhase {
  final String label;
  final double secs, from, to;
  const BreathPhase(this.label, this.secs, this.from, this.to);
}

class BreathPattern {
  final String id, name, goodFor, how;
  final List<BreathPhase> phases;
  final String? caution;
  final List<int> lengths; // minutes offered
  const BreathPattern(this.id, this.name, this.goodFor, this.how, this.phases, {this.caution, this.lengths = const [1, 3, 5, 10]});
  double get cycle => phases.fold(0.0, (a, p) => a + p.secs);
}

const breathPatterns = <BreathPattern>[
  BreathPattern('calm', 'Calm breathing', 'Everyday calm, any time', 'In for 4, out for 6. A longer breath out helps your body settle.', [
    BreathPhase('Breathe in', 4, .5, 1),
    BreathPhase('Breathe out', 6, 1, .5),
  ]),
  BreathPattern('box', 'Box breathing', 'Focus and nerves, before a big moment', 'In 4, hold 4, out 4, hold 4. Trace the four sides of a box.', [
    BreathPhase('Breathe in', 4, .5, 1),
    BreathPhase('Hold', 4, 1, 1),
    BreathPhase('Breathe out', 4, 1, .5),
    BreathPhase('Hold', 4, .5, .5),
  ]),
  BreathPattern('478', '4-7-8', 'Winding down and falling asleep', 'In through the nose for 4, hold for 7, out through the mouth for 8. New to it? Start with a minute.', [
    BreathPhase('Breathe in', 4, .5, 1),
    BreathPhase('Hold', 7, 1, 1),
    BreathPhase('Breathe out', 8, 1, .5),
  ], caution: 'Feeling light-headed is common at first. Breathe normally if it happens.', lengths: [1, 2, 3]),
  BreathPattern('coherent', 'Coherent breathing', 'Steady, balanced calm', 'Slow and even, about 5½ seconds in and 5½ out. Around five breaths a minute.', [
    BreathPhase('Breathe in', 5.5, .5, 1),
    BreathPhase('Breathe out', 5.5, 1, .5),
  ]),
  BreathPattern('sigh', 'Physiological sigh', 'Quick stress relief in under a minute', 'Two breaths in through the nose (a full one, then a short top-up), then one long, slow breath out.', [
    BreathPhase('Breathe in', 2, .5, .85),
    BreathPhase('Top it up', 1, .85, 1),
    BreathPhase('Long breath out', 6, 1, .5),
  ], lengths: [1, 2, 3, 5]),
  BreathPattern('energize', 'Energizing breaths', 'A wake-up before work or a workout', 'Quick, even breaths through the nose: one second in, one second out. Sit down for this one.', [
    BreathPhase('In', 1, .6, 1),
    BreathPhase('Out', 1, 1, .6),
  ], caution: 'Stop and breathe normally if you feel dizzy or tingly. Skip it if you are pregnant or have heart or blood pressure problems.', lengths: [1]),
];

BreathPattern patternById(String id) => breathPatterns.firstWhere((b) => b.id == id, orElse: () => breathPatterns.first);

/// Saves a finished session and ticks calm/breathing goals.
Future<List<String>> logBreathing(Store p, String pattern, int secs) async {
  final now = DateTime.now();
  final l = readList(p, 'breath_log')..add({'date': dayKey(now), 'p': pattern, 's': secs});
  await writeList(p, 'breath_log', l);
  final calm = p.getStringList('calm_log') ?? <String>[];
  calm.add(dayKey(now));
  await p.setStringList('calm_log', calm);
  return autoTick(p, 'calm');
}

class BreathePage extends StatefulWidget {
  final Store prefs;
  const BreathePage({super.key, required this.prefs});
  @override
  State<BreathePage> createState() => _BreathePageState();
}

class _BreathePageState extends State<BreathePage> with SingleTickerProviderStateMixin {
  Store get p => widget.prefs;
  late BreathPattern pat = patternById(p.getString('br_last') ?? 'calm');
  late int minutes = pat.lengths.contains(1) ? 1 : pat.lengths.first;
  late final Ticker _ticker = createTicker(_onTick);
  Duration elapsed = Duration.zero;
  bool running = false, finished = false;
  int lastPhase = -1;
  late bool haptic = p.getBool('br_haptic') ?? true;

  double get total => minutes * 60.0;

  void _onTick(Duration d) {
    final s = d.inMilliseconds / 1000;
    if (s >= total) {
      _stop(done: true);
      return;
    }
    final (i, _) = _phaseAt(s);
    if (i != lastPhase) {
      lastPhase = i;
      if (haptic) HapticFeedback.selectionClick();
    }
    setState(() => elapsed = d);
  }

  (int, double) _phaseAt(double s) {
    var t = s % pat.cycle;
    for (var i = 0; i < pat.phases.length; i++) {
      if (t < pat.phases[i].secs) return (i, t / pat.phases[i].secs);
      t -= pat.phases[i].secs;
    }
    return (pat.phases.length - 1, 1);
  }

  void _start() {
    setState(() {
      running = true;
      finished = false;
      elapsed = Duration.zero;
      lastPhase = -1;
    });
    _ticker.start();
  }

  Future<void> _stop({bool done = false}) async {
    _ticker.stop();
    final secs = elapsed.inSeconds;
    setState(() {
      running = false;
      finished = done;
    });
    if (done || secs >= 30) {
      final t = await logBreathing(p, pat.id, done ? total.round() : secs);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${done ? 'Well done.' : 'Saved what you did.'}${tickedNote(t)}')));
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = elapsed.inMilliseconds / 1000;
    final (pi, frac) = running ? _phaseAt(s) : (0, 0.0);
    final ph = pat.phases[pi];
    final e = Curves.easeInOut.transform(frac);
    final scale = running ? ph.from + (ph.to - ph.from) * e : 0.62;
    final secsLeftInPhase = running ? (ph.secs * (1 - frac)).ceil() : 0;
    final left = (total - s).clamp(0, total).round();
    final log = readList(p, 'breath_log');
    final t0 = today0();
    final week = log.where((m) => t0.difference(DateTime.parse('${m['date']}')).inDays < 7).toList();
    final weekMin = week.fold<int>(0, (a, m) => a + ((m['s'] as num?)?.toInt() ?? 0)) ~/ 60;
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('Breathe', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      Text(week.isEmpty ? 'Pick a pattern and follow the circle.' : 'This week: ${week.length} session${week.length == 1 ? '' : 's'}, $weekMin min', style: const TextStyle(color: Colors.grey)),
      const SizedBox(height: 12),
      if (!running)
        SizedBox(
          height: 96,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final b in breathPatterns)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  showCheckmark: false,
                  selected: pat.id == b.id,
                  onSelected: (_) async {
                    setState(() {
                      pat = b;
                      if (!b.lengths.contains(minutes)) minutes = b.lengths.first;
                      finished = false;
                    });
                    await p.setString('br_last', b.id);
                  },
                  label: SizedBox(
                    width: 130,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(b.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(b.goodFor, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      const SizedBox(height: 6),
      Text(pat.how, style: const TextStyle(height: 1.35)),
      if (pat.caution != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(pat.caution!, style: const TextStyle(fontSize: 12, color: coral)),
        ),
      const SizedBox(height: 10),
      GestureDetector(
        onTap: running ? null : _start,
        child: SizedBox(
          height: 280,
          child: Stack(alignment: Alignment.center, children: [
            Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: teal.withValues(alpha: 0.25), width: 2)),
            ),
            Container(
              width: 260 * scale,
              height: 260 * scale,
              decoration: BoxDecoration(shape: BoxShape.circle, color: teal.withValues(alpha: 0.18), border: Border.all(color: teal, width: 3)),
            ),
            if (running)
              SizedBox(
                width: 268,
                height: 268,
                child: CircularProgressIndicator(value: s / total, strokeWidth: 3, color: gold, backgroundColor: Colors.transparent),
              ),
            Column(mainAxisSize: MainAxisSize.min, children: [
              Text(running ? ph.label : (finished ? 'Well done' : 'Tap to begin'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
              if (running && ph.secs >= 2) Text('$secsLeftInPhase', style: const TextStyle(fontSize: 30, color: teal, fontWeight: FontWeight.bold)),
              if (running) Text('${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')} left', style: const TextStyle(color: Colors.grey)),
            ]),
          ]),
        ),
      ),
      if (!running) ...[
        Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
          for (final m in pat.lengths) ChoiceChip(label: Text('$m min'), selected: minutes == m, onSelected: (_) => setState(() => minutes = m)),
        ]),
        const SizedBox(height: 10),
        FilledButton.icon(onPressed: _start, icon: const Icon(Icons.air), label: Text(finished ? 'Again' : 'Begin')),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Gentle vibration on each step'),
          subtitle: const Text('Follow along with your eyes closed'),
          value: haptic,
          onChanged: (v) async {
            setState(() => haptic = v);
            await p.setBool('br_haptic', v);
          },
        ),
      ] else
        OutlinedButton(onPressed: () => _stop(), child: const Text('Stop')),
      if (finished) const Padding(padding: EdgeInsets.only(top: 10), child: Text('Notice how you feel now compared with a few minutes ago.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey))),
      const SizedBox(height: 14),
      Card(
        elevation: 0,
        color: tint(context, const Color(0xFFF6EEDD)),
        child: const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Sit or lie comfortably. Breathe through your nose unless the pattern says otherwise. Never strain or force a hold; it should feel easy. Not a treatment for any condition.', style: TextStyle(fontSize: 12)),
        ),
      ),
    ]);
  }
}

/// Opens breathing as its own page (used by Rough-day mode).
Future<void> openBreathe(BuildContext context, Store p) => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: const Text('Breathe')), body: BreathePage(prefs: p))));
