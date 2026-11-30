// lib/occasion_art.dart
//
// Festive artwork for occasional discounts. The occasion is read from the
// promotion's title ("Eid Special", "Ramadan Offer", "Pohela Baishakh",
// "Christmas Sale", "Black Friday"…), so no extra setting is needed.
//
// Every scene is drawn in code (CustomPainter) and gently animated:
//  - Eid:             crescent moon and star, lanterns, mosque skyline
//  - Eid-ul-Adha:     cow and goat on a podium, lanterns, crescent
//  - Ramadan:         crescent moon, lanterns, a man praying with raised hands
//  - Pohela Baishakh: folk-art peacock on a flowering branch, red pennant
//                     with শুভ নববর্ষ, bunting, roses
//  - Christmas:       decorated tree with a shining star, gifts, falling snow
//  - Bijoy Dibosh:    red sun, National Martyrs' Memorial, doves (16 Dec)
//  - Black Friday:    gold price tag, shopping bags, sparkles
//  - anything else:   gift box and confetti

import 'dart:math' as math;

import 'package:flutter/material.dart';

enum Occasion {
  eid,
  eidUlAdha,
  ramadan,
  pohelaBaishakh,
  bijoyDibosh,
  christmas,
  blackFriday,
  other,
}

/// Which artwork fits a promotion title.
Occasion occasionFor(String? title) {
  final t = (title ?? '').toLowerCase();
  bool has(List<String> words) => words.any(t.contains);
  if (has(['ramadan', 'ramzan', 'ramadhan', 'ramjan', 'iftar', 'রমজান'])) {
    return Occasion.ramadan;
  }
  if (has([
    'adha',
    'azha',
    'adhaa',
    'qurbani',
    'kurbani',
    'korbani',
    'qurban',
    'bakri',
    'bakrid',
    'baqrid',
    'কোরবানি',
    'আযহা',
    'আজহা',
  ])) {
    return Occasion.eidUlAdha;
  }
  if (RegExp(r'\beid\b').hasMatch(t) || has(['ঈদ', 'eid-', 'eid ul'])) {
    return Occasion.eid;
  }
  if (has([
    'baishakh',
    'boishakh',
    'baisakh',
    'boishak',
    'pohela',
    'poila',
    'noboborsho',
    'nobo borsho',
    'bangla new year',
    'bengali new year',
    'বৈশাখ',
    'নববর্ষ',
  ])) {
    return Occasion.pohelaBaishakh;
  }
  if (has([
    'bijoy',
    'bijoy dibosh',
    'bijoy dibash',
    'bijoy dibas',
    'victory day',
    '16 dec',
    '16th dec',
    'বিজয়',
    'বিজয়',
    '১৬ই ডিসেম্বর',
  ])) {
    return Occasion.bijoyDibosh;
  }
  if (has(['christmas', 'xmas', 'x-mas', 'santa', 'বড়দিন'])) {
    return Occasion.christmas;
  }
  if (has(['black friday', 'blackfriday', 'cyber monday'])) {
    return Occasion.blackFriday;
  }
  return Occasion.other;
}

/// Colors and words that go with each occasion's artwork.
class OccasionStyle {
  const OccasionStyle({
    required this.label,
    required this.greeting,
    required this.colors,
    required this.accent,
    required this.onColor,
    this.localGreeting,
    this.strong,
  });

  /// Name shown to the admin ("Eid", "Christmas"…).
  final String label;

  /// Big greeting on the pop-up ("Eid Mubarak!").
  final String greeting;

  /// Greeting in Bangla, when there is a well-known one.
  final String? localGreeting;

  /// Background gradient, top-left to bottom-right.
  final List<Color> colors;

  /// Highlight for the discount and the button.
  final Color accent;

  /// Text drawn on top of [colors].
  final Color onColor;

  /// Deep colour for the big discount and the button on a white card, when
  /// the background is too light for that (e.g. yellow Pohela Baishakh).
  final Color? strong;

  /// [strong], else the darkest background colour.
  Color get deep => strong ?? colors.first;

  static OccasionStyle of(Occasion o) => switch (o) {
    Occasion.eid => const OccasionStyle(
      label: 'Eid',
      greeting: 'Eid Mubarak!',
      localGreeting: 'ঈদ মোবারক',
      colors: [Color(0xFF053B33), Color(0xFF0B6B57)],
      accent: Color(0xFFFFD166),
      onColor: Colors.white,
    ),
    Occasion.eidUlAdha => const OccasionStyle(
      label: 'Eid-Ul-Adha',
      greeting: 'Eid-Ul-Adha',
      colors: [Color(0xFF0B5D3B), Color(0xFF48A874)],
      accent: Color(0xFFFFE082),
      onColor: Colors.white,
    ),
    Occasion.ramadan => const OccasionStyle(
      label: 'Ramadan',
      greeting: 'Ramadan Kareem',
      localGreeting: 'রমজান মোবারক',
      colors: [Color(0xFF1A1446), Color(0xFF4A2A8C)],
      accent: Color(0xFFFFCF70),
      onColor: Colors.white,
    ),
    Occasion.pohelaBaishakh => const OccasionStyle(
      label: 'Pohela Baishakh',
      greeting: 'Shubho Noboborsho!',
      localGreeting: 'শুভ নববর্ষ',
      colors: [Color(0xFFFFC107), Color(0xFFFFDD4A)],
      accent: Color(0xFFD32F2F),
      onColor: Color(0xFF3E2723),
      strong: Color(0xFFC62828),
    ),
    Occasion.christmas => const OccasionStyle(
      label: 'Christmas',
      greeting: 'Merry Christmas!',
      colors: [Color(0xFF0B1A3A), Color(0xFF1F3F86)],
      accent: Color(0xFFFF5A5F),
      onColor: Colors.white,
    ),
    Occasion.bijoyDibosh => const OccasionStyle(
      label: 'Bijoy Dibosh',
      greeting: 'মহান বিজয় দিবস',
      localGreeting: '১৬ই ডিসেম্বর',
      colors: [Color(0xFF033D22), Color(0xFF006A4E)],
      accent: Color(0xFFFFD54F),
      onColor: Colors.white,
    ),
    Occasion.blackFriday => const OccasionStyle(
      label: 'Black Friday',
      greeting: 'Black Friday Deals',
      colors: [Color(0xFF0A0A0A), Color(0xFF2B2B2B)],
      accent: Color(0xFFFFC928),
      onColor: Colors.white,
    ),
    Occasion.other => const OccasionStyle(
      label: 'Special offer',
      greeting: 'Special Offer!',
      colors: [Color(0xFF00574C), Color(0xFF00897B)],
      accent: Color(0xFFFFC928),
      onColor: Colors.white,
    ),
  };
}

/// Animated festive scene for [occasion]; fills its parent.
class OccasionArt extends StatefulWidget {
  const OccasionArt({super.key, required this.occasion, this.animate = true});

  final Occasion occasion;
  final bool animate;

  @override
  State<OccasionArt> createState() => _OccasionArtState();
}

class _OccasionArtState extends State<OccasionArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still =
        !widget.animate ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (still) {
      _c
        ..stop()
        ..value = 0.3;
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = OccasionStyle.of(widget.occasion);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: style.colors,
        ),
      ),
      child: RepaintBoundary(
        child: CustomPaint(
          painter: OccasionPainter(widget.occasion, _c),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// Paints one occasion's scene. [t] runs 0 → 1 and loops.
class OccasionPainter extends CustomPainter {
  OccasionPainter(this.occasion, this.t) : super(repaint: t);

  final Occasion occasion;
  final Animation<double> t;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final v = t.value;
    switch (occasion) {
      case Occasion.eid:
        _paintEid(canvas, size, v);
      case Occasion.eidUlAdha:
        _paintEidUlAdha(canvas, size, v);
      case Occasion.ramadan:
        _paintRamadan(canvas, size, v);
      case Occasion.pohelaBaishakh:
        _paintBaishakh(canvas, size, v);
      case Occasion.christmas:
        _paintChristmas(canvas, size, v);
      case Occasion.bijoyDibosh:
        _paintBijoy(canvas, size, v);
      case Occasion.blackFriday:
        _paintBlackFriday(canvas, size, v);
      case Occasion.other:
        _paintGeneric(canvas, size, v);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(OccasionPainter old) => old.occasion != occasion;
}

// ── Shared pieces ───────────────────────────────────────────────────────────

const _tau = math.pi * 2;

/// Twinkling stars in the upper part of the scene.
void _stars(Canvas c, Size s, double t, {int count = 40, double top = 0.75}) {
  final rnd = math.Random(7);
  final p = Paint();
  for (var i = 0; i < count; i++) {
    final x = rnd.nextDouble() * s.width;
    final y = rnd.nextDouble() * s.height * top;
    final r = 0.6 + rnd.nextDouble() * 1.4;
    final phase = rnd.nextDouble();
    final a = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(_tau * (t * 3 + phase)));
    p.color = Colors.white.withValues(alpha: a);
    c.drawCircle(Offset(x, y), r, p);
  }
}

/// A sparkle: four-pointed star.
void _sparkle(Canvas c, Offset o, double r, Color color) {
  final path = Path()
    ..moveTo(o.dx, o.dy - r)
    ..quadraticBezierTo(o.dx, o.dy, o.dx + r, o.dy)
    ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy + r)
    ..quadraticBezierTo(o.dx, o.dy, o.dx - r, o.dy)
    ..quadraticBezierTo(o.dx, o.dy, o.dx, o.dy - r)
    ..close();
  c.drawPath(path, Paint()..color = color);
}

/// Five-pointed star centred at [o].
Path _starPath(Offset o, double r, {double inner = 0.45, double rot = 0}) {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final rr = i.isEven ? r : r * inner;
    final a = -math.pi / 2 + rot + i * math.pi / 5;
    final p = Offset(o.dx + rr * math.cos(a), o.dy + rr * math.sin(a));
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  return path..close();
}

/// Soft glow behind something bright.
void _glow(Canvas c, Offset o, double r, Color color, [double alpha = 0.45]) {
  c.drawCircle(
    o,
    r,
    Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: alpha),
          color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: o, radius: r)),
  );
}

/// Crescent moon opening to the right, with an optional star in its arms.
void _crescent(Canvas c, Offset o, double r, {bool star = true}) {
  _glow(c, o, r * 2.4, const Color(0xFFFFE29A), 0.35);
  final moon = Path.combine(
    PathOperation.difference,
    Path()..addOval(Rect.fromCircle(center: o, radius: r)),
    Path()..addOval(
      Rect.fromCircle(
        center: o + Offset(r * 0.45, -r * 0.18),
        radius: r * 0.84,
      ),
    ),
  );
  c.drawPath(
    moon,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFF3C4), Color(0xFFF5B82E)],
      ).createShader(Rect.fromCircle(center: o, radius: r)),
  );
  if (star) {
    c.drawPath(
      _starPath(o + Offset(r * 0.42, r * 0.05), r * 0.26),
      Paint()..color = const Color(0xFFFFE08A),
    );
  }
}

/// A hanging lantern (fanous) on a string from the top edge.
void _lantern(
  Canvas c,
  double x,
  double length,
  double size,
  double swing,
  Color glass,
) {
  c.save();
  c.translate(x, 0);
  c.rotate(swing);
  final line = Paint()
    ..color = const Color(0xFFE9C46A).withValues(alpha: 0.8)
    ..strokeWidth = 1.2;
  c.drawLine(Offset.zero, Offset(0, length), line);
  final top = length;
  final w = size * 0.62;
  final gold = Paint()..color = const Color(0xFFE9B949);
  // Cap.
  c.drawPath(
    Path()
      ..moveTo(0, top)
      ..lineTo(w * 0.55, top + size * 0.22)
      ..lineTo(-w * 0.55, top + size * 0.22)
      ..close(),
    gold,
  );
  // Glowing glass.
  final body = RRect.fromRectAndRadius(
    Rect.fromLTWH(-w / 2, top + size * 0.22, w, size * 0.62),
    Radius.circular(size * 0.18),
  );
  _glow(c, body.center, size * 1.1, glass, 0.55);
  c.drawRRect(body, Paint()..color = glass);
  c.drawRRect(
    body,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = const Color(0xFFE9B949),
  );
  c.drawLine(
    Offset(0, top + size * 0.22),
    Offset(0, top + size * 0.84),
    Paint()
      ..color = const Color(0xFFE9B949).withValues(alpha: 0.7)
      ..strokeWidth = 1,
  );
  // Bottom point.
  c.drawPath(
    Path()
      ..moveTo(-w * 0.4, top + size * 0.84)
      ..lineTo(w * 0.4, top + size * 0.84)
      ..lineTo(0, top + size * 1.05)
      ..close(),
    gold,
  );
  c.restore();
}

/// Mosque skyline along the bottom edge, centred at [cx].
void _mosque(Canvas c, Size s, double cx, double unit, Color color) {
  final base = s.height;
  final p = Paint()..color = color;
  final path = Path();
  // Main hall and dome.
  path.addRect(
    Rect.fromLTRB(cx - unit * 1.3, base - unit * 0.9, cx + unit * 1.3, base),
  );
  path.addOval(
    Rect.fromCircle(
      center: Offset(cx, base - unit * 0.95),
      radius: unit * 0.75,
    ),
  );
  path.moveTo(cx - unit * 0.12, base - unit * 1.6);
  path.lineTo(cx, base - unit * 2.0);
  path.lineTo(cx + unit * 0.12, base - unit * 1.6);
  path.close();
  // Side domes.
  for (final dx in [-0.9, 0.9]) {
    path.addOval(
      Rect.fromCircle(
        center: Offset(cx + unit * dx, base - unit * 0.9),
        radius: unit * 0.35,
      ),
    );
  }
  // Minarets.
  for (final dx in [-1.75, 1.75]) {
    final mx = cx + unit * dx;
    path.addRect(
      Rect.fromLTRB(
        mx - unit * 0.12,
        base - unit * 2.1,
        mx + unit * 0.12,
        base,
      ),
    );
    path.moveTo(mx - unit * 0.16, base - unit * 2.1);
    path.lineTo(mx, base - unit * 2.55);
    path.lineTo(mx + unit * 0.16, base - unit * 2.1);
    path.close();
  }
  c.drawPath(path, p);
  // Lit windows.
  final win = Paint()..color = const Color(0xFFFFD98A).withValues(alpha: 0.85);
  for (final dx in [-0.75, -0.25, 0.25, 0.75]) {
    c.drawRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(
          cx + unit * dx - unit * 0.1,
          base - unit * 0.6,
          unit * 0.2,
          unit * 0.36,
        ),
        topLeft: Radius.circular(unit * 0.1),
        topRight: Radius.circular(unit * 0.1),
      ),
      win,
    );
  }
}

// ── Eid ─────────────────────────────────────────────────────────────────────

void _paintEid(Canvas c, Size s, double t) {
  final h = s.height;
  final w = s.width;
  _stars(c, s, t);
  _crescent(c, Offset(w * 0.8, h * 0.34), h * 0.2);
  for (final (i, x) in [0.56, 0.64, 0.95].indexed) {
    _lantern(
      c,
      w * x,
      h * (0.14 + 0.08 * i),
      h * 0.16,
      0.06 * math.sin(_tau * (t * 2 + i * 0.3)),
      [
        const Color(0xFFFFB74D),
        const Color(0xFFFF8A65),
        const Color(0xFFFFD54F),
      ][i],
    );
  }
  _mosque(c, s, w * 0.78, h * 0.13, const Color(0xFF032620));
  // Sparkles around the moon.
  for (var i = 0; i < 4; i++) {
    final a = 0.5 + 0.5 * math.sin(_tau * (t * 2 + i / 4));
    _sparkle(
      c,
      Offset(w * (0.68 + 0.08 * i), h * (0.12 + (i.isEven ? 0.02 : 0.1))),
      3 + 3 * a,
      Colors.white.withValues(alpha: 0.4 + 0.6 * a),
    );
  }
}

// ── Eid-ul-Adha ─────────────────────────────────────────────────────────────

void _paintEidUlAdha(Canvas c, Size s, double t) {
  final h = s.height;
  final w = s.width;

  // Soft light behind the animals.
  _glow(c, Offset(w * 0.74, h * 0.55), h * 0.75, const Color(0xFFE8FFF1), 0.35);

  // Sparkles.
  final rnd = math.Random(10);
  for (var i = 0; i < 9; i++) {
    final o = Offset(
      w * (0.45 + rnd.nextDouble() * 0.5),
      h * rnd.nextDouble() * 0.42,
    );
    final a = 0.5 + 0.5 * math.sin(_tau * (t * 3 + rnd.nextDouble()));
    _sparkle(
      c,
      o,
      3 + 4 * a,
      const Color(0xFFE9FFE9).withValues(alpha: 0.35 + 0.55 * a),
    );
  }

  // Small crescent and lanterns.
  _crescent(c, Offset(w * 0.6, h * 0.17), h * 0.075);
  for (final (i, x) in [0.5, 0.98].indexed) {
    _lantern(
      c,
      w * x,
      h * (0.08 + 0.06 * i),
      h * 0.13,
      0.06 * math.sin(_tau * (t * 2 + i * 0.4)),
      const Color(0xFFFFD54F),
    );
  }

  // Podium with leaves.
  final pc = Offset(w * 0.75, h * 0.86);
  final rx = h * 0.56;
  final ry = h * 0.075;
  final leaf = Paint()..color = const Color(0xFF7CCB97).withValues(alpha: 0.8);
  for (final dir in [-1.0, 1.0]) {
    for (final (k, ang) in [0.55, 1.0].indexed) {
      c.save();
      c.translate(pc.dx + dir * rx * (0.9 + 0.08 * k), pc.dy - h * 0.02);
      c.rotate(dir * ang);
      c.drawOval(
        Rect.fromCenter(
          center: Offset(0, -h * 0.1),
          width: h * 0.11,
          height: h * 0.22,
        ),
        leaf,
      );
      c.restore();
    }
  }
  c.drawRect(
    Rect.fromLTRB(pc.dx - rx, pc.dy, pc.dx + rx, pc.dy + h * 0.09),
    Paint()..color = const Color(0xFF5FAF7E),
  );
  c.drawOval(
    Rect.fromCenter(
      center: pc + Offset(0, h * 0.09),
      width: rx * 2,
      height: ry * 2,
    ),
    Paint()..color = const Color(0xFF4E9E6D),
  );
  c.drawOval(
    Rect.fromCenter(center: pc, width: rx * 2, height: ry * 2),
    Paint()..color = const Color(0xFF8ED3A5),
  );

  // Cow behind, goat in front.
  _cow(c, Offset(w * 0.8, h * 0.54), h * 0.6, t);
  _goat(c, Offset(w * 0.665, h * 0.69), h * 0.36, t);
}

/// Thick neck from the body up to the head, outlined like the rest.
void _neck(
  Canvas c,
  Offset from,
  Offset to,
  double width,
  Color color,
  Paint outline,
) {
  final path = Path()
    ..moveTo(from.dx, from.dy)
    ..lineTo(to.dx, to.dy);
  c.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width + outline.strokeWidth * 2
      ..color = outline.color,
  );
  c.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width
      ..color = color,
  );
}

/// Cartoon cow, side body facing left with its face to the viewer.
/// [o] is the middle of the body, [u] its length.
void _cow(Canvas c, Offset o, double u, double t) {
  Offset p(double x, double y) => o + Offset(x * u, y * u);
  const brown = Color(0xFFA65E3A);
  const dark = Color(0xFF7A4024);
  const light = Color(0xFFC98A63);
  final outline = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(1, u * 0.012)
    ..color = const Color(0xFF3E2015);

  // Legs (far ones darker).
  for (final (x, far) in [
    (-0.33, true),
    (-0.2, false),
    (0.22, true),
    (0.35, false),
  ]) {
    final r = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        p(x - 0.045, 0.05).dx,
        p(0, 0.05).dy,
        p(x + 0.045, 0).dx,
        p(0, 0.43).dy,
      ),
      Radius.circular(u * 0.03),
    );
    c.drawRRect(r, Paint()..color = far ? dark : brown);
    c.drawRRect(r, outline);
    c.drawRect(
      Rect.fromLTRB(r.left, p(0, 0.39).dy, r.right, r.bottom),
      Paint()..color = const Color(0xFF2E1A10),
    );
  }

  // Tail, swishing.
  final swish = 0.05 * math.sin(_tau * t * 2);
  final tail = Path()
    ..moveTo(p(0.44, -0.12).dx, p(0.44, -0.12).dy)
    ..quadraticBezierTo(
      p(0.56, 0).dx,
      p(0.56, 0).dy,
      p(0.5 + swish, 0.26).dx,
      p(0.5 + swish, 0.26).dy,
    );
  c.drawPath(
    tail,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = u * 0.025
      ..strokeCap = StrokeCap.round
      ..color = brown,
  );
  c.drawOval(
    Rect.fromCenter(
      center: p(0.5 + swish, 0.29),
      width: u * 0.05,
      height: u * 0.09,
    ),
    Paint()..color = dark,
  );

  final bob = u * 0.01 * math.sin(_tau * t * 2);
  final hc = p(-0.48, -0.2) + Offset(0, bob);
  _neck(c, p(-0.34, -0.06), hc + Offset(0, u * 0.04), u * 0.17, brown, outline);

  // Body with patches.
  final body = RRect.fromRectAndRadius(
    Rect.fromLTRB(p(-0.46, 0).dx, p(0, -0.21).dy, p(0.46, 0).dx, p(0, 0.17).dy),
    Radius.circular(u * 0.16),
  );
  c.drawRRect(body, Paint()..color = brown);
  c.save();
  c.clipRRect(body);
  c.drawOval(
    Rect.fromCenter(center: p(0.12, -0.04), width: u * 0.3, height: u * 0.2),
    Paint()..color = dark.withValues(alpha: 0.55),
  );
  c.drawOval(
    Rect.fromCenter(center: p(-0.15, 0.16), width: u * 0.5, height: u * 0.14),
    Paint()..color = light,
  );
  c.restore();
  c.drawRRect(body, outline);

  // Head, bobbing slightly.
  // Ears.
  for (final dir in [-1.0, 1.0]) {
    c.save();
    c.translate(hc.dx + dir * u * 0.15, hc.dy - u * 0.06);
    c.rotate(dir * 0.5);
    final ear = Rect.fromCenter(
      center: Offset.zero,
      width: u * 0.14,
      height: u * 0.07,
    );
    c.drawOval(ear, Paint()..color = brown);
    c.drawOval(
      ear.deflate(u * 0.015),
      Paint()..color = const Color(0xFFE6A08A),
    );
    c.drawOval(ear, outline);
    c.restore();
  }
  // Horns.
  for (final dir in [-1.0, 1.0]) {
    final horn = Path()
      ..moveTo(hc.dx + dir * u * 0.07, hc.dy - u * 0.1)
      ..quadraticBezierTo(
        hc.dx + dir * u * 0.17,
        hc.dy - u * 0.12,
        hc.dx + dir * u * 0.17,
        hc.dy - u * 0.2,
      );
    c.drawPath(
      horn,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = u * 0.03
        ..color = const Color(0xFFF5EFE6),
    );
  }
  final head = RRect.fromRectAndRadius(
    Rect.fromCenter(center: hc, width: u * 0.24, height: u * 0.28),
    Radius.circular(u * 0.1),
  );
  c.drawRRect(head, Paint()..color = brown);
  c.drawRRect(head, outline);
  // Muzzle, nostrils, eyes.
  final muzzle = RRect.fromRectAndRadius(
    Rect.fromCenter(
      center: hc + Offset(0, u * 0.09),
      width: u * 0.2,
      height: u * 0.11,
    ),
    Radius.circular(u * 0.05),
  );
  c.drawRRect(muzzle, Paint()..color = const Color(0xFFE9A3A0));
  c.drawRRect(muzzle, outline);
  final ink = Paint()..color = const Color(0xFF2B1810);
  for (final dir in [-1.0, 1.0]) {
    c.drawCircle(hc + Offset(dir * u * 0.04, u * 0.09), u * 0.013, ink);
    c.drawCircle(hc + Offset(dir * u * 0.06, -u * 0.02), u * 0.017, ink);
  }
}

/// Cartoon goat (cream with brown patches), face to the viewer.
void _goat(Canvas c, Offset o, double u, double t) {
  Offset p(double x, double y) => o + Offset(x * u, y * u);
  const cream = Color(0xFFF6EEDF);
  const tan = Color(0xFFC08A55);
  final outline = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(1, u * 0.018)
    ..color = const Color(0xFF4A3320);

  for (final x in [-0.3, -0.16, 0.2, 0.33]) {
    final r = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        p(x - 0.035, 0).dx,
        p(0, 0.05).dy,
        p(x + 0.035, 0).dx,
        p(0, 0.44).dy,
      ),
      Radius.circular(u * 0.03),
    );
    c.drawRRect(r, Paint()..color = cream);
    c.drawRRect(r, outline);
    c.drawRect(
      Rect.fromLTRB(r.left, p(0, 0.4).dy, r.right, r.bottom),
      Paint()..color = const Color(0xFF3A2A1C),
    );
  }

  // Short tail flicking up.
  final flick = 0.04 * math.sin(_tau * t * 3);
  c.drawPath(
    Path()
      ..moveTo(p(0.4, -0.08).dx, p(0.4, -0.08).dy)
      ..lineTo(p(0.5, -0.2 - flick).dx, p(0.5, -0.2 - flick).dy)
      ..lineTo(p(0.43, -0.02).dx, p(0.43, -0.02).dy)
      ..close(),
    Paint()..color = cream,
  );

  final hc = p(-0.44, -0.33);
  _neck(c, p(-0.3, -0.04), hc + Offset(0, u * 0.08), u * 0.13, tan, outline);

  final body = RRect.fromRectAndRadius(
    Rect.fromLTRB(p(-0.42, 0).dx, p(0, -0.17).dy, p(0.42, 0).dx, p(0, 0.14).dy),
    Radius.circular(u * 0.14),
  );
  c.drawRRect(body, Paint()..color = cream);
  c.save();
  c.clipRRect(body);
  c.drawOval(
    Rect.fromCenter(center: p(0.25, -0.12), width: u * 0.5, height: u * 0.24),
    Paint()..color = tan,
  );
  c.drawOval(
    Rect.fromCenter(center: p(-0.38, -0.08), width: u * 0.3, height: u * 0.3),
    Paint()..color = tan,
  );
  c.restore();
  c.drawRRect(body, outline);

  // Horns curving back.
  for (final dir in [-1.0, 1.0]) {
    c.drawPath(
      Path()
        ..moveTo(hc.dx + dir * u * 0.05, hc.dy - u * 0.12)
        ..quadraticBezierTo(
          hc.dx + dir * u * 0.12,
          hc.dy - u * 0.3,
          hc.dx + dir * u * 0.24,
          hc.dy - u * 0.24,
        ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = u * 0.04
        ..color = const Color(0xFFB9B2A6),
    );
  }
  // Droopy ears.
  for (final dir in [-1.0, 1.0]) {
    c.save();
    c.translate(hc.dx + dir * u * 0.13, hc.dy - u * 0.02);
    c.rotate(dir * -0.9);
    final ear = Rect.fromCenter(
      center: Offset(0, u * 0.07),
      width: u * 0.08,
      height: u * 0.2,
    );
    c.drawOval(ear, Paint()..color = tan);
    c.drawOval(ear, outline);
    c.restore();
  }
  // Beard.
  c.drawPath(
    Path()
      ..moveTo(hc.dx - u * 0.05, hc.dy + u * 0.14)
      ..lineTo(hc.dx, hc.dy + u * 0.3)
      ..lineTo(hc.dx + u * 0.05, hc.dy + u * 0.14)
      ..close(),
    Paint()..color = const Color(0xFF8A6239),
  );
  // Long face: tan with a white blaze.
  final face = Rect.fromCenter(center: hc, width: u * 0.2, height: u * 0.34);
  c.drawOval(face, Paint()..color = tan);
  c.drawOval(
    Rect.fromCenter(
      center: hc + Offset(0, u * 0.04),
      width: u * 0.08,
      height: u * 0.24,
    ),
    Paint()..color = cream,
  );
  c.drawOval(face, outline);
  final ink = Paint()..color = const Color(0xFF2B1810);
  for (final dir in [-1.0, 1.0]) {
    c.drawCircle(hc + Offset(dir * u * 0.05, -u * 0.03), u * 0.018, ink);
    c.drawCircle(hc + Offset(dir * u * 0.025, u * 0.14), u * 0.01, ink);
  }
}

// ── Ramadan ─────────────────────────────────────────────────────────────────

void _paintRamadan(Canvas c, Size s, double t) {
  final h = s.height;
  final w = s.width;
  _stars(c, s, t, count: 50);
  _crescent(c, Offset(w * 0.64, h * 0.27), h * 0.16);
  for (final (i, x) in [0.42, 0.97].indexed) {
    _lantern(
      c,
      w * x,
      h * (0.1 + 0.1 * i),
      h * 0.17,
      0.07 * math.sin(_tau * (t * 2 + i * 0.4)),
      i == 0 ? const Color(0xFFFFB74D) : const Color(0xFFFF7043),
    );
  }
  // Faint mosque far behind.
  _mosque(c, s, w * 0.6, h * 0.08, const Color(0xFF150F38));
  // Moonlight behind the praying man.
  final man = Offset(w * 0.83, h * 0.92);
  _glow(c, man - Offset(0, h * 0.28), h * 0.42, const Color(0xFFFFE6A8), 0.4);
  _prayingMan(c, man, h * 0.56);
}

/// A man seated on a prayer mat, both hands raised in dua (front view).
/// [base] is the middle of where he sits; [u] his height.
void _prayingMan(Canvas c, Offset base, double u) {
  const body = Color(0xFF0E0A2A);
  final rim = Paint()
    ..color = const Color(0xFFFFD98A).withValues(alpha: 0.75)
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(1.5, u * 0.012)
    ..strokeJoin = StrokeJoin.round;
  final fill = Paint()..color = body;
  Offset p(double x, double y) => base + Offset(x * u, y * u);

  // Prayer mat in perspective.
  final mat = Path()
    ..moveTo(p(-0.44, 0.07).dx, p(-0.44, 0.07).dy)
    ..lineTo(p(0.44, 0.07).dx, p(0.44, 0.07).dy)
    ..lineTo(p(0.36, -0.06).dx, p(0.36, -0.06).dy)
    ..lineTo(p(-0.36, -0.06).dx, p(-0.36, -0.06).dy)
    ..close();
  c.drawPath(mat, Paint()..color = const Color(0xFF8E1B2B));
  c.drawPath(
    mat,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, u * 0.012)
      ..color = const Color(0xFFE9B949),
  );

  // Robe: shoulders to a wide kneeling base.
  final robe = Path()
    ..moveTo(p(-0.07, -0.66).dx, p(-0.07, -0.66).dy)
    ..lineTo(p(0.07, -0.66).dx, p(0.07, -0.66).dy)
    ..quadraticBezierTo(
      p(0.2, -0.65).dx,
      p(0.2, -0.65).dy,
      p(0.22, -0.54).dx,
      p(0.22, -0.54).dy,
    )
    ..lineTo(p(0.3, -0.1).dx, p(0.3, -0.1).dy)
    ..quadraticBezierTo(
      p(0.34, 0.0).dx,
      p(0.34, 0.0).dy,
      p(0.26, 0.0).dx,
      p(0.26, 0.0).dy,
    )
    ..lineTo(p(-0.26, 0.0).dx, p(-0.26, 0.0).dy)
    ..quadraticBezierTo(
      p(-0.34, 0.0).dx,
      p(-0.34, 0.0).dy,
      p(-0.3, -0.1).dx,
      p(-0.3, -0.1).dy,
    )
    ..lineTo(p(-0.22, -0.54).dx, p(-0.22, -0.54).dy)
    ..quadraticBezierTo(
      p(-0.2, -0.65).dx,
      p(-0.2, -0.65).dy,
      p(-0.07, -0.66).dx,
      p(-0.07, -0.66).dy,
    )
    ..close();
  c.drawPath(robe, fill);
  c.drawPath(robe, rim);

  // Head with beard.
  final head = Path.combine(
    PathOperation.union,
    Path()..addOval(Rect.fromCircle(center: p(0, -0.79), radius: u * 0.095)),
    Path()..addOval(
      Rect.fromCenter(center: p(0, -0.715), width: u * 0.12, height: u * 0.09),
    ),
  );
  c.drawPath(head, fill);
  c.drawPath(head, rim);
  // White prayer cap (tupi).
  c.drawArc(
    Rect.fromCircle(center: p(0, -0.8), radius: u * 0.1),
    math.pi,
    math.pi,
    true,
    Paint()..color = const Color(0xFFF7F3E8),
  );

  // Arms raised: shoulder → elbow → open palms in front of the chest.
  for (final side in [-1.0, 1.0]) {
    final arm = Path()
      ..moveTo(p(side * 0.19, -0.56).dx, p(side * 0.19, -0.56).dy)
      ..lineTo(p(side * 0.29, -0.3).dx, p(side * 0.29, -0.3).dy)
      ..lineTo(p(side * 0.14, -0.42).dx, p(side * 0.14, -0.42).dy);
    c.drawPath(
      arm,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = u * 0.075 + rim.strokeWidth * 2
        ..color = rim.color,
    );
    c.drawPath(
      arm,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = u * 0.075
        ..color = body,
    );
    // Open palm, tilted outwards and facing up.
    c.save();
    final palm = p(side * 0.11, -0.48);
    c.translate(palm.dx, palm.dy);
    c.rotate(side * 0.55);
    final r = Rect.fromCenter(
      center: Offset.zero,
      width: u * 0.1,
      height: u * 0.145,
    );
    c.drawOval(r.inflate(rim.strokeWidth), Paint()..color = rim.color);
    c.drawOval(r, fill);
    c.restore();
  }
}

// ── Pohela Baishakh ─────────────────────────────────────────────────────────

void _paintBaishakh(Canvas c, Size s, double t) {
  final h = s.height;
  final w = s.width;

  // Faint alpona in the corner of the yellow ground.
  _alpona(c, Offset(w * 0.02, h * 1.02), h * 0.38, const Color(0x33C62828));

  // Festive bunting from the top-left corner.
  const flagColors = [
    Color(0xFFE53935),
    Color(0xFF1B8A5A),
    Color(0xFF26A69A),
    Color(0xFFFF7043),
  ];
  final sag = h * 0.06 + 2 * math.sin(_tau * t * 2);
  final string = Path()
    ..moveTo(0, h * 0.14)
    ..quadraticBezierTo(w * 0.22, h * 0.1 + sag, w * 0.48, 0);
  c.drawPath(
    string,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFF5D4037),
  );
  final metric = string.computeMetrics().first;
  const flags = 8;
  for (var i = 0; i < flags; i++) {
    final at = metric.getTangentForOffset(metric.length * (i + 0.5) / flags)!;
    final f = h * 0.075;
    c.drawPath(
      Path()
        ..moveTo(at.position.dx - f * 0.5, at.position.dy)
        ..lineTo(at.position.dx + f * 0.5, at.position.dy)
        ..lineTo(at.position.dx, at.position.dy + f * 1.15)
        ..close(),
      Paint()..color = flagColors[i % flagColors.length],
    );
  }

  _pennant(c, s, t);

  // Flowering vine rising behind the peacock.
  final vine = Path()
    ..moveTo(w * 0.47, h * 0.92)
    ..cubicTo(w * 0.43, h * 0.6, w * 0.52, h * 0.42, w * 0.47, h * 0.16);
  _stem(c, vine, h * 0.012);
  _leaf(c, Offset(w * 0.455, h * 0.62), h * 0.07, -0.9);
  _leaf(c, Offset(w * 0.5, h * 0.45), h * 0.06, 0.8);
  _leaf(c, Offset(w * 0.46, h * 0.3), h * 0.06, -0.7);
  _rose(c, Offset(w * 0.47, h * 0.15), h * 0.07, t);
  _rose(c, Offset(w * 0.43, h * 0.48), h * 0.05, t + 0.3);

  // Branch the peacock sits on, with leaves and roses.
  final branch = Path()
    ..moveTo(w * 0.5, h * 0.78)
    ..quadraticBezierTo(w * 0.72, h * 0.66, w * 1.02, h * 0.6);
  _stem(c, branch, h * 0.022, color: const Color(0xFF6D4C41));
  _leaf(c, Offset(w * 0.6, h * 0.76), h * 0.065, 0.6);
  _leaf(c, Offset(w * 0.82, h * 0.7), h * 0.07, 0.4);
  _leaf(c, Offset(w * 0.93, h * 0.55), h * 0.06, -0.6);
  _rose(c, Offset(w * 0.73, h * 0.77), h * 0.065, t + 0.6);
  _rose(c, Offset(w * 0.96, h * 0.7), h * 0.06, t + 0.1);

  _peacock(c, Offset(w * 0.64, h * 0.47), h, t);

  // Corner leaf sprays.
  for (final (o, a) in [
    (Offset(w * 0.98, h * 0.98), -2.2),
    (Offset(w * 0.56, h * 1.0), -1.2),
  ]) {
    for (var k = 0; k < 3; k++) {
      _leaf(c, o, h * (0.09 - k * 0.015), a + k * 0.45);
    }
  }
}

/// Red swallow-tail pennant hanging on the right with শুভ নববর্ষ.
void _pennant(Canvas c, Size s, double t) {
  final h = s.height;
  final w = s.width;
  final left = w * 0.79;
  final right = w * 0.99;
  final bottom = h * 0.66;
  final notch = h * 0.1;
  c.save();
  // Gentle sway around the top.
  c.translate((left + right) / 2, 0);
  c.rotate(0.015 * math.sin(_tau * t * 2));
  c.translate(-(left + right) / 2, 0);
  final shape = Path()
    ..moveTo(left, 0)
    ..lineTo(right, 0)
    ..lineTo(right, bottom)
    ..lineTo((left + right) / 2, bottom - notch)
    ..lineTo(left, bottom)
    ..close();
  c.drawShadow(shape, Colors.black, 4, false);
  c.drawPath(shape, Paint()..color = const Color(0xFFE53935));
  // Dashed white border inside.
  final inset = (right - left) * 0.08;
  final border = Path()
    ..moveTo(left + inset, 0)
    ..lineTo(left + inset, bottom - inset * 1.4)
    ..lineTo((left + right) / 2, bottom - notch - inset * 1.1)
    ..lineTo(right - inset, bottom - inset * 1.4)
    ..lineTo(right - inset, 0);
  final dash = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..color = Colors.white.withValues(alpha: 0.9);
  for (final m in border.computeMetrics()) {
    for (var d = 0.0; d < m.length; d += 7) {
      c.drawPath(m.extractPath(d, math.min(d + 4, m.length)), dash);
    }
  }
  // শুভ নববর্ষ, two lines, sized to fit.
  final tp = TextPainter(
    text: TextSpan(
      text: '\u09b6\u09c1\u09ad\n\u09a8\u09ac\u09ac\u09b0\u09cd\u09b7',
      style: TextStyle(
        color: Colors.white,
        fontSize: h * 0.1,
        fontWeight: FontWeight.w900,
        height: 1.15,
      ),
    ),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
  )..layout();
  // Shrink to fit the pennant (Bengali glyph widths vary by font).
  final room = (right - left) - inset * 3;
  final scale = math.min(1.0, room / tp.width);
  c.save();
  c.translate((left + right) / 2, h * 0.1);
  c.scale(scale);
  tp.paint(c, Offset(-tp.width / 2, 0));
  c.restore();
  c.restore();
}

/// Stem or branch along [path].
void _stem(Canvas c, Path path, double width, {Color? color}) {
  c.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width
      ..color = color ?? const Color(0xFF2E7D32),
  );
}

/// Folk-art leaf: green with a light midrib, pointing along [angle].
void _leaf(Canvas c, Offset base, double size, double angle) {
  final len = size * 1.45;
  c.save();
  c.translate(base.dx, base.dy);
  c.rotate(angle);
  final leaf = Path()
    ..moveTo(0, 0)
    ..quadraticBezierTo(len * 0.5, -len * 0.38, len, 0)
    ..quadraticBezierTo(len * 0.5, len * 0.38, 0, 0)
    ..close();
  c.drawPath(leaf, Paint()..color = const Color(0xFF2E9D4F));
  c.drawLine(
    Offset(len * 0.1, 0),
    Offset(len * 0.85, 0),
    Paint()
      ..strokeWidth = 1
      ..color = const Color(0xFFB9F6CA),
  );
  c.restore();
}

/// Rickshaw-art rose: red bloom with white swirls; gently "breathes".
void _rose(Canvas c, Offset o, double r, double t) {
  final rr = r * (1 + 0.04 * math.sin(_tau * t * 2));
  c.drawCircle(o, rr * 1.05, Paint()..color = const Color(0xFF8E1B1B));
  c.drawCircle(o, rr, Paint()..color = const Color(0xFFE53935));
  final swirl = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(1, rr * 0.09)
    ..strokeCap = StrokeCap.round
    ..color = Colors.white.withValues(alpha: 0.9);
  for (final (k, start) in [0.2, 2.3, 4.4].indexed) {
    c.drawArc(
      Rect.fromCircle(center: o, radius: rr * (0.78 - k * 0.2)),
      start,
      2.6,
      false,
      swirl,
    );
  }
  c.drawCircle(o, rr * 0.16, Paint()..color = const Color(0xFFFFD54F));
}

/// Folk-art peacock facing right: navy body, striped wing, crest, and a
/// long tail of eyed feathers sweeping down-left. [o] = body, [u] = scale.
void _peacock(Canvas c, Offset o, double u, double t) {
  const navy = Color(0xFF173A8C);
  const blue = Color(0xFF2B6CD8);
  final sway = 0.05 * math.sin(_tau * t);
  final tailBase = o + Offset(-u * 0.06, u * 0.1);

  // Tail feathers, back to front.
  for (var k = 8; k >= 0; k--) {
    final a = (100 + k * 11.5) * math.pi / 180 + sway;
    final len = u * (0.46 + 0.04 * math.sin(k * 1.7));
    final dir = Offset(math.cos(a), math.sin(a));
    c.save();
    c.translate(tailBase.dx, tailBase.dy);
    c.rotate(a);
    final feather = Rect.fromCenter(
      center: Offset(len * 0.55, 0),
      width: len * 0.95,
      height: u * 0.13,
    );
    c.drawOval(feather, Paint()..color = navy);
    c.drawOval(
      feather,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xFF7FB3FF),
    );
    // The "eye" near the tip: pink, yellow, blue, dark.
    final eye = Offset(len * 0.82, 0);
    for (final (rw, rh, col) in [
      (0.1, 0.085, const Color(0xFFF06292)),
      (0.075, 0.063, const Color(0xFFFFD54F)),
      (0.05, 0.042, const Color(0xFF29B6F6)),
      (0.022, 0.02, const Color(0xFF0D1B4A)),
    ]) {
      c.drawOval(
        Rect.fromCenter(center: eye, width: u * rw, height: u * rh),
        Paint()..color = col,
      );
    }
    c.restore();
    // Fine white rays along the feather.
    c.drawLine(
      tailBase,
      tailBase + dir * len * 0.4,
      Paint()
        ..strokeWidth = 0.8
        ..color = Colors.white.withValues(alpha: 0.5),
    );
  }

  // Legs on the branch.
  final legs = Paint()
    ..strokeWidth = u * 0.012
    ..strokeCap = StrokeCap.round
    ..color = const Color(0xFF5D4037);
  c.drawLine(
    o + Offset(u * 0.0, u * 0.08),
    o + Offset(-u * 0.01, u * 0.2),
    legs,
  );
  c.drawLine(
    o + Offset(u * 0.05, u * 0.07),
    o + Offset(u * 0.06, u * 0.19),
    legs,
  );

  // Neck up to the head.
  final head = o + Offset(u * 0.13, -u * 0.27);
  final neck = Path()
    ..moveTo(o.dx + u * 0.02, o.dy - u * 0.02)
    ..quadraticBezierTo(
      o.dx + u * 0.16,
      o.dy - u * 0.08,
      head.dx - u * 0.01,
      head.dy + u * 0.03,
    );
  c.drawPath(
    neck,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = u * 0.075
      ..color = blue,
  );

  // Body.
  c.save();
  c.translate(o.dx, o.dy);
  c.rotate(-0.45);
  final body = Rect.fromCenter(
    center: Offset.zero,
    width: u * 0.3,
    height: u * 0.18,
  );
  c.drawOval(
    body,
    Paint()
      ..shader = const LinearGradient(colors: [navy, blue]).createShader(body),
  );
  // Striped wing: orange, yellow, pink bands (rickshaw-art style).
  c.save();
  final wing = Rect.fromCenter(
    center: Offset(-u * 0.03, u * 0.005),
    width: u * 0.22,
    height: u * 0.12,
  );
  c.clipPath(Path()..addOval(wing));
  for (final (k, col) in [
    const Color(0xFFFF8F00),
    const Color(0xFFFFD54F),
    const Color(0xFFF06292),
    const Color(0xFF26A69A),
  ].indexed) {
    c.drawOval(
      Rect.fromCenter(
        center: wing.center + Offset(u * 0.03 * k, 0),
        width: wing.width,
        height: wing.height * (1 - k * 0.12),
      ),
      Paint()..color = col,
    );
  }
  c.restore();
  c.drawOval(
    wing,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.8),
  );
  c.restore();

  // Head, beak, eye and crest.
  c.drawCircle(head, u * 0.045, Paint()..color = blue);
  c.drawPath(
    Path()
      ..moveTo(head.dx + u * 0.035, head.dy - u * 0.01)
      ..lineTo(head.dx + u * 0.085, head.dy + u * 0.01)
      ..lineTo(head.dx + u * 0.035, head.dy + u * 0.02)
      ..close(),
    Paint()..color = const Color(0xFFFF8F00),
  );
  c.drawCircle(
    head + Offset(u * 0.012, -u * 0.008),
    u * 0.014,
    Paint()..color = Colors.white,
  );
  c.drawCircle(
    head + Offset(u * 0.016, -u * 0.008),
    u * 0.007,
    Paint()..color = Colors.black,
  );
  for (final dx in [-0.03, 0.0, 0.03]) {
    final tip = head + Offset(u * (dx - 0.005), -u * 0.11);
    c.drawLine(
      head + Offset(0, -u * 0.04),
      tip,
      Paint()
        ..strokeWidth = 1.2
        ..color = navy,
    );
    c.drawCircle(tip, u * 0.014, Paint()..color = const Color(0xFFE53935));
  }
}

/// Alpona rosette: petals, rings and dots, as drawn on Pohela Baishakh.
void _alpona(Canvas c, Offset o, double r, Color color) {
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(1.2, r * 0.035)
    ..color = color;
  final fill = Paint()..color = color;
  c.drawCircle(o, r * 0.16, fill);
  c.drawCircle(o, r * 0.3, stroke);
  for (var i = 0; i < 8; i++) {
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(i * _tau / 8);
    c.drawOval(
      Rect.fromCenter(
        center: Offset(0, -r * 0.55),
        width: r * 0.26,
        height: r * 0.5,
      ),
      stroke,
    );
    c.drawCircle(Offset(0, -r * 0.92), r * 0.05, fill);
    c.restore();
  }
  c.drawCircle(o, r * 0.82, stroke);
}

// ── Christmas ───────────────────────────────────────────────────────────────

void _paintChristmas(Canvas c, Size s, double t) {
  final h = s.height;
  final w = s.width;
  _stars(c, s, t, count: 25, top: 0.5);

  // Snowy ground.
  c.drawPath(
    Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.9)
      ..quadraticBezierTo(w * 0.3, h * 0.82, w * 0.6, h * 0.88)
      ..quadraticBezierTo(w * 0.85, h * 0.8, w, h * 0.86)
      ..lineTo(w, h)
      ..close(),
    Paint()..color = const Color(0xFFEFF6FF),
  );

  // Tree.
  final cx = w * 0.79;
  final top = h * 0.14;
  final bottom = h * 0.84;
  final half = h * 0.3;
  c.drawRect(
    Rect.fromLTRB(
      cx - h * 0.035,
      bottom - h * 0.02,
      cx + h * 0.035,
      bottom + h * 0.06,
    ),
    Paint()..color = const Color(0xFF6D4C41),
  );
  final green = Paint()
    ..shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF43A047), Color(0xFF1B5E20)],
    ).createShader(Rect.fromLTRB(cx - half, top, cx + half, bottom));
  for (var i = 0; i < 3; i++) {
    final tTop = top + (bottom - top) * i * 0.24;
    final tBottom = top + (bottom - top) * (0.45 + i * 0.275);
    final tw = half * (0.6 + i * 0.2);
    c.drawPath(
      Path()
        ..moveTo(cx, tTop)
        ..lineTo(cx + tw, tBottom)
        ..quadraticBezierTo(cx, tBottom + h * 0.04, cx - tw, tBottom)
        ..close(),
      green,
    );
  }

  // Twinkling string of lights draped across the tree.
  const bulbs = [
    Color(0xFFFFD54F),
    Color(0xFFFF5252),
    Color(0xFF40C4FF),
    Color(0xFF69F0AE),
  ];
  for (var row = 0; row < 3; row++) {
    final y0 = top + (bottom - top) * (0.32 + row * 0.24);
    final span = half * (0.45 + row * 0.22);
    for (var i = 0; i <= 6; i++) {
      final f = i / 6;
      final x = cx - span + 2 * span * f;
      final y = y0 + math.sin(f * math.pi) * h * 0.04 - (f - 0.5) * h * 0.06;
      final on = ((t * 8).floor() + i + row) % 2 == 0;
      final color = bulbs[(i + row) % bulbs.length];
      if (on) _glow(c, Offset(x, y), h * 0.035, color, 0.8);
      c.drawCircle(
        Offset(x, y),
        h * 0.014,
        Paint()..color = on ? color : color.withValues(alpha: 0.45),
      );
    }
  }

  // Shining star on top.
  final pulse = 0.5 + 0.5 * math.sin(_tau * t * 3);
  final starAt = Offset(cx, top - h * 0.01);
  _glow(c, starAt, h * (0.12 + 0.05 * pulse), const Color(0xFFFFE082), 0.7);
  c.drawPath(
    _starPath(starAt, h * 0.075, rot: 0.15 * math.sin(_tau * t)),
    Paint()..color = const Color(0xFFFFD54F),
  );

  // Gifts.
  _gift(
    c,
    Rect.fromLTWH(cx - half * 1.15, bottom - h * 0.07, h * 0.15, h * 0.13),
    const Color(0xFFE53935),
    const Color(0xFFFFD54F),
  );
  _gift(
    c,
    Rect.fromLTWH(cx + half * 0.55, bottom - h * 0.03, h * 0.12, h * 0.1),
    const Color(0xFF1E88E5),
    Colors.white,
  );
  _gift(
    c,
    Rect.fromLTWH(cx - half * 0.7, bottom + h * 0.0, h * 0.11, h * 0.08),
    const Color(0xFF8E24AA),
    const Color(0xFF69F0AE),
  );

  // Falling snow.
  final rnd = math.Random(3);
  final flake = Paint()..color = Colors.white.withValues(alpha: 0.85);
  for (var i = 0; i < 70; i++) {
    final x0 = rnd.nextDouble() * w;
    final y0 = rnd.nextDouble() * h;
    final speed = 0.6 + rnd.nextDouble() * 0.8;
    final r = 0.8 + rnd.nextDouble() * 1.8;
    final y = (y0 + t * h * speed * 2) % (h + 6) - 3;
    final x = x0 + 6 * math.sin(_tau * (t * 2 + i * 0.13));
    c.drawCircle(Offset(x, y), r, flake);
  }
}

/// Gift box with ribbon and bow.
void _gift(Canvas c, Rect r, Color box, Color ribbon) {
  c.drawRRect(
    RRect.fromRectAndRadius(r, const Radius.circular(2)),
    Paint()..color = box,
  );
  final rp = Paint()..color = ribbon;
  c.drawRect(
    Rect.fromCenter(center: r.center, width: r.width * 0.16, height: r.height),
    rp,
  );
  c.drawRect(
    Rect.fromCenter(center: r.center, width: r.width, height: r.height * 0.14),
    rp,
  );
  final bow = r.width * 0.22;
  c.drawOval(
    Rect.fromCenter(
      center: Offset(r.center.dx - bow * 0.6, r.top - bow * 0.3),
      width: bow * 1.2,
      height: bow * 0.8,
    ),
    rp,
  );
  c.drawOval(
    Rect.fromCenter(
      center: Offset(r.center.dx + bow * 0.6, r.top - bow * 0.3),
      width: bow * 1.2,
      height: bow * 0.8,
    ),
    rp,
  );
}

// ── Bijoy Dibosh (Victory Day, 16 December) ─────────────────────────────────

void _paintBijoy(Canvas c, Size s, double t) {
  final h = s.height;
  final w = s.width;
  final cx = w * 0.78;
  final base = h * 0.84;

  // Celebration sparkles in red, green and gold.
  final rnd = math.Random(16);
  const sparkColors = [Color(0xFFFFD54F), Color(0xFFF42A41), Colors.white];
  for (var i = 0; i < 14; i++) {
    final o = Offset(
      w * (0.4 + rnd.nextDouble() * 0.6),
      h * rnd.nextDouble() * 0.7,
    );
    final a = 0.5 + 0.5 * math.sin(_tau * (t * 3 + rnd.nextDouble()));
    _sparkle(
      c,
      o,
      2 + 3 * a,
      sparkColors[i % 3].withValues(alpha: 0.3 + 0.6 * a),
    );
  }

  // The red sun of the flag, softly glowing.
  final sun = Offset(cx, base - h * 0.4);
  final pulse = 0.5 + 0.5 * math.sin(_tau * t * 2);
  _glow(c, sun, h * (0.42 + 0.04 * pulse), const Color(0xFFF42A41), 0.45);
  c.drawCircle(sun, h * 0.3, Paint()..color = const Color(0xFFE4202F));

  // National Martyrs' Memorial: seven nested triangular planes, the
  // middle one tallest; lit from the left.
  for (var i = 6; i >= 0; i--) {
    final height = h * 0.74 * (1 - i * 0.1);
    final half = h * (0.035 + i * 0.075);
    final top = Offset(cx, base - height);
    Path side(double dir) => Path()
      ..moveTo(top.dx, top.dy)
      ..quadraticBezierTo(
        cx + dir * half * 0.12,
        base - height * 0.22,
        cx + dir * half,
        base,
      )
      ..lineTo(cx, base)
      ..close();
    final shade = 1 - i * 0.07;
    c.drawPath(
      side(-1),
      Paint()
        ..color = Color.lerp(Colors.white, const Color(0xFF9AA5A0), 1 - shade)!,
    );
    c.drawPath(
      side(1),
      Paint()
        ..color = Color.lerp(
          const Color(0xFFD5DBD8),
          const Color(0xFF6E7A75),
          1 - shade,
        )!,
    );
    // Thin edges so each plane stands out from the one behind it.
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = const Color(0xFF7D8984).withValues(alpha: 0.6);
    c.drawPath(side(-1), edge);
    c.drawPath(side(1), edge);
  }
  // Platform steps.
  final step = Paint()..color = const Color(0xFFE8ECEA);
  c.drawRect(
    Rect.fromLTRB(cx - h * 0.6, base, cx + h * 0.6, base + h * 0.03),
    step,
  );
  c.drawRect(
    Rect.fromLTRB(
      cx - h * 0.72,
      base + h * 0.045,
      cx + h * 0.72,
      base + h * 0.07,
    ),
    Paint()..color = const Color(0xFFC9D1CD),
  );

  // Two white doves flying across the sun.
  for (var i = 0; i < 2; i++) {
    final x = cx + h * (0.08 + i * 0.14) + 6 * math.sin(_tau * (t + i * 0.3));
    final y =
        sun.dy - h * (0.06 + i * 0.07) + 4 * math.cos(_tau * (t * 2 + i * 0.5));
    _dove(
      c,
      Offset(x, y),
      h * (0.07 - i * 0.012),
      math.sin(_tau * (t * 4 + i * 0.5)),
    );
  }
}

/// Small white dove; [flap] in -1..1 moves the wings.
void _dove(Canvas c, Offset o, double size, double flap) {
  final p = Paint()..color = Colors.white;
  final wing = size * (0.55 + 0.25 * flap);
  final body = Path()
    ..addOval(
      Rect.fromCenter(center: o, width: size * 0.9, height: size * 0.32),
    );
  c.drawPath(body, p);
  c.drawCircle(o + Offset(size * 0.45, -size * 0.08), size * 0.14, p);
  c.drawPath(
    Path()
      ..moveTo(o.dx - size * 0.1, o.dy)
      ..quadraticBezierTo(
        o.dx - size * 0.35,
        o.dy - wing,
        o.dx - size * 0.05,
        o.dy - wing * 1.1,
      )
      ..quadraticBezierTo(
        o.dx + size * 0.1,
        o.dy - wing * 0.5,
        o.dx + size * 0.15,
        o.dy,
      )
      ..close(),
    p,
  );
  c.drawPath(
    Path()
      ..moveTo(o.dx - size * 0.42, o.dy)
      ..lineTo(o.dx - size * 0.7, o.dy - size * 0.12)
      ..lineTo(o.dx - size * 0.66, o.dy + size * 0.1)
      ..close(),
    p,
  );
}

// ── Black Friday ────────────────────────────────────────────────────────────

void _paintBlackFriday(Canvas c, Size s, double t) {
  final h = s.height;
  final w = s.width;
  const gold = Color(0xFFFFC928);

  // Diagonal light streaks.
  for (var i = 0; i < 5; i++) {
    final x = w * (0.4 + i * 0.14) + (t * w * 0.2) % (w * 0.14);
    c.drawLine(
      Offset(x, h),
      Offset(x + h * 0.6, 0),
      Paint()
        ..color = gold.withValues(alpha: 0.06)
        ..strokeWidth = h * 0.08,
    );
  }

  // Shopping bags.
  _bag(
    c,
    Rect.fromLTWH(w * 0.58, h * 0.52, h * 0.26, h * 0.34),
    const Color(0xFFE53935),
  );
  _bag(
    c,
    Rect.fromLTWH(w * 0.58 + h * 0.18, h * 0.44, h * 0.3, h * 0.42),
    gold,
  );

  // Swinging price tag with a big %.
  final swing = 0.12 * math.sin(_tau * t * 2);
  final pin = Offset(w * 0.84, h * 0.1);
  c.drawLine(
    pin,
    pin + Offset(0, h * 0.12),
    Paint()
      ..color = Colors.white70
      ..strokeWidth = 1.2,
  );
  c.save();
  c.translate(pin.dx, pin.dy + h * 0.12);
  c.rotate(swing);
  final tw = h * 0.36;
  final th = h * 0.5;
  final tag = Path()
    ..moveTo(0, 0)
    ..lineTo(tw / 2, th * 0.22)
    ..lineTo(tw / 2, th)
    ..lineTo(-tw / 2, th)
    ..lineTo(-tw / 2, th * 0.22)
    ..close();
  c.drawPath(tag, Paint()..color = gold);
  c.drawCircle(
    Offset(0, th * 0.16),
    h * 0.022,
    Paint()..color = const Color(0xFF111111),
  );
  final tp = TextPainter(
    text: TextSpan(
      text: '%',
      style: TextStyle(
        fontSize: th * 0.48,
        fontWeight: FontWeight.w900,
        color: const Color(0xFF111111),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(c, Offset(-tp.width / 2, th * 0.6 - tp.height / 2));
  c.restore();

  // Sparkles.
  final rnd = math.Random(11);
  for (var i = 0; i < 12; i++) {
    final o = Offset(
      w * (0.45 + rnd.nextDouble() * 0.55),
      h * rnd.nextDouble(),
    );
    final a = 0.5 + 0.5 * math.sin(_tau * (t * 3 + rnd.nextDouble()));
    _sparkle(c, o, 2 + 4 * a, gold.withValues(alpha: 0.3 + 0.7 * a));
  }
}

void _bag(Canvas c, Rect r, Color color) {
  c.drawArc(
    Rect.fromCenter(
      center: Offset(r.center.dx, r.top),
      width: r.width * 0.5,
      height: r.height * 0.4,
    ),
    math.pi,
    math.pi,
    false,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r.width * 0.06
      ..color = color,
  );
  c.drawRRect(
    RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.06)),
    Paint()..color = color,
  );
  c.drawRect(
    Rect.fromLTWH(r.left, r.top, r.width, r.height * 0.12),
    Paint()..color = Colors.black.withValues(alpha: 0.15),
  );
}

// ── Any other occasion ──────────────────────────────────────────────────────

void _paintGeneric(Canvas c, Size s, double t) {
  final h = s.height;
  final w = s.width;
  // Confetti.
  final rnd = math.Random(5);
  const colors = [
    Color(0xFFFFC928),
    Color(0xFFFF7043),
    Color(0xFF80DEEA),
    Colors.white,
  ];
  for (var i = 0; i < 40; i++) {
    final x0 = w * (0.35 + rnd.nextDouble() * 0.65);
    final y0 = rnd.nextDouble() * h;
    final y = (y0 + t * h * 1.5) % (h + 10) - 5;
    c.save();
    c.translate(x0 + 5 * math.sin(_tau * (t * 2 + i * 0.2)), y);
    c.rotate(_tau * (t * 2 + rnd.nextDouble()));
    c.drawRect(
      const Rect.fromLTWH(-3, -1.5, 6, 3),
      Paint()..color = colors[i % colors.length],
    );
    c.restore();
  }
  final bob = 4 * math.sin(_tau * t * 2);
  _glow(c, Offset(w * 0.8, h * 0.55), h * 0.5, const Color(0xFFFFE082), 0.35);
  _gift(
    c,
    Rect.fromCenter(
      center: Offset(w * 0.8, h * 0.62 + bob),
      width: h * 0.42,
      height: h * 0.36,
    ),
    const Color(0xFFE53935),
    const Color(0xFFFFC928),
  );
}
