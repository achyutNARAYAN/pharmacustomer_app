import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/errors/failures.dart';
import '../cart/providers/cart_notifier.dart';
import '../profile/providers/profile_notifier.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/utils/pincode_validator.dart';
import '../../core/widgets/app_toast.dart';
import '../profile/providers/customer_address_provider.dart';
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

  String _formatPharmacyName(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    final words = raw.trim().split(RegExp(r'\s+'));
    if (words.length <= 2) return words.join(' ');
    return '${words[0]} ${words[1]}';
  }

  Future<void> _handlePay({
    required CartNotifier cart,
    required bool isServiceable,
    required String? pinCode,
    required String? activeAddressId,
  }) async {
    if (_isSubmitting) return;

    if (!isServiceable) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
              SizedBox(width: 8),
              Text('Unserviceable Address'),
            ],
          ),
          content: Text(
            'Delivery is not available for PIN code ${pinCode ?? "selected"}. '
            'Choose another saved address or add a different delivery address.',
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
      final addrId = activeAddressId != null && activeAddressId.isNotEmpty
          ? activeAddressId
          : 'addr_default';

      final isCod = widget.method.toUpperCase().contains('COD') ||
          widget.method.toUpperCase().contains('CASH');
      if (!isCod && ApiService.token == null) {
        if (!mounted) return;
        AppToast.error(
          context,
          'Please sign in with your mobile number to pay online, or choose Cash on Delivery.',
        );
        return;
      }

      if (cart.items.isEmpty) {
        if (!mounted) return;
        AppToast.info(context, 'Your cart is empty. Check Your Orders for pending orders.');
        return;
      }

      if (ApiService.token != null) {
        await cart.performCheckout(
          addressId: addrId,
          prescriptionId: cart.prescriptionId,
          couponCode: cart.couponCode,
        );
      }
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => PaymentProcessing(
            amount: widget.amount,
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

    CustomerAddressProvider? addressProvider;
    try {
      addressProvider = Provider.of<CustomerAddressProvider>(context);
    } catch (_) {}

    final activeAddress = addressProvider?.selectedAddress ?? addressProvider?.defaultAddress;
    final deliveryAddress = activeAddress != null
        ? activeAddress.displayDetails
        : ((profile.address.isNotEmpty && profile.address != 'Set delivery location')
            ? profile.address
            : 'Primary Delivery Location');

    final pinCode = activeAddress?.pinCode ??
        RegExp(r'\b[1-9][0-9]{5}\b').firstMatch(deliveryAddress)?.group(0);
    final isServiceable = activeAddress != null
        ? activeAddress.isServiceable
        : (pinCode != null ? PincodeValidator.isServiceable(pinCode) : true);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        leading: const BackButton(),
        title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Review & Confirm Order'),
          Text('Express Checkout', style: TextStyle(fontSize: 12, color: AppTheme.mutedText)),
        ]),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), children: [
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
        _card(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _iconBox(Icons.local_shipping_outlined),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                const Text('Express Delivery Slot', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isServiceable ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isServiceable ? 'Serviceable' : 'Unserviceable PIN',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: isServiceable ? const Color(0xFF2E7D32) : const Color(0xFFC62828),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(deliveryAddress, style: const TextStyle(color: AppTheme.mutedText, height: 1.35)),
            if (cart.allocatedStore != null) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.storefront_outlined, size: 15, color: AppTheme.primary),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Pharmacy: ${_formatPharmacyName(cart.allocatedStore)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: AppTheme.primaryDark, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
          ])),
        ])),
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
                const Icon(Icons.error_outline_rounded, color: Color(0xFFC62828), size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'PIN code ${pinCode ?? ""} is currently unserviceable for delivery. Order placement is restricted.',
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
        _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Medicines · ${cart.totalCount} items', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
          const Divider(height: 26),
          ...cart.items.map((item) => Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _iconBox(Icons.medication_outlined, small: true),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(item.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const SizedBox(height: 4),
                Text('${item.pack} · ${item.quantity} unit', style: const TextStyle(color: AppTheme.mutedText)),
              ])),
              const SizedBox(width: 8),
              Text('₹${item.total.toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          )),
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
                '₹${widget.amount.toStringAsFixed(0)}',
            bold: true,
          ),
        ])),
        const SizedBox(height: 16),
        _card(Row(children: [
          _iconBox(Icons.account_balance_wallet_outlined),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Payment method', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 3),
            Text(widget.method, style: const TextStyle(color: AppTheme.mutedText)),
          ])),
        ])),
        const SizedBox(height: 18),
        const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.verified_user_outlined, size: 18, color: AppTheme.mutedText),
          SizedBox(width: 8),
          Expanded(child: Text('By authorizing, you confirm this order and agree to the pharmacy dispensing terms.', style: TextStyle(color: AppTheme.mutedText, height: 1.4))),
        ]),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
          child: ElevatedButton.icon(
            onPressed: _isSubmitting
                ? null
                : () => _handlePay(
                      cart: cart,
                      isServiceable: isServiceable,
                      pinCode: pinCode,
                      activeAddressId: activeAddress?.id,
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
                      ? 'Pay  ₹${widget.amount.toStringAsFixed(0)}'
                      : 'Address Unserviceable',
            ),
            style: _isSubmitting
                ? ElevatedButton.styleFrom(
                    disabledBackgroundColor:
                        AppTheme.primary.withValues(alpha: 0.7),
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
  decoration: BoxDecoration(color: AppTheme.surfaceLow, borderRadius: BorderRadius.circular(14)),
  child: Icon(icon, color: AppTheme.primary, size: small ? 21 : 25),
);

Widget _row(String label, String value, {bool bold = false, bool green = false}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Expanded(child: Text(label, style: TextStyle(fontWeight: bold ? FontWeight.bold : FontWeight.normal, height: 1.3))),
    const SizedBox(width: 12),
    Text(value, style: TextStyle(fontWeight: FontWeight.bold, color: green ? AppTheme.successText : (bold ? AppTheme.primaryDark : AppTheme.text))),
  ]),
);
