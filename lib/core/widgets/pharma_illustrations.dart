import 'package:flutter/material.dart';

import '../constants/app_assets.dart';
import '../theme.dart';

/// Studio-shaded 3D-style teal pharmacy bag illustration used on Splash,
/// Orders header, and active pharmacy order cards.
class MedicalBagIllustration extends StatelessWidget {
  final double size;
  final bool compact;

  const MedicalBagIllustration({
    super.key,
    this.size = 160,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _MedicalBagPainter(compact: compact),
      ),
    );
  }
}

class _MedicalBagPainter extends CustomPainter {
  final bool compact;

  const _MedicalBagPainter({required this.compact});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100.0;
    canvas.save();
    canvas.scale(s, s);

    if (!compact) {
      // Soft ambient mint halo behind bag
      canvas.drawCircle(
        const Offset(50, 50),
        38,
        Paint()..color = const Color(0xFFD7F2F5).withValues(alpha: 0.65),
      );

      // Decorative teal botanical leaves behind bag
      _drawLeaf(canvas, const Offset(22, 74), -0.55, 1.0);
      _drawLeaf(canvas, const Offset(18, 63), -0.95, 0.78);
      _drawLeaf(canvas, const Offset(76, 75), 0.6, 0.9);
      _drawLeaf(canvas, const Offset(80, 65), 1.05, 0.68);
    }

    // Soft ground shadow
    canvas.drawOval(
      const Rect.fromLTRB(22, 83, 79, 91),
      Paint()
        ..color = const Color(0xFF055A63).withValues(alpha: 0.14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // Contents peeking out from top of bag:
    // 1) Pill bottle (left)
    final bottleBody = RRect.fromRectAndRadius(
      const Rect.fromLTRB(29, 20, 48, 48),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      bottleBody,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFFD7EDF1)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ).createShader(bottleBody.outerRect),
    );
    // Bottle cap
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(30.5, 14, 46.5, 21),
        const Radius.circular(3),
      ),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF28B5C4), Color(0xFF087F8C)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(const Rect.fromLTRB(30.5, 14, 46.5, 21)),
    );
    // Cross on bottle
    _drawCross(canvas, const Offset(38.5, 33), 6.5, 2.3, AppTheme.primary);

    // 2) Silver blister pack (right, slightly tilted)
    canvas.save();
    canvas.translate(60, 32);
    canvas.rotate(0.24);
    final blisterRect = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-11, -17, 11, 17),
      const Radius.circular(4),
    );
    canvas.drawRRect(
      blisterRect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFF1F8FA), Color(0xFFCDE3EA)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(blisterRect.outerRect),
    );
    canvas.drawRRect(
      blisterRect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
    for (final rowY in [-9.0, 0.0, 9.0]) {
      for (final colX in [-4.5, 4.5]) {
        canvas.drawCircle(
          Offset(colX, rowY),
          2.6,
          Paint()
            ..shader = const RadialGradient(
              colors: [Color(0xFF7BE0EC), Color(0xFF087F8C)],
              center: Alignment(-0.3, -0.3),
            ).createShader(Rect.fromCircle(center: Offset(colX, rowY), radius: 2.6)),
        );
      }
    }
    canvas.restore();

    // 3) Capsules peeking out
    _drawCapsule(canvas, const Offset(27, 41), -0.45);
    if (!compact) {
      _drawCapsule(canvas, const Offset(73, 41), 0.72);
    }

    // Main 3D shopping bag front body
    final bagFront = Path()
      ..moveTo(23, 41)
      ..lineTo(66, 41)
      ..lineTo(69, 83)
      ..quadraticBezierTo(69, 86, 65, 86)
      ..lineTo(24, 86)
      ..quadraticBezierTo(20, 86, 20, 83)
      ..close();
    canvas.drawPath(
      bagFront,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF1BB3C2), Color(0xFF087F8C), Color(0xFF05616B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(const Rect.fromLTRB(20, 41, 69, 86)),
    );

    // Top-left rim highlight
    canvas.drawLine(
      const Offset(23.5, 42),
      const Offset(65.5, 42),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.4)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );

    // 3D side gusset fold (darker teal right side)
    final bagSide = Path()
      ..moveTo(66, 41)
      ..lineTo(76, 43)
      ..lineTo(79, 81)
      ..lineTo(69, 85)
      ..close();
    canvas.drawPath(
      bagSide,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF066A75), Color(0xFF044A52)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(const Rect.fromLTRB(66, 41, 79, 85)),
    );

    // White cord handle loop
    final handle = Path()
      ..moveTo(35, 48)
      ..cubicTo(35, 61, 53, 61, 53, 48);
    canvas.drawPath(
      handle,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      handle,
      Paint()
        ..color = const Color(0xFFF6FCFD)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );

    // White handle eyelets
    canvas.drawCircle(const Offset(35, 48), 1.7, Paint()..color = const Color(0xFF054E57));
    canvas.drawCircle(const Offset(53, 48), 1.7, Paint()..color = const Color(0xFF054E57));

    // Embossed white medical cross on bag front
    _drawCross(
      canvas,
      const Offset(44.5, 67),
      13.5,
      4.5,
      Colors.black.withValues(alpha: 0.12),
      offset: const Offset(0, 1.2),
    );
    _drawCross(canvas, const Offset(44.5, 67), 13.5, 4.5, Colors.white);

    canvas.restore();
  }

  void _drawCross(
    Canvas canvas,
    Offset center,
    double size,
    double thick,
    Color color, {
    Offset offset = Offset.zero,
  }) {
    final c = center + offset;
    final p = Paint()..color = color;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: size, height: thick),
        Radius.circular(thick / 2),
      ),
      p,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: thick, height: size),
        Radius.circular(thick / 2),
      ),
      p,
    );
  }

  void _drawCapsule(Canvas canvas, Offset center, double angle) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final fullRect = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-3.5, -7.5, 3.5, 7.5),
      const Radius.circular(3.5),
    );
    canvas.clipRRect(fullRect);
    canvas.drawRect(
      const Rect.fromLTRB(-4, -8, 4, 0),
      Paint()..color = const Color(0xFF0E9AA8),
    );
    canvas.drawRect(
      const Rect.fromLTRB(-4, 0, 4, 8),
      Paint()..color = const Color(0xFFF4FBFC),
    );
    canvas.drawLine(
      const Offset(-1.5, -5.5),
      const Offset(-1.5, 4.5),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.45)
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  void _drawLeaf(Canvas canvas, Offset base, double angle, double scale) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.rotate(angle);
    canvas.scale(scale);
    final path = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(-6, -9, 0, -18)
      ..quadraticBezierTo(6, -9, 0, 0);
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF5EEAD4), Color(0xFF0D9488)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(const Rect.fromLTRB(-6, -18, 6, 0)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MedicalBagPainter oldDelegate) =>
      oldDelegate.compact != compact;
}

/// Tactile 3D-shaded category icon tailored to each medical category bucket.
class Category3DIcon extends StatelessWidget {
  final CategoryVisualKind kind;
  final double size;

  const Category3DIcon({
    super.key,
    required this.kind,
    this.size = 30,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _Category3DIconPainter(kind: kind),
      ),
    );
  }
}

class _Category3DIconPainter extends CustomPainter {
  final CategoryVisualKind kind;
  const _Category3DIconPainter({required this.kind});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 48.0;
    canvas.save();
    canvas.scale(s, s);

    switch (kind) {
      case CategoryVisualKind.antibiotics:
        _paintCapsule(canvas);
      case CategoryVisualKind.painFever:
        _paintThermometer(canvas);
      case CategoryVisualKind.vitamins:
        _paintVitamins(canvas);
      case CategoryVisualKind.allergyRespiratory:
        _paintRespiratory(canvas);
      case CategoryVisualKind.gastro:
        _paintStomach(canvas);
      case CategoryVisualKind.cardiac:
        _paintHeart(canvas);
      case CategoryVisualKind.diabetes:
        _paintDiabetes(canvas);
      case CategoryVisualKind.derma:
        _paintDerma(canvas);
      case CategoryVisualKind.allMedicines:
        _paintSyringe(canvas);
      case CategoryVisualKind.mentalNeuro:
      case CategoryVisualKind.general:
        _paintBlister(canvas);
    }

    canvas.restore();
  }

  void _paintCapsule(Canvas canvas) {
    canvas.save();
    canvas.translate(24, 24);
    canvas.rotate(0.72);
    // Soft shadow
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-8, -16, 8, 18),
        const Radius.circular(8),
      ),
      Paint()
        ..color = const Color(0xFF087F8C).withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );
    final rect = RRect.fromRectAndRadius(
      const Rect.fromLTRB(-7.5, -16, 7.5, 16),
      const Radius.circular(7.5),
    );
    canvas.clipRRect(rect);
    canvas.drawRect(
      const Rect.fromLTRB(-9, -18, 9, 0),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF22D3EE), Color(0xFF087F8C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(const Rect.fromLTRB(-8, -16, 8, 0)),
    );
    canvas.drawRect(
      const Rect.fromLTRB(-9, 0, 9, 18),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFFD0ECF0)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ).createShader(const Rect.fromLTRB(-8, 0, 8, 16)),
    );
    // Specular highlight
    canvas.drawLine(
      const Offset(-3.5, -11),
      const Offset(-3.5, 10),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  void _paintThermometer(Canvas canvas) {
    canvas.save();
    canvas.translate(24, 24);
    canvas.rotate(0.75);
    // Tube outer
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-4.5, -17, 4.5, 12),
        const Radius.circular(4.5),
      ),
      Paint()..color = const Color(0xFFFCA5A5).withValues(alpha: 0.45),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-4.5, -17, 4.5, 12),
        const Radius.circular(4.5),
      ),
      Paint()
        ..color = const Color(0xFFEF4444)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    // Mercury stem & bulb
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-2.2, -9, 2.2, 12),
        const Radius.circular(2.2),
      ),
      Paint()..color = const Color(0xFFEF4444),
    );
    canvas.drawCircle(
      const Offset(0, 12),
      7.2,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFFCA5A5), Color(0xFFDC2626)],
          center: Alignment(-0.35, -0.35),
        ).createShader(Rect.fromCircle(center: const Offset(0, 12), radius: 7.2)),
    );
    // Ticks
    for (final ty in [-11.0, -7.0, -3.0, 1.0]) {
      canvas.drawLine(
        Offset(1.8, ty),
        Offset(4.2, ty),
        Paint()
          ..color = const Color(0xFFDC2626)
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
  }

  void _paintVitamins(Canvas canvas) {
    // 3D Amber supplement bottle with bright purple/indigo cap
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTRB(12, 15, 36, 42),
      const Radius.circular(7),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFBBF24), Color(0xFFD97706)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(body.outerRect),
    );
    // White label band
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(13, 23, 35, 36),
        const Radius.circular(2),
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.92),
    );
    // Plus badge on label
    canvas.drawCircle(const Offset(24, 29.5), 4.2, Paint()..color = const Color(0xFFF59E0B));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(15, 8, 33, 15.5),
        const Radius.circular(3.5),
      ),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF818CF8), Color(0xFF4F46E5)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(const Rect.fromLTRB(15, 8, 33, 15.5)),
    );
    // Gloss highlight
    canvas.drawLine(
      const Offset(16, 17),
      const Offset(16, 39),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.45)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintRespiratory(Canvas canvas) {
    // Stylized rounded 3D nose + clean aqua air waves
    final nose = Path()
      ..moveTo(22, 10)
      ..cubicTo(20, 20, 14, 25, 16, 31)
      ..cubicTo(17, 35, 22, 35, 25, 34)
      ..cubicTo(29, 35, 33, 33, 32, 28)
      ..cubicTo(30, 22, 27, 16, 26, 10)
      ..close();
    canvas.drawPath(
      nose,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFED7AA), Color(0xFFFB923C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(const Rect.fromLTRB(14, 10, 33, 35)),
    );
    // Air breeze swirls
    final wavePaint = Paint()
      ..color = const Color(0xFF0EA5E9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
      Path()
        ..moveTo(15, 38)
        ..quadraticBezierTo(10, 40, 13, 43),
      wavePaint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(29, 37)
        ..quadraticBezierTo(36, 38, 34, 42),
      wavePaint,
    );
  }

  void _paintStomach(Canvas canvas) {
    final stomach = Path()
      ..moveTo(21, 9)
      ..lineTo(25, 9)
      ..cubicTo(26, 15, 36, 16, 36, 26)
      ..cubicTo(36, 36, 23, 39, 17, 34)
      ..cubicTo(13, 31, 13, 25, 18, 24)
      ..cubicTo(21, 23, 21, 16, 21, 9)
      ..close();
    canvas.drawPath(
      stomach,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFCA5A5), Color(0xFFEF4444)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(const Rect.fromLTRB(13, 9, 36, 38)),
    );
    canvas.drawArc(
      const Rect.fromLTRB(23, 18, 32, 31),
      -0.4,
      1.6,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintHeart(Canvas canvas) {
    final heart = Path()
      ..moveTo(24, 39)
      ..cubicTo(11, 30, 8, 19, 14, 13)
      ..cubicTo(18, 9, 23, 12, 24, 15)
      ..cubicTo(25, 12, 30, 9, 34, 13)
      ..cubicTo(40, 19, 37, 30, 24, 39)
      ..close();
    canvas.drawPath(
      heart,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFF87171), Color(0xFFDC2626)],
          center: Alignment(-0.3, -0.35),
          radius: 0.85,
        ).createShader(const Rect.fromLTRB(8, 10, 40, 39)),
    );
    canvas.drawCircle(
      const Offset(17, 17),
      2.5,
      Paint()..color = Colors.white.withValues(alpha: 0.45),
    );
  }

  void _paintDiabetes(Canvas canvas) {
    // 3D teardrop blood drop + mini glucometer dot
    final drop = Path()
      ..moveTo(24, 8)
      ..cubicTo(34, 21, 37, 29, 33, 35)
      ..cubicTo(29, 41, 19, 41, 15, 35)
      ..cubicTo(11, 29, 14, 21, 24, 8)
      ..close();
    canvas.drawPath(
      drop,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFFB7185), Color(0xFFE11D48)],
          center: Alignment(-0.3, -0.2),
        ).createShader(const Rect.fromLTRB(12, 8, 36, 40)),
    );
    canvas.drawCircle(
      const Offset(20, 25),
      2.2,
      Paint()..color = Colors.white.withValues(alpha: 0.5),
    );
  }

  void _paintDerma(Canvas canvas) {
    final tube = RRect.fromRectAndRadius(
      const Rect.fromLTRB(16, 10, 32, 33),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      tube,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFF9A8D4), Color(0xFFEC4899)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(tube.outerRect),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(19, 33, 29, 39),
        const Radius.circular(2.5),
      ),
      Paint()..color = Colors.white,
    );
  }

  void _paintSyringe(Canvas canvas) {
    canvas.save();
    canvas.translate(24, 24);
    canvas.rotate(0.75);
    // Needle
    canvas.drawLine(
      const Offset(0, -19),
      const Offset(0, -11),
      Paint()
        ..color = const Color(0xFF64748B)
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );
    // Barrel
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-5, -11, 5, 10),
        const Radius.circular(3),
      ),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF38BDF8), Color(0xFF087F8C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(const Rect.fromLTRB(-5, -11, 5, 10)),
    );
    // Plunger
    canvas.drawLine(
      const Offset(0, 10),
      const Offset(0, 16),
      Paint()
        ..color = const Color(0xFF055A63)
        ..strokeWidth = 2.4,
    );
    canvas.drawLine(
      const Offset(-5, 16),
      const Offset(5, 16),
      Paint()
        ..color = const Color(0xFF055A63)
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  void _paintBlister(Canvas canvas) {
    final pack = RRect.fromRectAndRadius(
      const Rect.fromLTRB(12, 9, 36, 39),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      pack,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFE0F7FA), Color(0xFFB2EBF2)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(pack.outerRect),
    );
    for (final y in [16.0, 24.0, 32.0]) {
      for (final x in [19.0, 29.0]) {
        canvas.drawCircle(
          Offset(x, y),
          3.2,
          Paint()
            ..shader = const RadialGradient(
              colors: [Color(0xFF22D3EE), Color(0xFF087F8C)],
              center: Alignment(-0.3, -0.3),
            ).createShader(Rect.fromCircle(center: Offset(x, y), radius: 3.2)),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _Category3DIconPainter oldDelegate) =>
      oldDelegate.kind != kind;
}

/// Compact 3D-shaded delivery scooter icon for Profile "My Orders" summary card.
class MiniScooterIllustration extends StatelessWidget {
  final double size;
  const MiniScooterIllustration({super.key, this.size = 42});

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _MiniScooterPainter()),
    );
  }
}

class _MiniScooterPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 48.0;
    canvas.save();
    canvas.scale(s, s);

    // Wheels
    canvas.drawCircle(const Offset(13, 35), 5.5, Paint()..color = const Color(0xFF1E293B));
    canvas.drawCircle(const Offset(13, 35), 2.5, Paint()..color = const Color(0xFFCBD5E1));
    canvas.drawCircle(const Offset(36, 35), 5.5, Paint()..color = const Color(0xFF1E293B));
    canvas.drawCircle(const Offset(36, 35), 2.5, Paint()..color = const Color(0xFFCBD5E1));

    // Delivery box on back
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTRB(7, 13, 20, 24), const Radius.circular(3)),
      Paint()..color = AppTheme.primary,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTRB(12, 16, 15, 21), const Radius.circular(0.8)),
      Paint()..color = Colors.white,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTRB(11, 17.5, 16, 19.5), const Radius.circular(0.8)),
      Paint()..color = Colors.white,
    );

    // Scooter body
    final body = Path()
      ..moveTo(10, 26)
      ..lineTo(25, 26)
      ..lineTo(28, 16)
      ..lineTo(35, 16)
      ..lineTo(38, 32)
      ..lineTo(10, 32)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF22B8CF), Color(0xFF087F8C)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(const Rect.fromLTRB(10, 16, 38, 32)),
    );

    // Seat + Handlebar
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTRB(17, 23, 26, 26.5), const Radius.circular(2)),
      Paint()..color = const Color(0xFF0F172A),
    );
    canvas.drawLine(
      const Offset(29, 13),
      const Offset(35, 13),
      Paint()
        ..color = const Color(0xFF055A63)
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
