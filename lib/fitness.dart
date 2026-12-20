import 'package:flutter/material.dart';
import 'common.dart';
import 'health_common.dart';
import 'store.dart';
import 'theme.dart';

/// Push-up test norms from the Canadian Society for Exercise Physiology
/// (CSEP-PATH). Men: full push-ups. Women: knee push-ups.
/// Each row: lower bounds for Excellent, Very good, Good, Fair.
const _ageGroups = ['15–19', '20–29', '30–39', '40–49', '50–59', '60–69'];
const _menNorms = [
  [39, 29, 23, 18],
  [36, 29, 22, 17],
  [30, 22, 17, 12],
  [25, 17, 13, 10],
  [21, 13, 10, 7],
  [18, 11, 8, 5],
];
const _womenNorms = [
  [33, 25, 18, 12],
  [30, 21, 15, 10],
  [27, 20, 13, 8],
  [24, 15, 11, 5],
  [21, 11, 7, 2],
  [17, 12, 5, 2],
];
const _ratings = ['Excellent', 'Very good', 'Good', 'Fair', 'Needs work'];

String pushupRating(bool men, int ageGroup, int count) {
  final row = (men ? _menNorms : _womenNorms)[ageGroup];
  for (var i = 0; i < row.length; i++) {
    if (count >= row[i]) return _ratings[i];
  }
  return _ratings.last;
}

/// Simple daily habits with good evidence behind them.
const dailyBasics = [
  ['walk_meal', 'A 10-minute walk after a meal', 'Helps steady blood sugar after eating.'],
  ['daylight', 'Daylight outside early in the day', 'Helps set your body clock for better sleep.'],
  ['move', 'Moved for 20–30 minutes', 'About 150 minutes of moderate activity a week is the common health guideline.'],
  ['strength', 'Strength training', 'Muscle-strengthening work at least twice a week is recommended.'],
  ['wake', 'Woke up at my usual time', 'A steady wake time, weekends too, makes sleep easier.'],
  ['screens', 'Screens off 30–60 minutes before bed', 'Gives your mind time to wind down.'],
];

class FitnessPage extends StatefulWidget {
  final Store prefs;
  final String? sex;
  const FitnessPage({super.key, required this.prefs, required this.sex});
  @override
  State<FitnessPage> createState() => _FitnessPageState();
}

class _FitnessPageState extends State<FitnessPage> {
  Store get p => widget.prefs;
  final _count = TextEditingController();
  late bool _men = (p.getString('pu_table') ?? (widget.sex == 'female' ? 'women' : 'men')) == 'men';
  late int _age = p.getInt('pu_age') ?? _guessAge();

  int _guessAge() {
    final y = p.getInt('birth_year');
    if (y == null) return 1;
    final m = p.getInt('birth_month') ?? 1;
    final now = DateTime.now();
    var age = now.year - y;
    if (now.month < m) age--;
    if (age < 20) return 0;
    if (age >= 60) return 5;
    return (age - 10) ~/ 10;
  }
  String? _result;

  @override
  void dispose() {
    _count.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _history() => readList(p, 'pu_hist');

  Future<void> _save() async {
    final n = int.tryParse(_count.text.trim());
    if (n == null || n < 0 || n > 300) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter how many push-ups you did')));
      return;
    }
    final r = pushupRating(_men, _age, n);
    final h = _history()
      ..add({'d': dayKey(DateTime.now()), 'n': n, 'r': r, 't': _men ? 'full' : 'knee', 'a': _ageGroups[_age]});
    while (h.length > 60) {
      h.removeAt(0);
    }
    await writeList(p, 'pu_hist', h);
    await p.setString('pu_table', _men ? 'men' : 'women');
    await p.setInt('pu_age', _age);
    FocusScope.of(context).unfocus();
    setState(() => _result = r);
  }

  Set<String> _todayBasics() => (p.getStringList('basics_${dayKey(DateTime.now())}') ?? const <String>[]).toSet();

  Future<void> _toggleBasic(String id, bool on) async {
    final s = _todayBasics();
    on ? s.add(id) : s.remove(id);
    await p.setStringList('basics_${dayKey(DateTime.now())}', s.toList());
    setState(() {});
  }

  int _strengthDaysThisWeek() {
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    var n = 0;
    for (var i = 0; i < 7; i++) {
      final d = monday.add(Duration(days: i));
      if ((p.getStringList('basics_${dayKey(d)}') ?? const <String>[]).contains('strength')) n++;
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final today = _todayBasics();
    final hist = _history();
    final strength = _strengthDaysThisWeek();
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('Basics and push-up test', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      const Text('A simple push-up check and a few daily basics with good evidence behind them.', style: TextStyle(color: Colors.grey)),
      const SizedBox(height: 16),
      sectionTitle('Daily basics', sub: '${today.length} of ${dailyBasics.length} today · strength $strength/2 this week'),
      Card(
        elevation: 0,
        color: cardBg(context),
        child: Column(children: [
          for (final b in dailyBasics)
            CheckboxListTile(
              value: today.contains(b[0]),
              onChanged: (v) => _toggleBasic(b[0], v ?? false),
              title: Text(b[1]),
              subtitle: Text(b[2], style: const TextStyle(fontSize: 12)),
              controlAffinity: ListTileControlAffinity.leading,
            ),
        ]),
      ),
      const SizedBox(height: 16),
      sectionTitle('Push-up test', sub: 'Do as many as you can with good form, without stopping to rest.'),
      Card(
        elevation: 0,
        color: cardBg(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Full push-ups')),
                ButtonSegment(value: false, label: Text('Knee push-ups')),
              ],
              selected: {_men},
              onSelectionChanged: (s) => setState(() {
                _men = s.first;
                _result = null;
              }),
            ),
            const SizedBox(height: 6),
            const Text('The standard table uses full push-ups for men and knee push-ups for women.', style: TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              value: _age,
              decoration: const InputDecoration(labelText: 'Age group', border: OutlineInputBorder()),
              items: [for (var i = 0; i < _ageGroups.length; i++) DropdownMenuItem(value: i, child: Text(_ageGroups[i]))],
              onChanged: (v) => setState(() {
                _age = v ?? _age;
                _result = null;
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _count,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'How many did you do?', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: _save, icon: const Icon(Icons.fitness_center), label: const Text('Rate and save')),
            if (_result != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: teal.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: Text('Rating: $_result', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: teal)),
              ),
            ],
            const SizedBox(height: 10),
            const Text(
                'Norms from the Canadian Society for Exercise Physiology. Stop if you feel pain, and check with a doctor first if you have heart, joint or other health concerns.',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
          ]),
        ),
      ),
      if (hist.isNotEmpty) ...[
        const SizedBox(height: 16),
        sectionTitle('Your results'),
        Card(
          elevation: 0,
          color: cardBg(context),
          child: Column(children: [
            for (final h in hist.reversed.take(20))
              ListTile(
                dense: true,
                title: Text('${h['n']} ${h['t'] == 'knee' ? 'knee ' : ''}push-ups · ${h['r']}'),
                subtitle: Text('${h['d']} · age ${h['a']}'),
              ),
          ]),
        ),
      ],
    ]);
  }
}
