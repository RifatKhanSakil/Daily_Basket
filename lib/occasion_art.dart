// lib/occasion_art.dart
//
// Festive artwork for occasional discounts. The occasion is read from the
// promotion's title ("Eid Special", "Ramadan Offer", "Pohela Baishakh",
// "Christmas Sale", "Black Friday"…), so no extra setting is needed.
//
// Every scene is drawn in code (CustomPainter) and gently animated:
//  - Eid:             crescent moon and star, lanterns, mosque skyline
//  - Ramadan:         crescent moon, lanterns, a man praying with raised hands
//  - Pohela Baishakh: rising sun, alpona, bunting, a kite
//  - Christmas:       decorated tree with a shining star, gifts, falling snow
//  - Black Friday:    gold price tag, shopping bags, sparkles
//  - anything else:   gift box and confetti

import 'dart:math' as math;

import 'package:flutter/material.dart';

enum Occasion { eid, ramadan, pohelaBaishakh, christmas, blackFriday, other }

/// Which artwork fits a promotion title.
Occasion occasionFor(String? title) {
  final t = (title ?? '').toLowerCase();
  bool has(List<String> words) => words.any(t.contains);
  if (has(['ramadan', 'ramzan', 'ramadhan', 'ramjan', 'iftar', 'রমজান'])) {
    return Occasion.ramadan;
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

  static OccasionStyle of(Occasion o) => switch (o) {
    Occasion.eid => const OccasionStyle(
      label: 'Eid',
      greeting: 'Eid Mubarak!',
      localGreeting: 'ঈদ মোবারক',
      colors: [Color(0xFF053B33), Color(0xFF0B6B57)],
      accent: Color(0xFFFFD166),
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
      colors: [Color(0xFFB3141B), Color(0xFFE53935)],
      accent: Color(0xFFFFD54F),
      onColor: Colors.white,
    ),
    Occasion.christmas => const OccasionStyle(
      label: 'Christmas',
      greeting: 'Merry Christmas!',
      colors: [Color(0xFF0B1A3A), Color(0xFF1F3F86)],
      accent: Color(0xFFFF5A5F),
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
      case Occasion.ramadan:
        _paintRamadan(canvas, size, v);
      case Occasion.pohelaBaishakh:
        _paintBaishakh(canvas, size, v);
      case Occasion.christmas:
        _paintChristmas(canvas, size, v);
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
  final white = Colors.white;

  // Big faint alpona behind everything.
  _alpona(
    c,
    Offset(w * 0.98, h * 0.05),
    h * 0.42,
    white.withValues(alpha: 0.16),
  );

  // Rising sun with slowly turning rays.
  final sun = Offset(w * 0.8, h * 0.98);
  final r = h * 0.3;
  _glow(c, sun, r * 2.1, const Color(0xFFFFE082), 0.5);
  c.save();
  c.translate(sun.dx, sun.dy);
  c.rotate(t * _tau / 4);
  final ray = Paint()..color = const Color(0xFFFFD54F).withValues(alpha: 0.85);
  for (var i = 0; i < 16; i++) {
    c.save();
    c.rotate(i * _tau / 16);
    c.drawPath(
      Path()
        ..moveTo(-r * 0.09, -r * 1.12)
        ..lineTo(0, -r * 1.5)
        ..lineTo(r * 0.09, -r * 1.12)
        ..close(),
      ray,
    );
    c.restore();
  }
  c.restore();
  c.drawCircle(
    sun,
    r,
    Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xFFFFF59D), Color(0xFFFFA000)],
      ).createShader(Rect.fromCircle(center: sun, radius: r)),
  );
  _alpona(c, sun, r * 0.78, const Color(0xFFB3141B).withValues(alpha: 0.55));

  // Kite (ghuri) bobbing in the wind, with its string and tail.
  final kite = Offset(
    w * 0.6 + 6 * math.sin(_tau * t * 2),
    h * 0.36 + 5 * math.cos(_tau * t * 2),
  );
  final k = h * 0.11;
  c.drawLine(
    kite + Offset(0, k),
    Offset(w * 0.5, h),
    Paint()
      ..color = white.withValues(alpha: 0.6)
      ..strokeWidth = 1,
  );
  final tail = Path()..moveTo(kite.dx, kite.dy + k);
  for (var i = 1; i <= 4; i++) {
    tail.quadraticBezierTo(
      kite.dx + (i.isEven ? 8 : -8),
      kite.dy + k + i * 7 - 3.5,
      kite.dx,
      kite.dy + k + i * 7,
    );
  }
  c.drawPath(
    tail,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = const Color(0xFFFFD54F),
  );
  final kitePath = Path()
    ..moveTo(kite.dx, kite.dy - k)
    ..lineTo(kite.dx + k * 0.75, kite.dy)
    ..lineTo(kite.dx, kite.dy + k)
    ..lineTo(kite.dx - k * 0.75, kite.dy)
    ..close();
  c.drawPath(kitePath, Paint()..color = const Color(0xFFFFD54F));
  c.drawPath(
    Path()
      ..moveTo(kite.dx, kite.dy - k)
      ..lineTo(kite.dx + k * 0.75, kite.dy)
      ..lineTo(kite.dx, kite.dy + k)
      ..close(),
    Paint()..color = const Color(0xFF2E7D32),
  );
  c.drawCircle(kite, k * 0.18, Paint()..color = white);

  // Festive bunting across the top.
  final colors = [
    const Color(0xFFFFD54F),
    Colors.white,
    const Color(0xFF43A047),
    const Color(0xFFFF8F00),
  ];
  final sag = h * 0.08 + 2 * math.sin(_tau * t * 2);
  final string = Path()
    ..moveTo(w * 0.35, 0)
    ..quadraticBezierTo(w * 0.675, sag * 2, w, 0);
  c.drawPath(
    string,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = white.withValues(alpha: 0.8),
  );
  final metric = string.computeMetrics().first;
  const flags = 9;
  for (var i = 0; i < flags; i++) {
    final at = metric.getTangentForOffset(metric.length * (i + 0.5) / flags)!;
    final f = h * 0.07;
    c.drawPath(
      Path()
        ..moveTo(at.position.dx - f * 0.5, at.position.dy)
        ..lineTo(at.position.dx + f * 0.5, at.position.dy)
        ..lineTo(at.position.dx, at.position.dy + f * 1.2)
        ..close(),
      Paint()..color = colors[i % colors.length],
    );
  }

  // Saree-border scallops along the bottom.
  final scallop = Paint()..color = white.withValues(alpha: 0.9);
  final d = h * 0.06;
  for (var x = -d / 2; x < w * 0.62; x += d) {
    c.drawArc(
      Rect.fromCircle(center: Offset(x + d / 2, h), radius: d / 2),
      math.pi,
      math.pi,
      true,
      scallop,
    );
    c.drawCircle(Offset(x + d / 2, h - d * 0.9), d * 0.1, scallop);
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
