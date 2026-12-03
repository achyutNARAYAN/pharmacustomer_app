import 'package:flutter/material.dart';

/// Original, lightweight doctor illustration drawn with Flutter shapes.
class DoctorMascot extends StatelessWidget {
  const DoctorMascot({super.key, this.size = 96});

  static const imageUrl =
      'https://encrypted-tbn0.gstatic.com/images?q=tbn:ANd9GcRSAmUjyKAuOK5VEHEyuyC7RirRyIs51n7E-cVcTNrMvQ&s=10';

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Friendly doctor illustration',
        image: true,
        child: ExcludeSemantics(
          child: Image.network(
            imageUrl,
            width: size,
            height: size,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) =>
                progress == null ? child : _fallback(size),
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

    // Shoulders and coat.
    final coat = Path()
      ..moveTo(15, 100)
      ..cubicTo(17, 78, 27, 67, 42, 63)
      ..lineTo(58, 63)
      ..cubicTo(73, 67, 83, 78, 85, 100)
      ..close();
    canvas.drawPath(coat, coatPaint);
    canvas.drawPath(coat, outlinePaint);

    // Neck and face.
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

    // Hair framing the face.
    final hair = Path()
      ..moveTo(27, 39)
      ..cubicTo(23, 21, 34, 8, 50, 9)
      ..cubicTo(67, 8, 78, 21, 73, 40)
      ..lineTo(68, 31)
      ..cubicTo(58, 34, 46, 30, 38, 26)
      ..cubicTo(36, 33, 32, 38, 27, 39)
      ..close();
    canvas.drawPath(hair, Paint()..color = _hair);

    // Friendly eyes and smile.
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

    // Teal shirt and coat lapels.
    final shirt = Path()
      ..moveTo(42, 64)
      ..lineTo(50, 73)
      ..lineTo(58, 64)
      ..lineTo(63, 100)
      ..lineTo(37, 100)
      ..close();
    canvas.drawPath(shirt, Paint()..color = _teal);
    final lapels = Path()
      ..moveTo(39, 64)
      ..lineTo(49, 76)
      ..lineTo(43, 82)
      ..lineTo(31, 68)
      ..close();
    canvas.drawPath(lapels, coatPaint);
    canvas.drawPath(lapels, outlinePaint);
    final rightLapel = Path()
      ..moveTo(61, 64)
      ..lineTo(51, 76)
      ..lineTo(57, 82)
      ..lineTo(69, 68)
      ..close();
    canvas.drawPath(rightLapel, coatPaint);
    canvas.drawPath(rightLapel, outlinePaint);

    // Stethoscope and coat badge.
    final stethoscope = Path()
      ..moveTo(39, 69)
      ..lineTo(39, 80)
      ..cubicTo(39, 90, 61, 90, 61, 80)
      ..lineTo(61, 75);
    canvas.drawPath(
      stethoscope,
      Paint()
        ..color = _ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(const Offset(61, 74), 3, Paint()..color = _ink);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(67, 78, 77, 90),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFFE0F8FF),
    );
    final crossPaint = Paint()
      ..color = _teal
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(72, 81), const Offset(72, 87), crossPaint);
    canvas.drawLine(const Offset(69, 84), const Offset(75, 84), crossPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DoctorMascotPainter oldDelegate) => false;
}
