import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../cart/providers/cart_notifier.dart';
import '../profile/providers/customer_address_provider.dart';
import '../profile/providers/profile_notifier.dart';
import '../../core/theme.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/circle_action_button.dart';
import 'address.dart';
import 'checkout_blocker.dart';
import 'coupon_offers.dart';
import 'order_review.dart';

class Payment extends StatefulWidget {
  const Payment({super.key});

  @override
  State<Payment> createState() => _PaymentState();
}

class _PaymentState extends State<Payment> {
  String method = 'UPI';
  String? upiApp;
  bool _openingReview = false;
  bool _redirecting = false;

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartNotifier>();
    final addressProvider = context.watch<CustomerAddressProvider?>();
    final profile = context.watch<ProfileNotifier?>();
    final activeAddress =
        addressProvider?.selectedAddress ?? addressProvider?.defaultAddress;
    final lockedAddressId =
        cart.isLocked ? cart.remoteCart?.deliveryAddress?.addressId : null;
    final hasAddress = hasValidCheckoutAddress(
      isLocked: cart.isLocked,
      lockedAddressId: lockedAddressId,
      selectedOrDefaultAddress: activeAddress,
      hasLoadedAddressProvider: addressProvider?.hasLoaded ?? false,
      fallbackProfileAddress: profile?.address,
    );

    if (!hasAddress) {
      if (!_redirecting) {
        _redirecting = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.pushReplacement(
            context,
            MaterialPageRoute<void>(
              builder: (_) => const Address(popOnSelect: false),
            ),
          );
        });
      }
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final isRxSatisfied =
        cart.isLocked || !cart.hasRxLines || cart.hasPrescriptionAttached;
    if (!isRxSatisfied) {
      if (!_redirecting) {
        _redirecting = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (Navigator.canPop(context)) {
            Navigator.pop(context);
          }
        });
      }
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final payable = cart.totalPrice;
    final hasCoupon = cart.couponCode != null;
    final isOrderReady = hasAddress && isRxSatisfied;
    final deliverToLabel = activeAddress?.displayDetails ??
        ((addressProvider?.hasLoaded != true &&
                (profile?.address.trim().isNotEmpty ?? false))
            ? profile!.address.trim()
            : 'Locked delivery address');
    final patientLabel = cart.isOrderingForFamilyMember
        ? cart.orderingForDisplay
        : ((profile?.name.trim().isNotEmpty ?? false)
            ? '${profile!.name.trim()} (Self)'
            : 'Self');

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Column(
        children: [
          const PharmaSubpageHeader(
            title: 'Payment Options',
            subtitle: 'Choose your preferred payment method',
          ),
          Expanded(
            child: AppTheme.constrainWidth(
              ListView(
                padding: EdgeInsets.fromLTRB(
                  AppTheme.horizontalPadding(context),
                  8,
                  AppTheme.horizontalPadding(context),
                  24,
                ),
                children: [
          if (cart.isLocked) ...[
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.amber.shade400),
              ),
              child: Row(
                children: [
                  const Icon(Icons.timer_outlined, color: Colors.amber, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '15-Minute Inventory Hold Active',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        Text(
                          'Items reserved for ${cart.remainingHoldFormatted} to prevent stockout.',
                          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      cart.remainingHoldFormatted,
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87),
                    ),
                  ),
                ],
              ),
            ),
          ],
          _panel(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isOrderReady || hasCoupon || cart.discountPaise > 0) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: isOrderReady ? AppTheme.surfaceLow : AppTheme.warningBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(children: [
                      Icon(
                        isOrderReady ? Icons.verified_outlined : Icons.warning_amber_rounded,
                        color: isOrderReady ? AppTheme.primary : const Color(0xFFB45309),
                        size: 19,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          !isOrderReady
                              ? 'Prescription required before placing this order'
                              : (hasCoupon
                                  ? 'Coupon \'${cart.couponCode}\' applied · Saved ₹${(cart.discountPaise / 100).toStringAsFixed(0)}'
                                  : (cart.discountPaise > 0
                                      ? 'Saved ₹${(cart.discountPaise / 100).toStringAsFixed(0)} on this order'
                                      : 'Verified order · Ready for checkout')),
                          style: TextStyle(
                            color: isOrderReady ? AppTheme.primaryDark : const Color(0xFF92400E),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 12),
                ],
                // Compact read-only order summary (F11)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.outlineBorder),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 16, color: AppTheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              deliverToLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.text),
                            ),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 40),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            child: const Text('Change', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(Icons.person_outline_rounded, size: 16, color: AppTheme.primaryDark),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '$patientLabel · ${cart.totalCount} ${cart.totalCount == 1 ? 'item' : 'items'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                            ),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 40),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            child: const Text('Change', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 24),
                const Text(
                  'TO PAY',
                  style: TextStyle(fontSize: 12, color: AppTheme.mutedText, letterSpacing: .5),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        cart.remoteCart?.formattedTotalPayable ?? '₹${payable.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.primaryDark,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _showCoupon,
                      child: Text(
                        hasCoupon ? 'Coupon applied ✓' : 'Coupons & Offers',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const Row(children: [
            Icon(Icons.bolt, color: AppTheme.deliveryYellow, size: 22),
            SizedBox(width: 8),
            Text('Recommended · Fastest', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ],
          ),
          const SizedBox(height: 10),
          _panel(
            Column(
              children: [
                const Align(alignment: Alignment.centerLeft, child: Text('Pay Online via PhonePe', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold))),
                const SizedBox(height: 4),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'UPI (PhonePe, GPay, Paytm, CRED) · Redirects to PhonePe Checkout',
                    style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ['PhonePe', 'GPay', 'Paytm', 'CRED']
                      .map(
                        (name) => ChoiceChip(
                          label: Text(name),
                          selected: upiApp == name,
                          onSelected: (_) => setState(() {
                            upiApp = name;
                            method = 'UPI ($name)';
                          }),
                          backgroundColor: AppTheme.mutedBg,
                          selectedColor: AppTheme.primaryContainer,
                          labelStyle: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: upiApp == name
                                ? AppTheme.primary
                                : AppTheme.textSecondary,
                          ),
                          side: BorderSide(
                            color: upiApp == name
                                ? AppTheme.primary
                                : AppTheme.outlineBorder,
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 18),
                const Divider(),
                const Align(alignment: Alignment.centerLeft, child: Padding(
                  padding: EdgeInsets.only(top: 8, bottom: 4),
                  child: Text('Other payment methods', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                )),
                RadioGroup<String>(
                  groupValue: method,
                  onChanged: (value) => setState(() {
                    method = value!;
                    upiApp = null;
                  }),
                  child: Column(
                    children: [
                      _methodTile(
                        'Credit / Debit Card',
                        Icons.credit_card,
                        'Pay securely via PhonePe Checkout',
                        'Card',
                      ),
                      _methodTile(
                        'Net Banking',
                        Icons.account_balance,
                        'Major Indian banks via PhonePe Checkout',
                        'Net Banking',
                      ),
                      _methodTile(
                        'Cash / QR on Delivery',
                        Icons.payments_outlined,
                        'Pay at your doorstep',
                        'COD',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
              ],
            ),
          ),
          ),
        ],
      ),
      bottomNavigationBar: PharmaFloatingBottomBar(
        child: ElevatedButton.icon(
          onPressed: (_openingReview || !isOrderReady)
              ? null
              : () async {
                  setState(() => _openingReview = true);
                  try {
                    await Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => OrderReview(amount: payable, method: method),
                      ),
                    );
                  } finally {
                    if (mounted) setState(() => _openingReview = false);
                  }
                },
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(double.infinity, 54),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(27),
            ),
          ),
          icon: const Icon(Icons.lock_outline_rounded),
          label: Text('Continue · ₹${payable.toStringAsFixed(0)}'),
        ),
      ),
    );
  }

  Widget _methodTile(
    String title,
    IconData icon,
    String subtitle,
    String value,
  ) => RadioListTile<String>(
    contentPadding: EdgeInsets.zero,
    value: value,
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
    subtitle: Text(subtitle),
    secondary: Icon(icon, color: AppTheme.primary),
  );

  void _showCoupon() {
    final cart = context.read<CartNotifier>();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => CouponOffers(
        applied: cart.couponCode != null,
        onApply: (code) {},
      ),
    );
  }
}

Widget _panel(Widget child) => Material(
  color: Colors.white,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(24),
    side: const BorderSide(color: AppTheme.outlineBorder),
  ),
  clipBehavior: Clip.antiAlias,
  child: Padding(padding: const EdgeInsets.all(20), child: child),
);
