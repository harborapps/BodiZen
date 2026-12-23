import 'package:flutter/material.dart';
import 'goal_actions.dart';
import 'relief_data.dart';
import 'store.dart';
import 'theme.dart';

const _coral = Color(0xFFD85A30);

const _urgent = [
  'Chest pain or pressure, trouble breathing, sweating or nausea, or pain spreading to the arm or jaw',
  'A sudden, severe headache, or a headache with fever, stiff neck, confusion, weakness or trouble speaking',
  'New numbness or weakness that is spreading, or a drooping face',
  'Loss of bladder or bowel control, or numbness around the groin or inner thighs',
  'Pain after a serious injury, a deformed joint, or being unable to put weight on a leg',
  'A hot, red, swollen joint with fever, or a swollen, warm, red calf',
  'Severe pain that comes on suddenly, or that keeps getting worse',
];

String _regionName(String id) => reliefRegions.firstWhere((r) => r.id == id, orElse: () => reliefRegions.first).name;

/// Fitness > Relief: search or pick where it hurts for gentle ideas to ease it.
class ReliefPage extends StatefulWidget {
  final Store prefs;
  const ReliefPage({super.key, required this.prefs});
  @override
  State<ReliefPage> createState() => _ReliefPageState();
}

class _ReliefPageState extends State<ReliefPage> {
  final _q = TextEditingController();
  final Set<String> _sel = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ackIfNeeded());
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _ackIfNeeded() async {
    if (widget.prefs.getBool('relief_ack') == true || !mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Before you start'),
        content: const SingleChildScrollView(
          child: Text('This guide is general information, not medical advice and not a diagnosis. It cannot tell what is causing your pain.\n\nPlease check with a doctor or physical therapist before trying any stretch, exercise or self-care idea, especially if your pain is new, severe, follows an injury, keeps coming back, or you have a health condition or are pregnant.\n\nStop anything that makes pain sharper or worse. If you have any urgent warning sign, get medical help right away.'),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('I understand'))],
      ),
    );
    await widget.prefs.setBool('relief_ack', true);
  }

  List<ReliefItem> _results() {
    final terms = _q.text.toLowerCase().split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    return [
      for (final it in reliefItems)
        if ((_sel.isEmpty || _sel.contains(it.region)) &&
            terms.every((t) => '${it.name} ${it.what} ${_regionName(it.region)} ${it.ease.join(' ')}'.toLowerCase().contains(t)))
          it,
    ];
  }

  void _open(ReliefItem it) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.88),
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
            Text(_regionName(it.region).toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _coral)),
            const SizedBox(height: 4),
            Text(it.name, style: pageTitle),
            const SizedBox(height: 8),
            Text(it.what, style: const TextStyle(fontSize: 16, height: 1.4)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: tint(ctx, const Color(0xFFFFF1E8)), borderRadius: BorderRadius.circular(12)),
              child: const Text('Check with a doctor or physical therapist before trying these, especially if you are unsure what is causing the pain, have a health condition, or are pregnant.', style: TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 14),
            const Text('Gentle ways to ease it', style: TextStyle(fontWeight: FontWeight.w700)),
            for (final t in it.ease) Padding(padding: const EdgeInsets.only(top: 6), child: Text('• $t', style: const TextStyle(height: 1.4))),
            const SizedBox(height: 8),
            const Text('Move gently. A little stretch is fine. Sharp, growing or spreading pain is a signal to stop.', style: TextStyle(fontSize: 13, color: Colors.grey)),
            const SizedBox(height: 14),
            const Text('Talk to a professional if', style: TextStyle(fontWeight: FontWeight.w700)),
            if (it.see.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(it.see, style: const TextStyle(height: 1.4))),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('It is not improving after a week or two, keeps coming back, or limits your day. Any urgent warning sign means get help now.', style: TextStyle(height: 1.4)),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => addToGoalsSheet(ctx, widget.prefs, '${it.name}: ${it.ease.first}', area: 'physical'),
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Add a gentle goal'),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final res = _results();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: tint(context, const Color(0xFFFFF1E8)), borderRadius: BorderRadius.circular(12)),
        child: const Text('General information only, not medical advice. Please check with a doctor or physical therapist before trying any of these ideas, especially if pain is new, severe, or follows an injury.', style: TextStyle(fontSize: 13, height: 1.4, fontWeight: FontWeight.w600)),
      ),
      const SizedBox(height: 8),
      Card(
        elevation: 0,
        color: tint(context, const Color(0xFFFFEBEB)),
        child: ExpansionTile(
          shape: const Border(),
          leading: const Icon(Icons.warning_amber_rounded, color: Color(0xFFA32D2D)),
          title: const Text('Get urgent help if you have', style: TextStyle(fontWeight: FontWeight.w700)),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final u in _urgent) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('• $u', style: const TextStyle(height: 1.35))),
            const Text('Call your local emergency number or go to an emergency department.', style: TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _q,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: 'Search, such as neck, knee or headache',
          border: const OutlineInputBorder(),
          suffixIcon: _q.text.isEmpty ? null : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(_q.clear)),
        ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        const Expanded(child: Text('Where does it feel tight or sore?', style: TextStyle(fontWeight: FontWeight.w700))),
        if (_sel.isNotEmpty) TextButton(onPressed: () => setState(_sel.clear), child: const Text('Clear')),
      ]),
      Wrap(spacing: 6, children: [
        for (final r in reliefRegions)
          FilterChip(
            label: Text(r.name),
            selected: _sel.contains(r.id),
            onSelected: (v) => setState(() => v ? _sel.add(r.id) : _sel.remove(r.id)),
          ),
      ]),
      const SizedBox(height: 10),
      Text('${res.length} ${res.length == 1 ? 'result' : 'results'}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
      if (res.isEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Nothing matches. Try a simpler word or a different area.')),
      for (final it in res)
        Card(
          elevation: 0,
          color: cardBg(context),
          margin: const EdgeInsets.only(top: 6),
          child: ListTile(
            title: Text(it.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${_regionName(it.region)}  •  ${it.what}', maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(it),
          ),
        ),
      const SizedBox(height: 16),
      const Text('If you are unsure what is causing your pain, a doctor or physical therapist is the right place to start.', style: TextStyle(fontSize: 12, color: Colors.grey)),
    ]);
  }
}
