import 'package:flutter/material.dart';
import '../../../core/models/medicine_model.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/medicine_image.dart';

/// Hero card shown on MedicineDetail (prescription-upload variant).
/// Displays image placeholder, pack tag, name, composition, and price.
class MedicineHeroCard extends StatelessWidget {
  final Medicine medicine;
  const MedicineHeroCard({super.key, required this.medicine});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outlineBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _imagePlaceholder(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((medicine.tag ?? '').trim().isNotEmpty) _packTag(),
                const SizedBox(height: 10),
                Text(
                  medicine.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 22,
                    color: AppTheme.text,
                  ),
                ),
                const SizedBox(height: 12),
                if ((medicine.composition ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _compositionBox(),
                ],
                const SizedBox(height: 14),
                _priceRow(),
                const SizedBox(height: 4),
                const Text(
                  'Inclusive of all applicable taxes',
                  style: TextStyle(fontSize: 11, color: AppTheme.mutedText),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _imagePlaceholder() => Container(
    height: 200,
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      border: Border(
        bottom: BorderSide(color: AppTheme.outlineBorder.withValues(alpha: 0.6)),
      ),
    ),
    child: SizedBox.expand(
      child: MedicineImage(
        imageUrl: medicine.imageUrl,
        medicineCode: medicine.medicineCode,
        id: medicine.id,
        name: medicine.name,
        fit: BoxFit.contain,
        fallbackIcon: Icons.medication,
        fallbackIconSize: 54,
        fallbackBackgroundColor: AppTheme.primaryContainer,
      ),
    ),
  );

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
          color: AppTheme.primary,
        ),
        const SizedBox(width: 4),
        Text(
          medicine.tag!,
          style: TextStyle(
            fontSize: 11,
            color: AppTheme.primary,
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
                style: TextStyle(fontSize: 11, color: AppTheme.mutedText),
              ),
              const SizedBox(height: 2),
              Text(
                medicine.composition!,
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

  Widget _priceRow() => Row(
    children: [
      Text(
        '₹${medicine.price}',
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 24,
          color: AppTheme.text,
        ),
      ),
      if (medicine.mrp != medicine.price) ...[
        const SizedBox(width: 8),
        Text(
          'MRP ₹${medicine.mrp}',
          style: const TextStyle(
            decoration: TextDecoration.lineThrough,
            color: AppTheme.mutedText,
            fontSize: 13,
          ),
        ),
      ],
      if (medicine.discount.trim().isNotEmpty &&
          medicine.discount != 'Best Price') ...[
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: AppTheme.primaryContainer,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            medicine.discount,
            style: const TextStyle(
              color: AppTheme.primary,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ),
      ],
    ],
  );
}
