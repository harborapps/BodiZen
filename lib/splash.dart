import 'dart:math' as math;
import 'package:flutter/material.dart';

// BodiZen look: warm sand, teal line work, cream fill, gold spark.
const _bg = Color(0xFF121419);
const _teal = Color(0xFF2BB3A3);
const _cream = Color(0xFF1D2027);
const _brainFill = Color(0xFF242832);
const _gold = Color(0xFFF2A516);
const _ink = Color(0xFFFFFFFF);

/// About 2.3 seconds: a head draws itself in, a brain traces itself inside it
/// (the same line-drawn brain as Spark), calm closed eyes appear, strong arms
/// and crossed legs draw in, the arms flex twice, then a gold halo and spark.
/// Tap to skip. It can be turned off in Settings.
class SplashScreen extends StatefulWidget {
  final VoidCallback onDone;
  const SplashScreen({super.key, required this.onDone});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2300));
  bool done = false;

  void _finish() {
    if (done || !mounted) return;
    done = true;
    widget.onDone();
  }

  @override
  void initState() {
    super.initState();
    c.forward().whenComplete(_finish);
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: ColoredBox(
          color: _bg,
          child: SizedBox.expand(
            child: AnimatedBuilder(animation: c, builder: (_, __) => CustomPaint(painter: _BodiZenPainter(c.value))),
          ),
        ),
      );
}

// ---------- timing helpers ----------

double _seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);
double _easeOut(double x) => 1 - math.pow(1 - x, 3).toDouble();
double _easeInOut(double x) => x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3).toDouble() / 2;
double _back(double x) {
  const c1 = 1.70158, c3 = c1 + 1;
  return 1 + c3 * math.pow(x - 1, 3).toDouble() + c1 * math.pow(x - 1, 2).toDouble();
}

// ---------- shape helpers (unit space, about -0.8..0.8) ----------

typedef _Pts = List<Offset>;

/// A cubic segment written as three points: control 1, control 2, end.
/// A single-point entry is a straight line to that point.
_Pts _flat(Offset start, List<List<Offset>> cmds, {bool open = false}) {
  final pts = <Offset>[start];
  var cur = start;
  for (final c in cmds) {
    if (c.length == 1) {
      pts.add(c[0]);
      cur = c[0];
    } else {
      const n = 18;
      for (var i = 1; i <= n; i++) {
        final u = i / n, a = math.pow(1 - u, 3).toDouble(), b = 3 * u * (1 - u) * (1 - u), cc = 3 * u * u * (1 - u), d = u * u * u;
        pts.add(Offset(a * cur.dx + b * c[0].dx + cc * c[1].dx + d * c[2].dx, a * cur.dy + b * c[0].dy + cc * c[1].dy + d * c[2].dy));
      }
      cur = c[2];
    }
  }
  if (!open) pts.add(start);
  return pts;
}

const _o = Offset.new;
_Pts _mir(_Pts p, double sd) => [for (final q in p) Offset(q.dx * sd, q.dy)];
_Pts _off(_Pts p, double dx, double dy) => [for (final q in p) Offset(q.dx + dx, q.dy + dy)];
_Pts _rot(_Pts p, Offset c, double a) {
  final cs = math.cos(a), sn = math.sin(a);
  return [
    for (final q in p) Offset(c.dx + (q.dx - c.dx) * cs - (q.dy - c.dy) * sn, c.dy + (q.dx - c.dx) * sn + (q.dy - c.dy) * cs)
  ];
}

/// Path through the first [frac] of each polyline, so shapes can draw themselves in.
Path _partial(List<_Pts> subs, double frac) {
  final p = Path();
  if (frac <= 0) return p;
  for (final s in subs) {
    final n = s.length - 1, f = frac * n, k = f.floor();
    p.moveTo(s[0].dx, s[0].dy);
    for (var j = 1; j <= math.min(k, n); j++) {
      p.lineTo(s[j].dx, s[j].dy);
    }
    if (k < n && f > k) {
      final q = Offset.lerp(s[k], s[k + 1], f - k)!;
      p.lineTo(q.dx, q.dy);
    }
  }
  return p;
}

// Brain (same construction as Spark's splash).
final List<_Pts> _brain = () {
  final out = <_Pts>[];
  for (final sd in [-1.0, 1.0]) {
    final p = <Offset>[];
    final cx = sd * 0.245;
    for (var j = 0; j <= 180; j++) {
      final th = 2 * math.pi * j / 180, b = 1 + 0.07 * math.sin(6 * th).abs();
      p.add(Offset(cx + 0.24 * math.cos(th) * b, 0.36 * math.sin(th) * b));
    }
    out.add(p);
  }
  return out;
}();
final List<_Pts> _folds = () {
  final out = <_Pts>[];
  out.add([for (var j = 0; j <= 40; j++) Offset(0.012 * math.sin((-0.34 + 0.68 * j / 40) * 30), -0.34 + 0.68 * j / 40)]);
  for (final sd in [-1.0, 1.0]) {
    final cx = sd * 0.245;
    for (final y0 in [-0.2, 0.0, 0.2]) {
      final w = 0.24 * math.sqrt(1 - math.pow(y0 / 0.36, 2)) * 0.65;
      out.add([
        for (var j = 0; j <= 30; j++)
          Offset(cx - w + 2 * w * j / 30, y0 + 0.03 * math.sin((cx - w + 2 * w * j / 30 + y0) * 28))
      ]);
    }
  }
  return out;
}();

final _Pts _head = [
  for (var i = 0; i <= 120; i++)
    () {
      final a = math.pi / 2 + 2 * math.pi * i / 120, c = math.cos(a), sn = math.sin(a);
      final ry = sn > 0 ? 0.37 : 0.36, rx = 0.29 * (sn > 0 ? 1 - 0.18 * sn * sn : 1);
      return Offset(rx * c, -0.12 + ry * sn);
    }()
];

// Right arm, flexed. [h] puffs the bicep.
_Pts _arm(double h) => _flat(_o(.27, -.10), [
      [_o(.31, -.16), _o(.37, -.16), _o(.40, -.10)],
      [_o(.42, -.17 - h), _o(.54, -.20 - h), _o(.565, -.11)],
      [_o(.572, -.08), _o(.572, -.075), _o(.578, -.07)],
      [_o(.566, -.13), _o(.574, -.20), _o(.585, -.27)],
      [_o(.70, -.27)],
      [_o(.725, -.20), _o(.765, -.10), _o(.748, 0)],
      [_o(.738, .08), _o(.69, .13), _o(.63, .125)],
      [_o(.55, .12), _o(.47, .135), _o(.40, .105)],
      [_o(.34, .085), _o(.30, .065), _o(.27, .05)],
    ]);
List<_Pts> _armLines(double h) => [
      _flat(_o(.445, -.12 - .5 * h), [
        [_o(.47, -.15 - .7 * h), _o(.51, -.16 - .7 * h), _o(.535, -.13 - .4 * h)]
      ], open: true),
      _flat(_o(.40, -.10), [
        [_o(.405, -.07), _o(.41, -.04), _o(.425, -.02)]
      ], open: true),
      _flat(_o(.578, -.07), [
        [_o(.59, -.05), _o(.60, -.035), _o(.615, -.03)]
      ], open: true),
      _flat(_o(.705, -.17), [
        [_o(.725, -.12), _o(.73, -.07), _o(.72, -.03)]
      ], open: true),
    ];
final _Pts _fist = () {
  var x = .56;
  const w = .0435;
  final cmds = <List<Offset>>[
    [_o(.55, -.30), _o(.545, -.36), _o(.56, -.40)]
  ];
  for (var i = 0; i < 4; i++) {
    cmds.add([_o(x + .002, -.44), _o(x + w - .002, -.44), _o(x + w, -.405)]);
    x += w;
  }
  cmds.add([_o(.75, -.37), _o(.75, -.31), _o(.70, -.27)]);
  return _flat(_o(.585, -.27), cmds);
}();
final List<_Pts> _fistLines = [
  [_o(.6035, -.405), _o(.6035, -.375)],
  [_o(.647, -.405), _o(.647, -.375)],
  [_o(.6905, -.405), _o(.6905, -.375)],
  _flat(_o(.56, -.345), [
    [_o(.60, -.325), _o(.65, -.325), _o(.69, -.35)]
  ], open: true),
];
final _Pts _thigh = _flat(_o(0, .07), [
  [_o(.12, .03), _o(.31, .07), _o(.43, .17)],
  [_o(.52, .24), _o(.52, .37), _o(.42, .385)],
  [_o(.30, .37), _o(.15, .31), _o(0, .29)],
]);
final List<_Pts> _thighLines = [
  _flat(_o(.16, .10), [
    [_o(.24, .11), _o(.31, .14), _o(.36, .19)]
  ], open: true),
  _flat(_o(.40, .22), [
    [_o(.44, .25), _o(.455, .29), _o(.45, .33)]
  ], open: true),
];
final _Pts _shin = _flat(_o(.44, .265), [
  [_o(.32, .29), _o(.10, .325), _o(-.12, .325)],
  [_o(-.12, .405)],
  [_o(.05, .445), _o(.30, .465), _o(.43, .40)],
  [_o(.49, .37), _o(.49, .29), _o(.44, .265)],
]);
final List<_Pts> _shinLines = [
  _flat(_o(0, .42), [
    [_o(.12, .425), _o(.24, .43), _o(.32, .415)]
  ], open: true),
];
final _Pts _foot = _flat(_o(-.10, .325), [
  [_o(-.17, .27), _o(-.27, .245), _o(-.31, .30)],
  [_o(-.34, .37), _o(-.23, .43), _o(-.10, .41)],
]);
final List<_Pts> _footLines = [
  [_o(-.285, .27), _o(-.255, .29)],
  [_o(-.305, .31), _o(-.27, .32)],
  [_o(-.30, .35), _o(-.265, .35)],
];

class _BodiZenPainter extends CustomPainter {
  final double t; // 0..1
  _BodiZenPainter(this.t);

  Paint _line(double w, [double a = 1]) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = _teal.withValues(alpha: a);

  Paint _fill(Color c, double a) => Paint()..color = c.withValues(alpha: a);

  /// Outline that traces itself in, then fills with cream, then shows its detail lines.
  void _shape(Canvas c, _Pts pts, double frac, double fill, [List<_Pts>? lines]) {
    if (fill > 0) c.drawPath(_partial([pts], 1)..close(), _fill(_cream, fill));
    c.drawPath(_partial([pts], frac), _line(.016));
    if (lines != null && fill > 0) c.drawPath(_partial(lines, 1), _line(.011, fill));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height) * 0.5;
    final cy = size.height * 0.40;
    canvas.save();
    canvas.translate(size.width / 2, cy);
    canvas.scale(s);

    final g = _easeInOut(_seg(t, .28, .5)); // arms draw in
    final lg = _easeInOut(_seg(t, .2, .42)); // legs draw in
    final pm = math.sin(2 * math.pi * _seg(t, .52, .74)).abs(); // two flexes

    // Body: legs, arms, chest.
    canvas.save();
    canvas.translate(0, .34);
    final lf = _seg(lg, .8, 1);
    for (final sd in [1.0, -1.0]) {
      _shape(canvas, _mir(_thigh, sd), lg, lf, [for (final l in _thighLines) _mir(l, sd)]);
    }
    if (lf > 0) canvas.drawRect(const Rect.fromLTWH(-.04, .075, .08, .205), _fill(_cream, lf));
    _Pts bk(_Pts p) => _off(_mir(p, -1), -.02, -.13);
    _shape(canvas, bk(_foot), lg, lf, [for (final l in _footLines) bk(l)]);
    _shape(canvas, _shin, lg, lf, _shinLines);
    _shape(canvas, _foot, lg, lf, _footLines);

    final h = .02 + .035 * pm;
    final af = _seg(g, .8, 1);
    for (final sd in [-1.0, 1.0]) {
      _Pts tr(_Pts p) => _off(_rot(_mir(p, sd), Offset(sd * .3, 0), -sd * .08 * pm), -sd * .13, 0);
      _shape(canvas, tr(_arm(h)), g, af, [for (final l in _armLines(h)) tr(l)]);
      _shape(canvas, tr(_fist), _seg(g, .55, 1), af, [for (final l in _fistLines) tr(l)]);
    }
    final cf = _seg(g, .3, .6);
    if (cf > 0) {
      canvas.drawRect(const Rect.fromLTWH(-.152, -.11, .304, .168), _fill(_cream, 1));
      canvas.drawPath(Path()..moveTo(-.14, .05)..quadraticBezierTo(0, .075, .14, .05), _line(.016, cf));
      canvas.drawPath(
          Path()
            ..moveTo(-.01, -.02)
            ..quadraticBezierTo(-.07, .03, -.12, 0)
            ..moveTo(.01, -.02)
            ..quadraticBezierTo(.07, .03, .12, 0),
          _line(.011, cf));
    }
    canvas.restore();

    // Neck, ears, head.
    final hd = _easeInOut(_seg(t, 0, .28)), hf = _seg(t, .22, .34);
    if (hf > 0) {
      canvas.drawRect(const Rect.fromLTWH(-.09, .18, .18, .07), _fill(_cream, hf));
      canvas.drawPath(Path()..moveTo(-.09, .2)..lineTo(-.09, .245)..moveTo(.09, .2)..lineTo(.09, .245), _line(.016, hf));
    }
    for (final sd in [-1.0, 1.0]) {
      final ear = [
        for (var i = 0; i <= 20; i++)
          Offset(sd * (.285 + .045 * math.cos(-math.pi / 2 + math.pi * i / 20)), -.06 + .07 * math.sin(-math.pi / 2 + math.pi * i / 20))
      ];
      if (hf > 0) canvas.drawPath(_partial([ear], 1)..close(), _fill(_cream, hf));
      canvas.drawPath(_partial([ear], _seg(t, .15, .3)), _line(.016));
    }
    if (hf > 0) canvas.drawPath(_partial([_head], 1)..close(), _fill(_cream, hf));
    canvas.drawPath(_partial([_head], hd), _line(.018));
    final glow = _seg(t, .8, .9) * (1 - _seg(t, .95, 1) * .5);
    if (glow > 0) {
      canvas.drawPath(_partial([_head], 1), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .05
        ..color = _gold.withValues(alpha: .25 * glow));
    }

    // Brain inside the head.
    canvas.save();
    canvas.translate(0, -.27);
    canvas.scale(.46);
    final bf = _seg(t, .35, .45);
    if (bf > 0) {
      final p = Path();
      for (final lobe in _brain) {
        p.addPath(_partial([lobe], 1)..close(), Offset.zero);
      }
      canvas.drawPath(p, _fill(_brainFill, bf));
    }
    canvas.drawPath(_partial(_brain, _easeInOut(_seg(t, .12, .38))), _line(.034));
    canvas.drawPath(_partial(_folds, _seg(t, .2, .42)), _line(.022));
    canvas.restore();

    // Calm face.
    final fc = _seg(t, .4, .55);
    if (fc > 0) {
      final face = Path();
      for (final sd in [-1.0, 1.0]) {
        face
          ..moveTo(sd * .07 - .04, .06)
          ..quadraticBezierTo(sd * .07, .09, sd * .07 + .04, .06);
      }
      face
        ..moveTo(-.045, .15)
        ..quadraticBezierTo(0, .18, .045, .15);
      canvas.drawPath(face, _line(.014, fc));
    }

    // Halo and spark.
    final z = _seg(t, .8, 1);
    if (z > 0) {
      canvas.drawCircle(const Offset(0, -.12), .48 + .2 * _easeOut(z), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .012
        ..color = _gold.withValues(alpha: .7 * (1 - z)));
    }
    final sp = _seg(t, .8, .93);
    if (sp > 0) {
      final k = _back(sp) * .075;
      canvas.save();
      canvas.translate(0, -.6);
      canvas.rotate((1 - sp) * 2);
      final star = Path()
        ..moveTo(0, -k)
        ..lineTo(k * .28, -k * .28)
        ..lineTo(k, 0)
        ..lineTo(k * .28, k * .28)
        ..lineTo(0, k)
        ..lineTo(-k * .28, k * .28)
        ..lineTo(-k, 0)
        ..lineTo(-k * .28, -k * .28)
        ..close();
      canvas.drawPath(star, _fill(_gold, 1));
      canvas.restore();
    }
    canvas.restore();

    // Name.
    final w = _seg(t, .84, .97);
    if (w > 0) {
      final tp = TextPainter(
        text: TextSpan(
            text: 'BodiZen',
            style: TextStyle(color: _ink.withValues(alpha: w), fontSize: 30, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(size.width / 2 - tp.width / 2, cy + s * .98));
    }
  }

  @override
  bool shouldRepaint(_BodiZenPainter old) => old.t != t;
}
