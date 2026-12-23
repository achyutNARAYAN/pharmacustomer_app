import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/cart_item.dart';
import '../../../core/widgets/medicine_image.dart';
import '../../cart/cart_add_helper.dart';
import '../../cart/providers/cart_notifier.dart';
import '../../../core/theme.dart';

class TrendingCard extends StatelessWidget {
  final String? id;
  final String title;
  final String subtitle;
  final String price;
  final String tag;
  final Color tagColor;
  final Color tagTextColor;
  final String? imageUrl;
  final bool requiresPrescription;

  const TrendingCard({
    super.key,
    this.id,
    required this.title,
    required this.subtitle,
    required this.price,
    required this.tag,
    required this.tagColor,
    required this.tagTextColor,
    this.imageUrl,
    this.requiresPrescription = false,
  });

  double get _parsedPrice {
    final cleaned = price.replaceAll('₹', '').replaceAll(',', '').trim();
    return double.tryParse(cleaned) ?? 0;
  }

  String get _cartId => (id != null && id!.trim().isNotEmpty) ? id!.trim() : title.toLowerCase().replaceAll(' ', '_');

  @override
  Widget build(BuildContext context) {
    final qty = context.watch<CartNotifier>().quantityOf(_cartId);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.outlineBorder),
        boxShadow: [BoxShadow(color: AppTheme.primary.withValues(alpha: 0.045), blurRadius: 14, offset: const Offset(0, 5))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ImagePlaceholder(
            id: id,
            name: title,
            imageUrl: imageUrl,
            tag: tag,
            tagColor: tagColor,
            tagTextColor: tagTextColor,
          ),
          const SizedBox(height: 10),
          Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.text)),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(fontSize: 12, color: AppTheme.mutedText)),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  price,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: AppTheme.text),
                ),
              ),
              const SizedBox(width: 4),
              if (qty == 0)
                ElevatedButton(
                  onPressed: () => addMedicineToCartWithFeedback(
                    context,
                    CartItem(
                      id: _cartId,
                      name: title,
                      pack: subtitle,
                      price: _parsedPrice,
                      requiresPrescription: requiresPrescription,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('+ Add', style: TextStyle(fontSize: 12)),
                )
              else
                Semantics(
                  label: '$title quantity',
                  value: '$qty',
                  increasedValue: qty < 50 ? '${qty + 1}' : null,
                  decreasedValue: '${qty - 1}',
                  onIncrease: qty < 50
                      ? () => context.read<CartNotifier>().add(
                            CartItem(
                              id: _cartId,
                              name: title,
                              pack: subtitle,
                              price: _parsedPrice,
                              requiresPrescription: requiresPrescription,
                            ),
                          )
                      : null,
                  onDecrease: () => context.read<CartNotifier>().remove(_cartId),
                  child: ExcludeSemantics(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Decrease quantity, $title',
                            icon: const Icon(Icons.remove, size: 15, color: AppTheme.primary),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => context.read<CartNotifier>().remove(_cartId),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 100),
                              transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                              child: Text('$qty',
                                  key: ValueKey(qty),
                                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primary, fontSize: 12)),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Increase quantity, $title',
                            icon: const Icon(Icons.add, size: 15, color: AppTheme.primary),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 34, minHeight: 36),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => context.read<CartNotifier>().add(
                                  CartItem(
                                    id: _cartId,
                                    name: title,
                                    pack: subtitle,
                                    price: _parsedPrice,
                                    requiresPrescription: requiresPrescription,
                                  ),
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  final String? id;
  final String name;
  final String? imageUrl;
  final String tag;
  final Color tagColor;
  final Color tagTextColor;
  const _ImagePlaceholder({
    this.id,
    required this.name,
    this.imageUrl,
    required this.tag,
    required this.tagColor,
    required this.tagTextColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 112,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: MedicineImage(
              id: id,
              name: name,
              imageUrl: imageUrl,
              fit: BoxFit.contain,
              fallbackIcon: Icons.medication,
              fallbackIconSize: 48,
              fallbackIconColor: Colors.grey.shade400,
              fallbackBackgroundColor: const Color(0xFFF5F8F9),
            ),
          ),
          Positioned(
            top: 6, left: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: tagColor, borderRadius: BorderRadius.circular(4)),
              child: Text(tag,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tagTextColor)),
            ),
          ),
        ],
      ),
    );
  }
}
