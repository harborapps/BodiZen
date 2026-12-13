import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart' show PdfColor, PdfPageFormat, PdfPoint;
import 'package:pdf/widgets.dart' as pw;
import 'common.dart';
import 'health_common.dart';
import 'planner.dart';
import 'platform.dart';
import 'store.dart';
import 'theme.dart';

/// One reading: {"t": ISO time, "s": systolic, "d": diastolic, "p": pulse?, "arm": "L"|"R"?, "note": ""}
List<Map<String, dynamic>> loadBp(Store p) => readList(p, 'bp_log')..sort((a, b) => '${a['t']}'.compareTo('${b['t']}'));

/// Adult categories (American Heart Association).
(String, Color) bpCategory(int s, int d) {
  if (s >= 180 || d >= 120) return ('Severe: crisis range', const Color(0xFFB3261E));
  if (s >= 140 || d >= 90) return ('High: stage 2', const Color(0xFFD9480F));
  if (s >= 130 || d >= 80) return ('High: stage 1', const Color(0xFFE8890C));
  if (s >= 120) return ('Elevated', const Color(0xFFC9A100));
  return ('Normal', teal);
}

bool bpLow(int s, int d) => s < 90 || d < 60;

(double, double, double?)? bpAverage(List<Map<String, dynamic>> l) {
  if (l.isEmpty) return null;
  final s = l.fold<double>(0, (a, m) => a + (m['s'] as num)), d = l.fold<double>(0, (a, m) => a + (m['d'] as num));
  final ps = l.where((m) => m['p'] != null).toList();
  final pulse = ps.isEmpty ? null : ps.fold<double>(0, (a, m) => a + (m['p'] as num)) / ps.length;
  return (s / l.length, d / l.length, pulse);
}

String bpAvgText((double, double, double?)? a) => a == null ? 'n/a' : '${a.$1.round()}/${a.$2.round()}${a.$3 == null ? '' : ', pulse ${a.$3!.round()}'}';

class BpPage extends StatefulWidget {
  final Store prefs;
  const BpPage({super.key, required this.prefs});
  @override
  State<BpPage> createState() => _BpPageState();
}

class _BpPageState extends State<BpPage> {
  Store get p => widget.prefs;

  Future<void> _add() async {
    final sC = TextEditingController(), dC = TextEditingController(), pC = TextEditingController(), nC = TextEditingController();
    var when = DateTime.now();
    String? arm = p.getString('bp_arm');
    String? err;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('New reading', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextField(controller: sC, autofocus: true, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Top (systolic)', border: OutlineInputBorder()))),
                const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('/', style: TextStyle(fontSize: 24))),
                Expanded(child: TextField(controller: dC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Bottom (diastolic)', border: OutlineInputBorder()))),
              ]),
              const SizedBox(height: 10),
              TextField(controller: pC, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Pulse (optional)', suffixText: 'bpm', border: OutlineInputBorder())),
              if (err != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(err!, style: const TextStyle(color: Colors.red))),
              const SizedBox(height: 10),
              Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                const Text('Arm:'),
                ChoiceChip(label: const Text('Left'), selected: arm == 'L', onSelected: (v) => setS(() => arm = v ? 'L' : null)),
                ChoiceChip(label: const Text('Right'), selected: arm == 'R', onSelected: (v) => setS(() => arm = v ? 'R' : null)),
              ]),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule),
                title: Text('${niceDate(when)}, ${TimeOfDay.fromDateTime(when).format(ctx)}'),
                subtitle: const Text('Tap to change'),
                onTap: () async {
                  final d = await showDatePicker(context: ctx, initialDate: when, firstDate: DateTime(2000), lastDate: DateTime.now());
                  if (d == null || !ctx.mounted) return;
                  final t = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(when));
                  setS(() => when = DateTime(d.year, d.month, d.day, t?.hour ?? when.hour, t?.minute ?? when.minute));
                },
              ),
              TextField(controller: nC, textCapitalization: TextCapitalization.sentences, decoration: const InputDecoration(labelText: 'Note (optional)', hintText: 'For example: after coffee, missed medication', border: OutlineInputBorder())),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    final s = int.tryParse(sC.text.trim()), d = int.tryParse(dC.text.trim());
                    final pu = pC.text.trim().isEmpty ? 0 : int.tryParse(pC.text.trim());
                    if (s == null || d == null || s < 60 || s > 280 || d < 30 || d > 180 || s <= d) {
                      setS(() => err = 'Check the two numbers. The top number is usually 90 to 180 and bigger than the bottom one.');
                      return;
                    }
                    if (pu == null || (pu != 0 && (pu < 30 || pu > 230))) {
                      setS(() => err = 'Check the pulse, or leave it empty.');
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  child: const Text('Save reading'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
    if (ok != true) return;
    final s = int.parse(sC.text.trim()), d = int.parse(dC.text.trim());
    final pu = int.tryParse(pC.text.trim());
    final l = readList(p, 'bp_log')
      ..add({'t': when.toIso8601String(), 's': s, 'd': d, if (pu != null && pu > 0) 'p': pu, if (arm != null) 'arm': arm, if (nC.text.trim().isNotEmpty) 'note': nC.text.trim()});
    await writeList(p, 'bp_log', l);
    if (arm != null) await p.setString('bp_arm', arm!);
    final ticked = await autoTick(p, 'bp');
    if (!mounted) return;
    setState(() {});
    if (s >= 180 || d >= 120) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded, color: Color(0xFFB3261E), size: 36),
          title: const Text('This reading is very high'),
          content: const Text(
              'Sit quietly for 5 minutes and measure again.\n\nIf it is still 180/120 or higher, contact your doctor right away.\n\nCall emergency services (911 in the US) now if you also have chest pain, shortness of breath, back pain, numbness or weakness, a change in vision, or trouble speaking.'),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('I understand'))],
        ),
      );
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved ${s}/$d.${tickedNote(ticked)}')));
    }
  }

  Future<void> _delete(Map<String, dynamic> m) async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(title: Text('Delete ${m['s']}/${m['d']}?'), actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
            ]));
    if (ok != true) return;
    final l = readList(p, 'bp_log')..removeWhere((x) => x['t'] == m['t'] && x['s'] == m['s'] && x['d'] == m['d']);
    await writeList(p, 'bp_log', l);
    setState(() {});
  }

  Future<void> _report() async {
    final days = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(title: const Text('Report for your doctor'), children: [
        for (final o in const [(30, 'Last 30 days'), (90, 'Last 3 months'), (365, 'Last 12 months'), (0, 'Everything')])
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, o.$1), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(o.$2))),
      ]),
    );
    if (days == null) return;
    final all = loadBp(p);
    final from = days == 0 ? DateTime(2000) : today0().subtract(Duration(days: days - 1));
    final l = all.where((m) => !DateTime.parse('${m['t']}').isBefore(from)).toList();
    if (l.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No readings in that period.')));
      return;
    }
    try {
      final bytes = await buildBpReport(l);
      await saveDownload('BodiZen blood pressure report ${dayKey(DateTime.now())}.pdf', bytes, 'application/pdf', 'Blood pressure report');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not make the report: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = loadBp(p);
    final t0 = today0();
    List<Map<String, dynamic>> within(int d) => all.where((m) => t0.difference(DateTime.parse('${m['t']}')).inDays < d).toList();
    final m30 = within(30);
    final morning = m30.where((m) => DateTime.parse('${m['t']}').hour < 12).toList();
    final evening = m30.where((m) => DateTime.parse('${m['t']}').hour >= 12).toList();
    final last = all.isEmpty ? null : all.last;
    final recent = all.length > 30 ? all.sublist(all.length - 30) : all;
    return ListView(padding: const EdgeInsets.all(18), children: [
      const Text('Blood pressure', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add), label: const Text('Add reading'))),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton.icon(onPressed: all.isEmpty ? null : _report, icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('Doctor report'))),
      ]),
      const SizedBox(height: 12),
      if (last != null) _latest(last),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('How to get an accurate reading', style: TextStyle(fontWeight: FontWeight.w600)),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Text('• No caffeine, exercise or smoking for 30 minutes before.\n• Empty your bladder, then sit quietly for 5 minutes.\n• Back supported, feet flat, legs uncrossed.\n• Cuff on bare skin, arm resting at heart level.\n• Don\'t talk. Take two readings a minute apart and log both.\n• Measure at the same times each day, for example morning and evening.', style: TextStyle(height: 1.5)),
          SizedBox(height: 8),
        ],
      ),
      if (all.isNotEmpty) ...[
        sectionTitle('Averages'),
        Card(
          elevation: 0,
          color: cardBg(context),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              _avgRow('Last 7 days', within(7)),
              _avgRow('Last 30 days', m30),
              _avgRow('Mornings (30 days)', morning),
              _avgRow('Afternoons and evenings', evening),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        sectionTitle('Trend', sub: 'Last ${recent.length} readings. Top line systolic, bottom diastolic. Guide lines at 130 and 80.'),
        LineChart(
          series: [
            [for (final m in recent) (m['s'] as num).toDouble()],
            [for (final m in recent) (m['d'] as num).toDouble()],
          ],
          colors: const [coral, teal],
          bands: const [(130.0, Color(0xFFE8890C)), (80.0, Color(0xFFE8890C))],
          xLabels: [for (final m in recent) niceDate(DateTime.parse('${m['t']}'))],
          height: 180,
        ),
        const SizedBox(height: 12),
        sectionTitle('Readings'),
        for (final m in all.reversed.take(60)) _row(m),
      ],
      const SizedBox(height: 12),
      const Text('For tracking only, not a diagnosis. Categories follow American Heart Association guidance for adults. Talk to your doctor about your numbers and before changing any medication.', style: TextStyle(fontSize: 12, color: Colors.grey)),
    ]);
  }

  Widget _latest(Map<String, dynamic> m) {
    final s = (m['s'] as num).toInt(), d = (m['d'] as num).toInt();
    final (cat, col) = bpCategory(s, d);
    final when = DateTime.parse('${m['t']}');
    return Card(
      elevation: 0,
      color: tint(context, col.withValues(alpha: 0.12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$s/$d', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
            if (m['p'] != null) Text('Pulse ${m['p']}'),
          ]),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(cat, style: TextStyle(fontWeight: FontWeight.bold, color: col)),
              Text('Latest: ${niceDate(when)}, ${TimeOfDay.fromDateTime(when).format(context)}', style: const TextStyle(fontSize: 12)),
              if (bpLow(s, d)) const Text('On the low side. If you feel dizzy or faint, talk to your doctor.', style: TextStyle(fontSize: 12)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _avgRow(String label, List<Map<String, dynamic>> l) {
    final a = bpAverage(l);
    final cat = a == null ? null : bpCategory(a.$1.round(), a.$2.round());
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(child: Text(label)),
        Text(bpAvgText(a), style: const TextStyle(fontWeight: FontWeight.w600)),
        if (cat != null) Padding(padding: const EdgeInsets.only(left: 8), child: Icon(Icons.circle, size: 10, color: cat.$2)),
        Text('  (${l.length})', style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ]),
    );
  }

  Widget _row(Map<String, dynamic> m) {
    final s = (m['s'] as num).toInt(), d = (m['d'] as num).toInt();
    final (cat, col) = bpCategory(s, d);
    final when = DateTime.parse('${m['t']}');
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(Icons.circle, size: 12, color: col),
      title: Text('$s/$d${m['p'] == null ? '' : '   pulse ${m['p']}'}', style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text([
        '${niceDate(when)}, ${TimeOfDay.fromDateTime(when).format(context)}',
        cat,
        if (m['arm'] != null) m['arm'] == 'L' ? 'left arm' : 'right arm',
        if ((m['note'] ?? '').toString().isNotEmpty) '${m['note']}',
      ].join('  •  ')),
      trailing: IconButton(icon: const Icon(Icons.delete_outline, size: 20), onPressed: () => _delete(m)),
    );
  }
}

// ------------------------------------------------------------------ PDF report

String _d(DateTime d) {
  const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${mo[d.month - 1]} ${d.day}, ${d.year}';
}

String _t(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

/// A printable, doctor-friendly PDF of the given readings (oldest first).
Future<List<int>> buildBpReport(List<Map<String, dynamic>> l) async {
  final first = DateTime.parse('${l.first['t']}'), last = DateTime.parse('${l.last['t']}');
  final morning = l.where((m) => DateTime.parse('${m['t']}').hour < 12).toList();
  final evening = l.where((m) => DateTime.parse('${m['t']}').hour >= 12).toList();
  final counts = <String, int>{};
  for (final m in l) {
    final c = bpCategory((m['s'] as num).toInt(), (m['d'] as num).toInt()).$1;
    counts[c] = (counts[c] ?? 0) + 1;
  }
  final sys = [for (final m in l) (m['s'] as num).toDouble()], dia = [for (final m in l) (m['d'] as num).toDouble()];
  final hi = math.max(sys.reduce(math.max), 140.0) + 10, lo = math.min(dia.reduce(math.min), 70.0) - 10;
  final teal = PdfColor.fromInt(0xFF21877C), coral = PdfColor.fromInt(0xFFD85A30), guide = PdfColor.fromInt(0xFFE8890C), grey = PdfColor.fromInt(0xFF9E9E9E);
  final small = pw.TextStyle(fontSize: 9, color: PdfColor.fromInt(0xFF555555));

  final doc = pw.Document(title: 'Blood pressure report', creator: 'BodiZen');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.letter.copyWith(marginLeft: 48, marginRight: 48, marginTop: 44, marginBottom: 44),
    footer: (ctx) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Text('Home readings logged in BodiZen. For discussion with a clinician; not a diagnosis.', style: small),
      pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: small),
    ]),
    build: (ctx) => [
      pw.Text('Blood pressure report', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: teal)),
      pw.SizedBox(height: 4),
      pw.Text('${_d(first)} to ${_d(last)}   |   ${l.length} readings   |   Made ${_d(DateTime.now())}', style: small),
      pw.SizedBox(height: 4),
      pw.Text('Patient name: ______________________________     Date of birth: ______________', style: small),
      pw.SizedBox(height: 14),
      pw.Text('Averages', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 6),
      pw.TableHelper.fromTextArray(
        headers: ['Period', 'Average (systolic/diastolic, pulse)', 'Readings'],
        data: [
          ['All readings in this report', bpAvgText(bpAverage(l)), '${l.length}'],
          ['Mornings (before noon)', bpAvgText(bpAverage(morning)), '${morning.length}'],
          ['Afternoons and evenings', bpAvgText(bpAverage(evening)), '${evening.length}'],
        ],
        headerStyle: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 10),
        headerDecoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFFEFE4CF)),
        cellAlignment: pw.Alignment.centerLeft,
      ),
      pw.SizedBox(height: 10),
      pw.Text('Readings by category: ${[for (final c in const ['Normal', 'Elevated', 'High: stage 1', 'High: stage 2', 'Severe: crisis range']) if (counts[c] != null) '$c ${counts[c]}'].join('   |   ')}', style: const pw.TextStyle(fontSize: 10)),
      pw.SizedBox(height: 14),
      pw.Text('Trend', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 6),
      pw.CustomPaint(
        size: const PdfPoint(516, 170),
        painter: (canvas, size) {
          final n = l.length;
          double x(int i) => n <= 1 ? size.x / 2 : size.x * i / (n - 1);
          double y(double v) => size.y * (v - lo) / (hi - lo);
          canvas
            ..setStrokeColor(grey)
            ..setLineWidth(0.5);
          for (var v = (lo / 20).ceil() * 20.0; v <= hi; v += 20) {
            canvas
              ..moveTo(0, y(v))
              ..lineTo(size.x, y(v))
              ..strokePath();
          }
          canvas
            ..setStrokeColor(guide)
            ..setLineWidth(0.8);
          for (final v in const [130.0, 80.0]) {
            canvas
              ..moveTo(0, y(v))
              ..lineTo(size.x, y(v))
              ..strokePath();
          }
          for (final (series, col) in [(sys, coral), (dia, teal)]) {
            canvas
              ..setStrokeColor(col)
              ..setFillColor(col)
              ..setLineWidth(1.5);
            for (var i = 0; i < n; i++) {
              if (i == 0) {
                canvas.moveTo(x(i), y(series[i]));
              } else {
                canvas.lineTo(x(i), y(series[i]));
              }
            }
            canvas.strokePath();
            for (var i = 0; i < n; i++) {
              canvas
                ..drawEllipse(x(i), y(series[i]), 1.8, 1.8)
                ..fillPath();
            }
          }
        },
      ),
      pw.SizedBox(height: 4),
      pw.Text('Red: systolic (top number). Teal: diastolic (bottom number). Orange guide lines at 130 and 80. Grey lines every 20 mmHg, from ${((lo / 20).ceil() * 20)} to ${((hi / 20).floor() * 20)}.', style: small),
      pw.SizedBox(height: 14),
      pw.Text('All readings', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 6),
      pw.TableHelper.fromTextArray(
        headers: ['Date', 'Time', 'Systolic', 'Diastolic', 'Pulse', 'Arm', 'Category', 'Note'],
        data: [
          for (final m in l)
            () {
              final w = DateTime.parse('${m['t']}');
              return [
                _d(w),
                _t(w),
                '${m['s']}',
                '${m['d']}',
                '${m['p'] ?? ''}',
                m['arm'] == 'L' ? 'Left' : m['arm'] == 'R' ? 'Right' : '',
                bpCategory((m['s'] as num).toInt(), (m['d'] as num).toInt()).$1,
                '${m['note'] ?? ''}',
              ];
            }(),
        ],
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        cellStyle: const pw.TextStyle(fontSize: 9),
        headerDecoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFFEFE4CF)),
        cellAlignment: pw.Alignment.centerLeft,
        columnWidths: {7: const pw.FlexColumnWidth(2.2), 6: const pw.FlexColumnWidth(1.6)},
      ),
      pw.SizedBox(height: 10),
      pw.Text('Categories (American Heart Association, adults): Normal below 120/80. Elevated 120-129 and below 80. High stage 1: 130-139 or 80-89. High stage 2: 140 or higher, or 90 or higher. Severe: higher than 180 and/or higher than 120.', style: small),
    ],
  ));
  return doc.save();
}
