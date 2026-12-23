import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/cart_item.dart';
import '../../core/models/medicine_model.dart';
import '../cart/cart.dart';
import '../cart/cart_add_helper.dart';
import '../cart/providers/cart_notifier.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/cart_icon_button.dart';
import '../../core/widgets/medicine_image.dart';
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
        actions: const [
          CartIconButton(iconColor: AppTheme.text),
          SizedBox(width: 4),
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
            ..._buildInfoSections(),
            if (_medicine.substitutes.isNotEmpty) ...[
              const SizedBox(height: 20),
              _buildSubstitutesSection(),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomBar(context),
    );
  }

  List<Widget> _buildInfoSections() {
    final entries = <({IconData icon, String title, String content, bool collapsible})>[
      if ((_medicine.uses ?? '').isNotEmpty)
        (
          icon: Icons.healing_outlined,
          title: 'Uses',
          content: _medicine.uses!,
          collapsible: true,
        ),
      if ((_medicine.sideEffects ?? '').isNotEmpty)
        (
          icon: Icons.info_outline_rounded,
          title: 'Side Effects',
          content: _medicine.sideEffects!,
          collapsible: true,
        ),
      if ((_medicine.storage ?? '').isNotEmpty)
        (
          icon: Icons.thermostat_outlined,
          title: 'Storage',
          content: _medicine.storage!,
          collapsible: false,
        ),
      if ((_medicine.expiry ?? '').isNotEmpty)
        (
          icon: Icons.event_outlined,
          title: 'Expiry',
          content: _medicine.expiry!,
          collapsible: false,
        ),
      if ((_medicine.soldBy ?? '').isNotEmpty && _medicine.soldBy != _medicine.expiry)
        (
          icon: Icons.storefront_outlined,
          title: 'Sold By',
          content: _medicine.soldBy!,
          collapsible: false,
        ),
    ];

    if (entries.isEmpty) return const [];

    return [
      const SizedBox(height: 16),
      Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.outlineBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (var i = 0; i < entries.length; i++) ...[
              if (i > 0)
                const Divider(height: 1, color: AppTheme.outlineBorder),
              if (entries[i].collapsible)
                Theme(
                  data: Theme.of(context)
                      .copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    leading: Icon(
                      entries[i].icon,
                      size: 20,
                      color: AppTheme.primary,
                    ),
                    title: Text(
                      entries[i].title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.text,
                      ),
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          entries[i].content,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        entries[i].icon,
                        size: 20,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entries[i].title,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.text,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              entries[i].content,
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    ];
  }

  Widget _buildSubstitutesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Substitutes & Generics',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppTheme.text,
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 172 +
              ((MediaQuery.textScalerOf(context).scale(14) / 14) - 1.0)
                  .clamp(0.0, 1.0) *
                  48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _medicine.substitutes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final sub = _medicine.substitutes[index];
              return SizedBox(
                width: 148,
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => MedicineDetail(medicine: sub),
                      ),
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.outlineBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 76,
                            width: double.infinity,
                            child: MedicineImage(
                              id: sub.id,
                              name: sub.name,
                              imageUrl: sub.imageUrl,
                              fit: BoxFit.contain,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            sub.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.text,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '₹${sub.price}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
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
                          if (_quantity != 1) {
                            setState(() => _quantity = 1);
                          }
                          addMedicineToCartWithFeedback(
                            context,
                            cartItem.copyWith(quantity: addedQty),
                            useImmediateSync: true,
                          );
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
