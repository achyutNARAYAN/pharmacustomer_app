import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/models/cart_item.dart';
import '../../../core/models/medicine_model.dart';
import '../../../core/providers/wishlist_notifier.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/medicine_image.dart';
import '../../cart/cart_add_helper.dart';
import '../../cart/providers/cart_notifier.dart';

/// Compact medicine card for Home's "Popular Medicines" horizontal strip.
class TrendingCard extends StatelessWidget {
  final String? id;
  final String title;
  final String subtitle;
  final String price;
  final String? mrp;
  final int? discountPercent;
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
    this.mrp,
    this.discountPercent,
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

  String get _cartId => (id != null && id!.trim().isNotEmpty)
      ? id!.trim()
      : title.toLowerCase().replaceAll(' ', '_');

  @override
  Widget build(BuildContext context) {
    final qty = context.watch<CartNotifier>().quantityOf(_cartId);
    CustomerPreferencesNotifier? prefs;
    try {
      prefs = context.watch<CustomerPreferencesNotifier>();
    } catch (_) {}
    final isWishlisted = prefs?.isWishlisted(_cartId) ?? false;

    final displayPrice = Medicine.formatCompactRupees(price);
    final displayMrp =
        mrp != null && mrp!.isNotEmpty ? Medicine.formatCompactRupees(mrp!) : null;
    final showDiscountBadge = discountPercent != null && discountPercent! >= 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.outlineBorder.withValues(alpha: 0.85)),
        boxShadow: AppTheme.softCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top row: % OFF (or OTC/Rx) pill + Wishlist Heart
          Row(
            children: [
              if (showDiscountBadge)
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      '$discountPercent% OFF',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ),
                )
              else
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: tagColor,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      tag,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: tagTextColor,
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 4),
              Semantics(
                button: true,
                label: isWishlisted ? 'Remove from wishlist' : 'Save to wishlist',
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => prefs?.toggleWishlist(_cartId),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(
                      isWishlisted
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 18,
                      color: isWishlisted
                          ? const Color(0xFFEF4444)
                          : AppTheme.mutedText,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Product Photo Container
          Container(
            height: 86,
            width: double.infinity,
            padding: const EdgeInsets.all(6),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: MedicineImage(
              id: id,
              name: title,
              imageUrl: imageUrl,
              fit: BoxFit.contain,
              cleanWhiteBackground: true,
              fallbackIcon: Icons.medication,
              fallbackIconSize: 38,
              fallbackIconColor: Colors.grey.shade400,
              fallbackBackgroundColor: Colors.white,
            ),
          ),
          const SizedBox(height: 9),

          // Medicine Title
          Expanded(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                height: 1.2,
                color: AppTheme.text,
              ),
            ),
          ),
          const SizedBox(height: 6),

          // Price + Strikethrough MRP + Circular '+' (or Stepper)
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(
                        displayPrice,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: AppTheme.text,
                        ),
                      ),
                    ),
                    if (showDiscountBadge && displayMrp != null) ...[
                      const SizedBox(width: 4),
                      Text(
                        displayMrp,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          decoration: TextDecoration.lineThrough,
                          fontSize: 11.5,
                          color: AppTheme.mutedText,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              if (qty == 0)
                Semantics(
                  button: true,
                  label: 'Add $title to cart',
                  child: Material(
                    color: AppTheme.primary,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => addMedicineToCartWithFeedback(
                        context,
                        CartItem(
                          id: _cartId,
                          name: title,
                          pack: subtitle,
                          price: _parsedPrice,
                          requiresPrescription: requiresPrescription,
                        ),
                      ),
                      child: const SizedBox(
                        width: 32,
                        height: 32,
                        child: Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 19,
                        ),
                      ),
                    ),
                  ),
                )
              else
                Container(
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => context.read<CartNotifier>().remove(_cartId),
                        child: const Padding(
                          padding: EdgeInsets.all(5),
                          child: Icon(
                            Icons.remove_rounded,
                            size: 14,
                            color: AppTheme.primaryDark,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Text(
                          '$qty',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primaryDark,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => context.read<CartNotifier>().add(
                              CartItem(
                                id: _cartId,
                                name: title,
                                pack: subtitle,
                                price: _parsedPrice,
                                requiresPrescription: requiresPrescription,
                              ),
                            ),
                        child: const Padding(
                          padding: EdgeInsets.all(5),
                          child: Icon(
                            Icons.add_rounded,
                            size: 14,
                            color: AppTheme.primaryDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
