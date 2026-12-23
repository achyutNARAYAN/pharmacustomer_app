import 'package:flutter/material.dart';

import '../../../core/models/medicine_model.dart';
import '../../../core/theme.dart';
import 'product_image_carousel.dart';

/// Hero card shown on MedicineDetail.
/// Displays the swipeable [ProductImageCarousel], Rx/OTC badge, pack size,
/// product name, manufacturer, composition, and price block.
class MedicineHeroCard extends StatelessWidget {
  final Medicine medicine;
  const MedicineHeroCard({super.key, required this.medicine});

  @override
  Widget build(BuildContext context) {
    final productId = (medicine.id?.trim().isNotEmpty ?? false)
        ? medicine.id!.trim()
        : medicine.name.toLowerCase().replaceAll(' ', '_');
    final slides = imagesFromApi(medicine.resolvedImages, medicine.imageAlts);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProductImageCarousel(
            productId: productId,
            productName: medicine.name,
            images: slides,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          ),
          const Divider(height: 1, color: AppTheme.outlineBorder),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _statusBadge(),
                    if ((medicine.tag ?? '').trim().isNotEmpty) _packTag(),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  medicine.name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 22,
                    color: AppTheme.text,
                    height: 1.2,
                  ),
                ),
                if ((medicine.manufacturer ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    medicine.manufacturer!.trim(),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.mutedText,
                    ),
                  ),
                ],
                if ((medicine.composition ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _compositionBox(),
                ],
                const SizedBox(height: 14),
                _priceRow(),
                const SizedBox(height: 4),
                const Text(
                  'Inclusive of all applicable taxes',
                  style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBadge() {
    final isRx = medicine.requiresPrescription;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: isRx ? AppTheme.errorBg : AppTheme.successBg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        medicine.badge,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: isRx ? AppTheme.error : AppTheme.successText,
        ),
      ),
    );
  }

  Widget _packTag() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.primaryContainer,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.medication_outlined,
              size: 14,
              color: AppTheme.primaryDark,
            ),
            const SizedBox(width: 4),
            Text(
              medicine.tag!.trim(),
              style: const TextStyle(
                fontSize: 12,
                color: AppTheme.primaryDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );

  Widget _compositionBox() => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.background,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.science_outlined, size: 16, color: AppTheme.mutedText),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Composition',
                    style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    medicine.composition!.trim(),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: AppTheme.text,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _priceRow() => Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '₹${medicine.price}',
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 24,
              color: AppTheme.text,
            ),
          ),
          if (medicine.hasDiscount) ...[
            Text(
              'MRP ₹${medicine.mrp}',
              style: const TextStyle(
                decoration: TextDecoration.lineThrough,
                color: AppTheme.mutedText,
                fontSize: 13,
              ),
            ),
            if (medicine.discount.trim().isNotEmpty &&
                medicine.discount != 'Best Price')
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.primaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  medicine.discount,
                  style: const TextStyle(
                    color: AppTheme.primaryDark,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
          ],
        ],
      );
}
