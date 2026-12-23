import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/cart_item.dart';
import '../../core/models/medicine_model.dart';
import '../cart/cart.dart';
import '../cart/cart_add_helper.dart';
import '../cart/providers/cart_notifier.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../prescriptions/providers/prescription_provider.dart';
import '../prescriptions/repositories/prescription_repository.dart';
import 'widgets/delivery_banner.dart';
import 'widgets/medicine_hero_card.dart';
import 'widgets/prescription_required_banner.dart';

class MedicineDetail extends StatefulWidget {
  final Medicine medicine;
  const MedicineDetail({super.key, required this.medicine});

  @override
  State<MedicineDetail> createState() => _MedicineDetailState();
}

class _MedicineDetailState extends State<MedicineDetail> {
  late Medicine _medicine;
  int _quantity = 1;

  @override
  void initState() {
    super.initState();
    _medicine = widget.medicine;
    _fetchLiveDetails();
  }

  Future<void> _fetchLiveDetails() async {
    final id = widget.medicine.id;
    if (id != null && id.isNotEmpty) {
      try {
        final data = await ApiService.getMedicineById(id);
        if (data != null && mounted) {
          setState(() {
            _medicine = Medicine.fromJson(data);
          });
        }
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        leading: const BackButton(color: AppTheme.text),
        title: const Text(
          'Medicine Details',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: AppTheme.text,
          ),
        ),
        actions: [
          Consumer<CartNotifier>(
            builder: (context, cart, _) => Stack(
              clipBehavior: Clip.none,
              children: [
                IconButton(
                  tooltip: cart.totalCount > 0
                      ? 'Cart, ${cart.totalCount} items'
                      : 'Cart',
                  icon: const Icon(
                    Icons.shopping_bag_outlined,
                    color: AppTheme.text,
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => const Cart()),
                  ),
                ),
                if (cart.totalCount > 0)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: ExcludeSemantics(
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: AppTheme.primary,
                          shape: BoxShape.circle,
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 18,
                          minHeight: 18,
                        ),
                        child: Text(
                          '${cart.totalCount}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const DeliveryBanner(),
            const SizedBox(height: 16),
            MedicineHeroCard(medicine: _medicine),
            if (_medicine.isInjectable) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFFCD34D)),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.medical_information_outlined,
                      size: 16,
                      color: Color(0xFFB45309),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'For administration by a healthcare professional',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_medicine.requiresPrescription) ...[
              const SizedBox(height: 16),
              const PrescriptionRequiredBanner(),
            ],
            const SizedBox(height: 80),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomBar(context),
    );
  }

  String get _cartId {
    final id = _medicine.id?.trim();
    if (id != null && id.isNotEmpty) return id;
    return _medicine.name.toLowerCase().replaceAll(' ', '_');
  }

  Widget _buildBottomBar(BuildContext context) {
    final price =
        double.tryParse(
          _medicine.price.replaceAll('₹', '').replaceAll(',', '').trim(),
        ) ??
        0.0;
    final cartId = _cartId;
    final cart = context.watch<CartNotifier>();
    final cartQty = cart.quantityOf(cartId);
    final isInCart = cartQty > 0;
    final displayQty = isInCart ? cartQty : _quantity;
    final cartItem = CartItem(
      id: cartId,
      name: _medicine.name,
      pack: _medicine.tag ?? '',
      price: price,
      quantity: displayQty,
      requiresPrescription: _medicine.requiresPrescription,
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppTheme.outlineBorder)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  border: Border.all(color: AppTheme.outlineBorder),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Decrease quantity',
                      icon: const Icon(
                        Icons.remove,
                        size: 18,
                        color: AppTheme.primary,
                      ),
                      onPressed: () {
                        if (isInCart) {
                          context.read<CartNotifier>().remove(cartId);
                        } else {
                          setState(
                            () => _quantity = (_quantity - 1).clamp(1, 50),
                          );
                        }
                      },
                    ),
                    Text(
                      '$displayQty',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: AppTheme.text,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Increase quantity',
                      icon: const Icon(
                        Icons.add,
                        size: 18,
                        color: AppTheme.primary,
                      ),
                      onPressed: () {
                        if (isInCart) {
                          context.read<CartNotifier>().add(cartItem);
                        } else {
                          setState(
                            () => _quantity = (_quantity + 1).clamp(1, 50),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: !_medicine.isAvailable && !isInCart
                      ? null
                      : () {
                          if (isInCart) {
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => const Cart(),
                              ),
                            );
                            return;
                          }

                          final addedQty = _quantity;
                          final cartNotifier = context.read<CartNotifier>();
                          final wasPromptEligible =
                              _medicine.requiresPrescription &&
                              cartNotifier.shouldPromptForRx;
                          cartNotifier.addMedicine(
                            cartId,
                            quantity: addedQty,
                            localFallback: cartItem,
                          );
                          if (_quantity != 1) {
                            setState(() => _quantity = 1);
                          }

                          if (_medicine.requiresPrescription &&
                              !cartNotifier.hasPrescriptionAttached) {
                            final rxProv =
                                context.read<PrescriptionProvider?>();
                            final approved = rxProv?.prescriptions
                                .where(
                                  (p) =>
                                      p.status == PrescriptionStatus.approved,
                                )
                                .toList();
                            if (approved != null && approved.isNotEmpty) {
                              cartNotifier.attachPrescriptionId(
                                approved.first.id,
                              );
                            }
                          }

                          AppToast.cart(
                            context,
                            '$addedQty × ${_medicine.name} added to cart',
                            onViewCart: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => const Cart(),
                              ),
                            ),
                          );

                          if (wasPromptEligible &&
                              !cartNotifier.hasPrescriptionAttached &&
                              context.mounted) {
                            showRxPromptSheet(
                              context,
                              medicineName: _medicine.name,
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      isInCart
                          ? 'View Cart  ₹${(price * displayQty).toStringAsFixed(0)}'
                          : (!_medicine.isAvailable
                              ? 'Out of Stock'
                              : 'Add to Cart  ₹${(price * displayQty).toStringAsFixed(0)}'),
                      maxLines: 1,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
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
