import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'store.dart';

/// Shared helpers for the tracker, breathing, water, blood pressure and desk-break screens.

const teal = Color(0xFF21877C);
const coral = Color(0xFFD85A30);
const gold = Color(0xFFF2A516);

bool metricUnits(Store p) => (p.getString('units') ?? 'metric') == 'metric';

List<Map<String, dynamic>> readList(Store p, String key) {
  try {
    return (jsonDecode(p.getString(key) ?? '[]') as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) {
    return [];
  }
}

Future<void> writeList(Store p, String key, List<Map<String, dynamic>> v) => p.setString(key, jsonEncode(v));

Map<String, dynamic> readMap(Store p, String key) {
  try {
    return Map<String, dynamic>.from(jsonDecode(p.getString(key) ?? '{}') as Map);
  } catch (_) {
    return {};
  }
}

Future<void> writeMap(Store p, String key, Map<String, dynamic> v) => p.setString(key, jsonEncode(v));

DateTime today0() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// "HH:MM" <-> minutes after midnight.
int hmToMin(String s, int def) {
  final q = s.split(':');
  if (q.length != 2) return def;
  final h = int.tryParse(q[0]), m = int.tryParse(q[1]);
  return h == null || m == null ? def : h * 60 + m;
}

String minToHm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

String niceTime(BuildContext c, int m) => TimeOfDay(hour: (m ~/ 60) % 24, minute: m % 60).format(c);

String niceDate(DateTime d) {
  const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${wd[d.weekday - 1]} ${mo[d.month - 1]} ${d.day}';
}

String fmtNum(double v, [int dp = 1]) {
  final s = v.toStringAsFixed(dp);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

const wellnessDetails = NotificationDetails(
  android: AndroidNotificationDetails('wellness', 'Water and desk breaks', channelDescription: 'Water reminders and stretch breaks', importance: Importance.defaultImportance, priority: Priority.defaultPriority),
  iOS: DarwinNotificationDetails(),
);

/// Cancels notification ids saved under [key] (a string list of ids).
Future<void> cancelSaved(FlutterLocalNotificationsPlugin n, Store p, String key) async {
  for (final s in p.getStringList(key) ?? <String>[]) {
    final id = int.tryParse(s);
    if (id != null) await n.cancel(id);
  }
  await p.setStringList(key, <String>[]);
}

Widget sectionTitle(String t, {String? sub}) => Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        if (sub != null) Text(sub, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ]),
    );

/// A small line chart. Each series is a list of values (null = gap), all the same length.
class LineChart extends StatelessWidget {
  final List<List<double?>> series;
  final List<Color> colors;
  final List<String> xLabels; // first and last are shown
  final double height;
  final List<(double, Color)> bands; // horizontal guide lines
  const LineChart({super.key, required this.series, required this.colors, this.xLabels = const [], this.height = 160, this.bands = const []});
  @override
  Widget build(BuildContext context) {
    final grid = Theme.of(context).dividerColor;
    final txt = Theme.of(context).textTheme.bodySmall?.color ?? Colors.grey;
    return SizedBox(height: height, width: double.infinity, child: CustomPaint(painter: _LinePainter(series, colors, xLabels, bands, grid, txt)));
  }
}

class _LinePainter extends CustomPainter {
  final List<List<double?>> s;
  final List<Color> c;
  final List<String> x;
  final List<(double, Color)> bands;
  final Color grid, txt;
  _LinePainter(this.s, this.c, this.x, this.bands, this.grid, this.txt);

  void _label(Canvas cv, String t, Offset o, {bool right = false}) {
    final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(fontSize: 10, color: txt)), textDirection: TextDirection.ltr)..layout();
    tp.paint(cv, right ? o - Offset(tp.width, 0) : o);
  }

  @override
  void paint(Canvas cv, Size size) {
    final vals = [for (final l in s) ...l.whereType<double>(), for (final b in bands) b.$1];
    if (vals.isEmpty) return;
    var lo = vals.reduce(math.min), hi = vals.reduce(math.max);
    if (hi - lo < 1e-6) {
      lo -= 1;
      hi += 1;
    }
    final pad = (hi - lo) * 0.12;
    lo -= pad;
    hi += pad;
    const left = 34.0, bottom = 16.0, top = 4.0;
    final w = size.width - left - 6, h = size.height - bottom - top;
    final n = s.isEmpty ? 0 : s.first.length;
    double px(int i) => left + (n <= 1 ? w / 2 : w * i / (n - 1));
    double py(double v) => top + h * (1 - (v - lo) / (hi - lo));
    final gp = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var k = 0; k <= 2; k++) {
      final v = lo + (hi - lo) * k / 2;
      cv.drawLine(Offset(left, py(v)), Offset(left + w, py(v)), gp);
      _label(cv, fmtNum(v, 0), Offset(left - 4, py(v) - 6), right: true);
    }
    for (final b in bands) {
      cv.drawLine(Offset(left, py(b.$1)), Offset(left + w, py(b.$1)), Paint()
        ..color = b.$2.withValues(alpha: 0.6)
        ..strokeWidth = 1.2);
    }
    for (var j = 0; j < s.length; j++) {
      final p = Paint()
        ..color = c[j % c.length]
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final path = Path();
      var started = false;
      for (var i = 0; i < s[j].length; i++) {
        final v = s[j][i];
        if (v == null) continue;
        final o = Offset(px(i), py(v));
        if (!started) {
          path.moveTo(o.dx, o.dy);
          started = true;
        } else {
          path.lineTo(o.dx, o.dy);
        }
        cv.drawCircle(o, 2.6, Paint()..color = c[j % c.length]);
      }
      cv.drawPath(path, p);
    }
    if (x.isNotEmpty) {
      _label(cv, x.first, Offset(left, size.height - 12));
      if (x.length > 1) _label(cv, x.last, Offset(left + w, size.height - 12), right: true);
    }
  }

  @override
  bool shouldRepaint(_LinePainter o) => true;
}

/// Simple bars with an optional target line.
class BarChart extends StatelessWidget {
  final List<double> values;
  final List<String> labels;
  final double? target;
  final double height;
  const BarChart({super.key, required this.values, required this.labels, this.target, this.height = 120});
  @override
  Widget build(BuildContext context) {
    final txt = Theme.of(context).textTheme.bodySmall?.color ?? Colors.grey;
    return SizedBox(height: height, width: double.infinity, child: CustomPaint(painter: _BarPainter(values, labels, target, txt)));
  }
}

class _BarPainter extends CustomPainter {
  final List<double> v;
  final List<String> l;
  final double? target;
  final Color txt;
  _BarPainter(this.v, this.l, this.target, this.txt);
  @override
  void paint(Canvas cv, Size size) {
    if (v.isEmpty) return;
    final hi = math.max(v.reduce(math.max), target ?? 0) * 1.1 + 1e-6;
    const bottom = 16.0;
    final h = size.height - bottom, bw = size.width / v.length;
    for (var i = 0; i < v.length; i++) {
      final bh = h * v[i] / hi;
      final hit = target != null && v[i] >= target!;
      cv.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(i * bw + bw * 0.18, h - bh, bw * 0.64, bh), const Radius.circular(4)), Paint()..color = (hit ? teal : teal.withValues(alpha: 0.45)));
      final tp = TextPainter(text: TextSpan(text: l[i], style: TextStyle(fontSize: 10, color: txt)), textDirection: TextDirection.ltr)..layout();
      tp.paint(cv, Offset(i * bw + bw / 2 - tp.width / 2, size.height - 13));
    }
    if (target != null) {
      final y = h - h * target! / hi;
      cv.drawLine(Offset(0, y), Offset(size.width, y), Paint()
        ..color = gold
        ..strokeWidth = 1.5);
    }
  }

  @override
  bool shouldRepaint(_BarPainter o) => true;
}
