import 'package:flutter/material.dart';

import '../constants/app_assets.dart';

/// Bundled 3D doctor mascot with lightweight vector fallback.
class DoctorMascot extends StatelessWidget {
  const DoctorMascot({super.key, this.size = 96});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Friendly doctor illustration',
        image: true,
        child: ExcludeSemantics(
          child: Image.asset(
            AppAssets.doctorThumbsUp,
            width: size,
            height: size,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => _fallback(size),
          ),
        ),
      );

  static Widget _fallback(double size) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _DoctorMascotPainter()),
      );
}

class _DoctorMascotPainter extends CustomPainter {
  static const _ink = Color(0xFF164E57);
  static const _teal = Color(0xFF087F8C);
  static const _skin = Color(0xFFF2C6A5);
  static const _hair = Color(0xFF263B40);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);

    final coatPaint = Paint()..color = Colors.white;
    final outlinePaint = Paint()
      ..color = const Color(0xFFD1E5EC)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final coat = Path()
      ..moveTo(15, 100)
      ..cubicTo(17, 78, 27, 67, 42, 63)
      ..lineTo(58, 63)
      ..cubicTo(73, 67, 83, 78, 85, 100)
      ..close();
    canvas.drawPath(coat, coatPaint);
    canvas.drawPath(coat, outlinePaint);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(42, 53, 58, 70),
        const Radius.circular(6),
      ),
      Paint()..color = _skin,
    );
    canvas.drawOval(
      const Rect.fromLTRB(27, 14, 73, 65),
      Paint()..color = _skin,
    );

    final hair = Path()
      ..moveTo(27, 39)
      ..cubicTo(23, 21, 34, 8, 50, 9)
      ..cubicTo(67, 8, 78, 21, 73, 40)
      ..lineTo(68, 31)
      ..cubicTo(58, 34, 46, 30, 38, 26)
      ..cubicTo(36, 33, 32, 38, 27, 39)
      ..close();
    canvas.drawPath(hair, Paint()..color = _hair);

    final eyePaint = Paint()..color = _ink;
    canvas.drawCircle(const Offset(42, 43), 2, eyePaint);
    canvas.drawCircle(const Offset(58, 43), 2, eyePaint);
    final smile = Path()
      ..moveTo(43, 52)
      ..quadraticBezierTo(50, 59, 57, 52);
    canvas.drawPath(
      smile,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );

    final shirt = Path()
      ..moveTo(42, 64)
      ..lineTo(50, 73)
      ..lineTo(58, 64)
      ..lineTo(63, 100)
      ..lineTo(37, 100)
      ..close();
    canvas.drawPath(shirt, Paint()..color = _teal);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DoctorMascotPainter oldDelegate) => false;
}
