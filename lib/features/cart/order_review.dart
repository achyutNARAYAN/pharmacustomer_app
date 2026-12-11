import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/errors/failures.dart';
import '../cart/providers/cart_notifier.dart';
import '../profile/providers/profile_notifier.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../profile/providers/customer_address_provider.dart';
import '../prescriptions/providers/prescription_provider.dart';
import 'address.dart';
import 'payment_processing.dart';

class OrderReview extends StatefulWidget {
  const OrderReview({super.key, required this.amount, required this.method});
  final double amount;
  final String method;

  @override
  State<OrderReview> createState() => _OrderReviewState();
}

class _OrderReviewState extends State<OrderReview> {
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<CustomerAddressProvider>().ensureLoaded();
      } catch (_) {}
    });
  }

  String _formatPharmacyName(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    final words = raw.trim().split(RegExp(r'\s+'));
    if (words.length <= 2) return words.join(' ');
    return '${words[0]} ${words[1]}';
  }

  Future<void> _handlePay({
    required CartNotifier cart,
    required bool isServiceable,
    required String? activeAddressId,
  }) async {
    if (_isSubmitting) return;

    if (activeAddressId == null || activeAddressId.trim().isEmpty) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => const Address(popOnSelect: true),
        ),
      );
      return;
    }

    if (!isServiceable) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
              SizedBox(width: 8),
              Text('Unserviceable Address'),
            ],
          ),
          content: Text(
            'Delivery availability has not been confirmed for this address. '
            'Select it again to check nearby pharmacy availability.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const Address(popOnSelect: true),
                  ),
                );
              },
              child: const Text('Change Address'),
            ),
          ],
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final addrId = activeAddressId.trim();

      if (ApiService.token == null || ApiService.token!.isEmpty) {
        if (!mounted) return;
        AppToast.error(
          context,
          'Please sign in with your mobile number to place an order.',
        );
        return;
      }

      if (cart.items.isEmpty) {
        if (!mounted) return;
        AppToast.info(
          context,
          'Your cart is empty. Check Your Orders for pending orders.',
        );
        return;
      }

      if (cart.hasRxLines && !cart.hasPrescriptionAttached) {
        AppToast.error(
          context,
          'Attach an approved prescription before placing this order.',
        );
        return;
      }
      final previousTotalPaise = cart.totalPayablePaise;
      final previousLines =
          cart.items
              .map(
                (item) =>
                    '${item.id}:${item.name}:${item.quantity}:${item.unitPricePaise}',
              )
              .toList()
            ..sort();
      final lockedCart = await cart.performCheckout(
        addressId: addrId,
        prescriptionId: cart.prescriptionId,
        couponCode: cart.couponCode,
      );
      if (lockedCart == null) {
        throw const NetworkFailure(
          'We could not confirm your cart. Please try again.',
        );
      }
      if (lockedCart.items.isEmpty) {
        throw const ValidationFailure(
          'Your items are no longer available. Please review your cart.',
        );
      }
      if (lockedCart.deliveryAddress?.addressId != addrId) {
        throw const ValidationFailure(
          'The delivery address on this checkout no longer matches your selection. Review the address and try again.',
        );
      }
      if (cart.hasRxLines && !lockedCart.hasPrescription) {
        throw const ValidationFailure(
          'The prescription could not be confirmed. Please return to your cart and attach an approved prescription.',
        );
      }

      final lockedLines =
          lockedCart.items
              .map(
                (item) =>
                    '${item.id}:${item.name}:${item.quantity}:${item.pricePaise}',
              )
              .toList()
            ..sort();
      final itemsChanged = previousLines.join('|') != lockedLines.join('|');
      if (lockedCart.totalPayablePaise != previousTotalPaise || itemsChanged) {
        final continueAtUpdatedTotal = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Order total updated'),
            content: Text(
              '${itemsChanged ? 'Availability, quantity, or item pricing changed. ' : ''}'
              'The final total is ₹${(lockedCart.totalPayablePaise / 100).toStringAsFixed(2)} '
              'instead of ₹${(previousTotalPaise / 100).toStringAsFixed(2)}. Review the updated order before continuing.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Review later'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Continue to payment'),
              ),
            ],
          ),
        );
        if (continueAtUpdatedTotal != true) return;
      }
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => PaymentProcessing(
            amount: lockedCart.totalPayablePaise / 100.0,
            method: widget.method,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e is Failure ? e.message : e.toString();
      AppToast.error(context, msg);
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartNotifier>();
    final profile = context.watch<ProfileNotifier>();
    final attachedPrescriptionId = cart.prescriptionId;
    final attachedPrescription = context
        .watch<PrescriptionProvider?>()
        ?.prescriptions
        .where(
          (p) =>
              attachedPrescriptionId != null &&
              (p.id == attachedPrescriptionId ||
                  p.localId == attachedPrescriptionId),
        )
        .toList()
        .firstOrNull;

    CustomerAddressProvider? addressProvider;
    try {
      addressProvider = Provider.of<CustomerAddressProvider>(context);
    } catch (_) {}

    final lockedAddressId = cart.isLocked
        ? cart.remoteCart?.deliveryAddress?.addressId
        : null;
    final reservedAddress = lockedAddressId == null
        ? null
        : addressProvider?.addresses
              .where((a) => a.id == lockedAddressId)
              .firstOrNull;
    final activeAddress = cart.isLocked
        ? reservedAddress
        : (addressProvider?.selectedAddress ?? addressProvider?.defaultAddress);
    final deliveryAddress = activeAddress != null
        ? activeAddress.displayDetails
        : (cart.isLocked
              ? 'Reserved delivery address${cart.remoteCart?.deliveryAddress?.pincode != null ? ' · PIN ${cart.remoteCart!.deliveryAddress!.pincode}' : ''}'
              : ((profile.address.isNotEmpty &&
                        profile.address != 'Set delivery location')
                    ? profile.address
                    : 'Primary Delivery Location'));

    final activeAddressId = lockedAddressId ?? activeAddress?.id;
    final hasAddress = activeAddressId?.trim().isNotEmpty == true;
    final isServiceable = hasAddress &&
        ((cart.isLocked && cart.remainingHoldSeconds > 0 &&
                lockedAddressId == activeAddressId) ||
            (activeAddressId != null &&
                cart.isStoreAllocatedFor(activeAddressId)));
    final displayedAmount = cart.remoteCart != null
        ? cart.totalPayablePaise / 100.0
        : widget.amount;
    final displayedAmountLabel =
        cart.remoteCart?.formattedTotalPayable ??
        '₹${displayedAmount.toStringAsFixed(0)}';

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        leading: const BackButton(),
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Review & Confirm Order'),
            Text(
              'Express Checkout',
              style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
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
                  const Icon(
                    Icons.timer_outlined,
                    color: Colors.amber,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          cart.remainingHoldSeconds > 0
                              ? '15-Minute Inventory Hold Active'
                              : 'Inventory hold expired',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          cart.remainingHoldSeconds > 0
                              ? 'Items reserved for ${cart.remainingHoldFormatted} to prevent stockout.'
                              : 'We will recheck availability before payment.',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      cart.remainingHoldFormatted,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          _card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _iconBox(Icons.local_shipping_outlined),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              const Text(
                                'Express Delivery Slot',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isServiceable
                                      ? const Color(0xFFE8F5E9)
                                      : const Color(0xFFFFEBEE),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  isServiceable
                                      ? 'Serviceable'
                                      : 'Unserviceable PIN',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: isServiceable
                                        ? const Color(0xFF2E7D32)
                                        : const Color(0xFFC62828),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            deliveryAddress,
                            style: const TextStyle(
                              color: AppTheme.mutedText,
                              height: 1.35,
                            ),
                          ),
                          if (activeAddress != null &&
                              activeAddress.contactDisplay.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Receiver: ${activeAddress.contactDisplay}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                          if (cart.isOrderingForFamilyMember) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryContainer.withValues(
                                  alpha: 0.6,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppTheme.primary.withValues(
                                    alpha: 0.25,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.people_rounded,
                                    size: 15,
                                    color: AppTheme.primaryDark,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'Ordering for ${cart.orderingForDisplay}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.primaryDark,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (cart.allocatedStore != null) ...[
                  const SizedBox(height: 12),
                  const Divider(height: 1),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.storefront_outlined,
                        size: 16,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Pharmacy: ${_formatPharmacyName(cart.allocatedStore)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.primaryDark,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (!isServiceable) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFEBEE),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFEF9A9A)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: Color(0xFFC62828),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Delivery availability has not been confirmed for this address. Select it again to check nearby pharmacy availability.',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFC62828),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          _card(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Medicines · ${cart.totalCount} items',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Divider(height: 26),
                ...cart.items.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _iconBox(Icons.medication_outlined, small: true),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${item.pack} · ${item.quantity} unit',
                                style: const TextStyle(
                                  color: AppTheme.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '₹${item.total.toStringAsFixed(0)}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(),
                _row(
                  'Items total',
                  cart.remoteCart?.formattedItemsTotal ??
                      '₹${(cart.itemsTotalPaise / 100).toStringAsFixed(0)}',
                ),
                if (cart.discountPaise > 0) ...[
                  _row(
                    cart.couponCode != null
                        ? 'Coupon discount (${cart.couponCode})'
                        : 'Prescription subsidy & discount',
                    '−${cart.remoteCart?.formattedDiscount ?? "₹${(cart.discountPaise / 100).toStringAsFixed(0)}"}',
                    green: true,
                  ),
                ],
                _row(
                  'Express delivery',
                  cart.remoteCart?.formattedDeliveryFee ??
                      (cart.deliveryFeePaise == 0
                          ? 'FREE'
                          : '₹${(cart.deliveryFeePaise / 100).toStringAsFixed(0)}'),
                  green: cart.deliveryFeePaise == 0,
                ),
                _row('Handling & packaging', 'FREE', green: true),
                _row('Taxes (GST included)', 'Included'),
                const Divider(height: 24),
                _row(
                  'Total payable',
                  cart.remoteCart?.formattedTotalPayable ??
                      displayedAmountLabel,
                  bold: true,
                ),
                if (cart.hasRxLines && cart.hasPrescriptionAttached) ...[
                  const Divider(height: 24),
                  Text(
                    'Prescription: ${cart.attachedPrescriptionName ?? 'Approved prescription attached'}',
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  if (cart.isOrderingForFamilyMember) ...[
                    Text(
                      'Patient: ${cart.orderingForDisplay}',
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (cart.selectedPatient?.allergies.isNotEmpty == true)
                      Text(
                        'Allergies: ${cart.selectedPatient!.allergies.join(', ')}',
                        style: const TextStyle(
                          color: AppTheme.warningText,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ] else if (attachedPrescription?.patientName
                          ?.trim()
                          .isNotEmpty ==
                      true)
                    Text(
                      'For ${attachedPrescription!.patientName}',
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          _card(
            Row(
              children: [
                _iconBox(Icons.account_balance_wallet_outlined),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Payment method',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.method,
                        style: const TextStyle(color: AppTheme.mutedText),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.verified_user_outlined,
                size: 18,
                color: AppTheme.mutedText,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'By authorizing, you confirm this order and agree to the pharmacy dispensing terms.',
                  style: TextStyle(color: AppTheme.mutedText, height: 1.4),
                ),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
          child: ElevatedButton.icon(
            onPressed: _isSubmitting
                ? null
                : () => _handlePay(
                    cart: cart,
                    isServiceable: isServiceable,
                    activeAddressId: activeAddressId,
                  ),
            icon: _isSubmitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    isServiceable
                        ? Icons.verified_user_outlined
                        : Icons.lock_outline_rounded,
                  ),
            label: Text(
              _isSubmitting
                  ? 'Confirming Payment…'
                  : isServiceable
                  ? 'Pay  $displayedAmountLabel'
                  : (activeAddress == null
                        ? 'Choose Delivery Address'
                        : 'Check Delivery Availability'),
            ),
            style: _isSubmitting
                ? ElevatedButton.styleFrom(
                    disabledBackgroundColor: AppTheme.primary.withValues(
                      alpha: 0.7,
                    ),
                    disabledForegroundColor: Colors.white,
                  )
                : isServiceable
                ? null
                : ElevatedButton.styleFrom(
                    backgroundColor: Colors.grey.shade600,
                  ),
          ),
        ),
      ),
    );
  }
}

Widget _card(Widget child) => Material(
  color: Colors.white,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(24),
    side: const BorderSide(color: AppTheme.outlineBorder),
  ),
  clipBehavior: Clip.antiAlias,
  child: Padding(padding: const EdgeInsets.all(20), child: child),
);

Widget _iconBox(IconData icon, {bool small = false}) => Container(
  width: small ? 38 : 48,
  height: small ? 38 : 48,
  decoration: BoxDecoration(
    color: AppTheme.surfaceLow,
    borderRadius: BorderRadius.circular(14),
  ),
  child: Icon(icon, color: AppTheme.primary, size: small ? 21 : 25),
);

Widget _row(
  String label,
  String value, {
  bool bold = false,
  bool green = false,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Text(
          label,
          style: TextStyle(
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            height: 1.3,
          ),
        ),
      ),
      const SizedBox(width: 12),
      Text(
        value,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: green
              ? AppTheme.successText
              : (bold ? AppTheme.primaryDark : AppTheme.text),
        ),
      ),
    ],
  ),
);
