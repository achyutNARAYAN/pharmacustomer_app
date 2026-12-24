import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../constants/medicine_images.dart';
import '../theme.dart';

/// Displays a medicine image from a network URL (`https://...`) or local asset
/// path with disk/memory caching, a shimmer loading placeholder, and a clean
/// icon fallback when unavailable or on error.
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
  final bool cleanWhiteBackground;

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
    this.cleanWhiteBackground = false,
  });

  double? get _finiteWidth => (width != null && width!.isFinite) ? width : null;
  double? get _finiteHeight => (height != null && height!.isFinite) ? height : null;

  Widget _fallback() {
    final icon = Icon(
      fallbackIcon,
      size: fallbackIconSize,
      color: fallbackIconColor,
    );
    if (fallbackBackgroundColor == null) {
      return SizedBox(
        width: _finiteWidth,
        height: _finiteHeight,
        child: Center(child: icon),
      );
    }
    return Container(
      width: _finiteWidth,
      height: _finiteHeight,
      color: fallbackBackgroundColor,
      alignment: Alignment.center,
      child: icon,
    );
  }

  Widget _shimmer() {
    return Shimmer.fromColors(
      baseColor: const Color(0xFFE9EEF1),
      highlightColor: const Color(0xFFF7F9FA),
      child: Container(
        width: _finiteWidth,
        height: _finiteHeight,
        color: Colors.white,
      ),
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

    Widget wrapWhite(Widget child) {
      if (!cleanWhiteBackground) return child;
      return ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          1.10, 0, 0, 0, -12,
          0, 1.10, 0, 0, -12,
          0, 0, 1.10, 0, -12,
          0, 0, 0, 1, 0,
        ]),
        child: child,
      );
    }

    if (resolved.startsWith('assets/')) {
      return wrapWhite(
        Image.asset(
          resolved,
          width: _finiteWidth,
          height: _finiteHeight,
          fit: fit,
          errorBuilder: (_, _, _) => _fallback(),
        ),
      );
    }

    final dpr = MediaQuery.devicePixelRatioOf(context);
    final memCacheWidth = _finiteWidth != null
        ? (_finiteWidth! * dpr).round().clamp(1, 2048)
        : (MediaQuery.sizeOf(context).width * dpr).round().clamp(1, 2048);

    return wrapWhite(
      CachedNetworkImage(
        imageUrl: resolved,
        width: _finiteWidth,
        height: _finiteHeight,
        fit: fit,
        memCacheWidth: memCacheWidth,
        fadeInDuration: const Duration(milliseconds: 150),
        placeholder: (_, _) => _shimmer(),
        errorWidget: (_, _, _) => _fallback(),
      ),
    );
  }
}
