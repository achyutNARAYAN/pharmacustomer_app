import 'package:flutter/material.dart';

import '../constants/medicine_images.dart';
import '../theme.dart';

/// Displays a medicine image from a network URL (`https://...`) or local asset path,
/// falling back cleanly to a themed icon when unavailable or on error.
class MedicineImage extends StatelessWidget {
  final String? imageUrl;
  final String? medicineCode;
  final String? id;
  final String name;
  final double? width;
  final double? height;
  final BoxFit fit;
  final IconData fallbackIcon;
  final double fallbackIconSize;
  final Color fallbackIconColor;
  final Color? fallbackBackgroundColor;

  const MedicineImage({
    super.key,
    this.imageUrl,
    this.medicineCode,
    this.id,
    this.name = '',
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.fallbackIcon = Icons.medication_outlined,
    this.fallbackIconSize = 36,
    this.fallbackIconColor = AppTheme.primary,
    this.fallbackBackgroundColor,
  });

  double? get _finiteWidth => (width != null && width!.isFinite) ? width : null;
  double? get _finiteHeight => (height != null && height!.isFinite) ? height : null;

  Widget _fallback() {
    final icon = Icon(
      fallbackIcon,
      size: fallbackIconSize,
      color: fallbackIconColor,
    );
    if (fallbackBackgroundColor == null) return icon;
    return Container(
      width: _finiteWidth,
      height: _finiteHeight,
      color: fallbackBackgroundColor,
      alignment: Alignment.center,
      child: icon,
    );
  }

  @override
  Widget build(BuildContext context) {
    final resolved = MedicineImages.resolve(
      backendUrl: imageUrl,
      medicineCode: medicineCode,
      id: id,
      name: name,
    );

    if (resolved == null || resolved.isEmpty) {
      return _fallback();
    }

    if (resolved.startsWith('assets/')) {
      return Image.asset(
        resolved,
        width: _finiteWidth,
        height: _finiteHeight,
        fit: fit,
        errorBuilder: (_, _, _) => _fallback(),
      );
    }

    return Image.network(
      resolved,
      width: _finiteWidth,
      height: _finiteHeight,
      fit: fit,
      errorBuilder: (_, _, _) => _fallback(),
    );
  }
}
