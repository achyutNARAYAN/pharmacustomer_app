import 'package:flutter/material.dart';

import '../theme.dart';

/// Atmospheric mint-teal curved backdrop painted behind screen headers.
class AtmosphericHeaderBackdrop extends StatelessWidget {
  final double height;
  final bool showWaves;

  const AtmosphericHeaderBackdrop({
    super.key,
    this.height = 240,
    this.showWaves = true,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _AtmosphericHeaderPainter(showWaves: showWaves),
        ),
      ),
    );
  }
}

class _AtmosphericHeaderPainter extends CustomPainter {
  final bool showWaves;

  const _AtmosphericHeaderPainter({required this.showWaves});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Top soft aqua-to-canvas gradient
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppTheme.headerWash,
            AppTheme.headerWash.withValues(alpha: 0.45),
            AppTheme.background.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(rect),
    );

    if (!showWaves) return;

    // Soft top-right radial ambient pool
    canvas.drawCircle(
      Offset(size.width * 0.88, size.height * 0.18),
      size.width * 0.42,
      Paint()
        ..shader = RadialGradient(
          colors: [
            const Color(0xFF9DE2EA).withValues(alpha: 0.34),
            const Color(0xFF9DE2EA).withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCircle(
            center: Offset(size.width * 0.88, size.height * 0.18),
            radius: size.width * 0.42,
          ),
        ),
    );

    // Subtle organic wave silhouette along top right
    final wavePath = Path()
      ..moveTo(size.width * 0.35, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.72)
      ..cubicTo(
        size.width * 0.82,
        size.height * 0.88,
        size.width * 0.62,
        size.height * 0.52,
        size.width * 0.35,
        0,
      )
      ..close();
    canvas.drawPath(
      wavePath,
      Paint()..color = const Color(0xFFBCEAF0).withValues(alpha: 0.28),
    );
  }

  @override
  bool shouldRepaint(covariant _AtmosphericHeaderPainter oldDelegate) =>
      oldDelegate.showWaves != showWaves;
}

/// Subtle ambient waves & medical micro-accents for the Splash screen.
class SplashWaveBackdrop extends StatelessWidget {
  const SplashWaveBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox.expand(
        child: CustomPaint(painter: _SplashWavePainter()),
      ),
    );
  }
}

class _SplashWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Top-right soft wave
    final topWave = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.14)
      ..cubicTo(
        size.width * 0.72,
        size.height * 0.05,
        size.width * 0.32,
        size.height * 0.18,
        0,
        size.height * 0.09,
      )
      ..close();
    canvas.drawPath(
      topWave,
      Paint()..color = const Color(0xFFDFF4F7).withValues(alpha: 0.65),
    );

    // Bottom layered waves
    final bottomBack = Path()
      ..moveTo(0, size.height * 0.88)
      ..cubicTo(
        size.width * 0.28,
        size.height * 0.82,
        size.width * 0.68,
        size.height * 0.94,
        size.width,
        size.height * 0.86,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      bottomBack,
      Paint()..color = const Color(0xFFE5F6F9).withValues(alpha: 0.85),
    );

    final bottomFront = Path()
      ..moveTo(0, size.height * 0.92)
      ..cubicTo(
        size.width * 0.34,
        size.height * 0.97,
        size.width * 0.72,
        size.height * 0.88,
        size.width,
        size.height * 0.93,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      bottomFront,
      Paint()..color = const Color(0xFFD6F0F5).withValues(alpha: 0.75),
    );

    // Ambient crosses & dots
    final accentPaint = Paint()..color = AppTheme.primary.withValues(alpha: 0.09);
    _drawCross(canvas, Offset(size.width * 0.84, size.height * 0.11), 10, accentPaint);
    _drawCross(canvas, Offset(size.width * 0.18, size.height * 0.23), 8, accentPaint);
    _drawCross(canvas, Offset(size.width * 0.14, size.height * 0.79), 9, accentPaint);
    canvas.drawCircle(Offset(size.width * 0.74, size.height * 0.24), 4, accentPaint);
    canvas.drawCircle(Offset(size.width * 0.89, size.height * 0.41), 4.5, accentPaint);
    canvas.drawCircle(Offset(size.width * 0.81, size.height * 0.84), 5, accentPaint);
  }

  void _drawCross(Canvas canvas, Offset center, double arm, Paint paint) {
    final w = arm * 0.36;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: arm * 2, height: w),
        Radius.circular(w / 2),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: w, height: arm * 2),
        Radius.circular(w / 2),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Consistent floating bottom CTA dock with SafeArea and max width constraint.
class PharmaFloatingBottomBar extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const PharmaFloatingBottomBar({
    super.key,
    required this.child,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final hPad = AppTheme.horizontalPadding(context);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: AppTheme.outlineBorder.withValues(alpha: 0.7)),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0A2E36).withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: AppTheme.constrainWidth(
          Padding(
            padding: padding ?? EdgeInsets.fromLTRB(hPad, 12, hPad, 14),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Shared modern rounded input decoration for forms across Auth, Profile & Sheets.
InputDecoration pharmaInputDecoration({
  required String label,
  String? hint,
  Widget? prefixIcon,
  Widget? suffixIcon,
  Color fillColor = Colors.white,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: fillColor,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppTheme.outlineBorder),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppTheme.outlineBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppTheme.primary, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppTheme.error),
    ),
  );
}
