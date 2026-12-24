import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_assets.dart';
import '../../core/errors/failures.dart';
import '../../core/models/cart_item.dart';
import '../cart/providers/cart_notifier.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/circle_action_button.dart';
import '../../core/widgets/coming_soon_sheet.dart';
import '../../core/widgets/customer_support_sheet.dart';
import '../../core/widgets/pharma_illustrations.dart';
import '../cart/cart.dart';
import '../cart/live_tracking.dart';
import '../cart/payment_processing.dart';
import '../cart/tax_invoice.dart';
import '../home/search.dart';
import 'providers/orders_provider.dart';
import 'widgets/order_timeline_stepper.dart';

/// Senior Production-Grade Order History matching Blinkit, Zomato & Zepto standards:
/// - Pinned Active Orders with live tracking & doorstep OTP
/// - Clean Past Orders archive with 1-tap Reorder
/// - Detailed modal sheet for deep receipt & timeline inspection
class OrderHistory extends StatefulWidget {
  final bool isActiveTab;
  const OrderHistory({super.key, this.isActiveTab = true});
  @override
  State<OrderHistory> createState() => _OrderHistoryState();
}

class _OrderHistoryState extends State<OrderHistory> with WidgetsBindingObserver {
  String filter = 'All';
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  Timer? _realtimePollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.isActiveTab) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.isActiveTab) {
          context.read<OrdersProvider>().fetchOrders(silent: true);
          _syncRealtimeTimer();
        }
      });
    }
  }

  @override
  void didUpdateWidget(OrderHistory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActiveTab != oldWidget.isActiveTab) {
      if (widget.isActiveTab) {
        // User just navigated to Order History tab!
        context.read<OrdersProvider>().fetchOrders(silent: true);
        _syncRealtimeTimer();
      } else {
        // User switched away to another tab (Home, Search, Vault, Profile) - stop timer immediately!
        _realtimePollTimer?.cancel();
        _realtimePollTimer = null;
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.isActiveTab) return;
    if (state == AppLifecycleState.resumed) {
      context.read<OrdersProvider>().fetchOrders(silent: true);
      _syncRealtimeTimer();
    } else if (state == AppLifecycleState.paused) {
      _realtimePollTimer?.cancel();
      _realtimePollTimer = null;
    }
  }

  void _syncRealtimeTimer() {
    if (!mounted || !widget.isActiveTab) {
      _realtimePollTimer?.cancel();
      _realtimePollTimer = null;
      return;
    }
    final provider = context.read<OrdersProvider>();
    final hasActive = provider.orders.any((o) => o.isActive);

    if (hasActive) {
      _realtimePollTimer ??= Timer.periodic(const Duration(seconds: 12), (_) {
        if (!mounted || !widget.isActiveTab) {
          _realtimePollTimer?.cancel();
          _realtimePollTimer = null;
          return;
        }
        final prov = context.read<OrdersProvider>();
        if (prov.orders.any((o) => o.isActive)) {
          prov.fetchOrders(silent: true, force: true);
        } else {
          _realtimePollTimer?.cancel();
          _realtimePollTimer = null;
        }
      });
    } else {
      _realtimePollTimer?.cancel();
      _realtimePollTimer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _realtimePollTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleReorder(BuildContext context, OrderModel order) async {
    final cart = context.read<CartNotifier>();
    final ordersProvider = context.read<OrdersProvider>();

    if (ApiService.token == null) {
      for (final item in order.items) {
        cart.add(CartItem(
          id: item.medicineId.isNotEmpty ? item.medicineId : item.name,
          name: item.name,
          pack: item.pack,
          price: item.price,
          quantity: item.quantity,
          requiresPrescription: item.isPrescriptionRequired,
        ));
      }

      AppToast.cart(
        context,
        '${order.items.length} medicines added to your cart',
        onViewCart: () {
          Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const Cart()),
          );
        },
      );
      return;
    }

    final effectiveId = order.id.isNotEmpty ? order.id : order.orderCode;
    final selectedItemIds = order.items
        .map((item) => item.medicineId)
        .where((id) => id.isNotEmpty)
        .toList();

    try {
      final res = await ordersProvider.reorderOrder(
        orderId: effectiveId,
        mode: 'REPLACE',
        selectedItemIds: selectedItemIds,
      );
      await cart.syncRemoteCart(force: true);
      if (!context.mounted) return;

      final serverMsg = res['message']?.toString();
      final toastMsg = (serverMsg != null && serverMsg.trim().isNotEmpty)
          ? serverMsg.trim()
          : '${order.items.length} medicines added to your cart';

      AppToast.cart(
        context,
        toastMsg,
        onViewCart: () {
          Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const Cart()),
          );
        },
      );
    } catch (e) {
      if (!context.mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      AppToast.error(context, msg.isNotEmpty ? msg : 'Unable to reorder right now');
    }
  }

  void _showCancelOrderDialog(BuildContext context, OrderModel order) {
    String selectedReason = 'CUSTOMER_CHANGED_MIND';
    final noteController = TextEditingController();
    bool isSubmitting = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(dialogCtx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(Icons.cancel_outlined, color: Colors.red),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Cancel Order #${order.orderId}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Orders can only be cancelled before the pharmacy starts packing.',
                style: TextStyle(color: AppTheme.mutedText, fontSize: 13),
              ),
              const SizedBox(height: 16),
              const Text('Select reason:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 6),
              ...[
                {'code': 'CUSTOMER_CHANGED_MIND', 'label': 'Changed my mind'},
                {'code': 'ORDERED_BY_MISTAKE', 'label': 'Ordered by mistake'},
                {'code': 'DELIVERY_DELAYED', 'label': 'Delivery is delayed'},
                {'code': 'OTHER', 'label': 'Other reason'},
              ].map((r) {
                final isSelected = selectedReason == r['code'];
                return InkWell(
                  onTap: () => setSheetState(() => selectedReason = r['code']!),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                    child: Row(
                      children: [
                        Icon(
                          isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
                          color: isSelected ? AppTheme.primary : AppTheme.mutedText,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          r['label']!,
                          style: TextStyle(
                            fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                            color: isSelected ? AppTheme.text : AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 8),
              TextField(
                controller: noteController,
                decoration: const InputDecoration(
                  hintText: 'Optional cancellation note...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                  contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          setSheetState(() => isSubmitting = true);
                          try {
                            final ordersProvider = context.read<OrdersProvider>();
                            await ordersProvider.cancelOrder(
                              orderId: order.orderId,
                              reason: selectedReason,
                              note: noteController.text.trim(),
                            );
                            if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                            if (context.mounted) {
                              AppToast.success(context, 'Order cancelled successfully.');
                            }
                          } catch (e) {
                            setSheetState(() => isSubmitting = false);
                            final msg = e is Failure ? e.message : e.toString().replaceFirst('Exception: ', '');
                            if (dialogCtx.mounted) {
                              AppToast.error(dialogCtx, msg);
                            }
                          }
                        },
                  child: isSubmitting
                      ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Confirm Cancellation', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showOrderDetailsSheet(BuildContext context, OrderModel initialOrder) {
    var refreshingStatus = false;
    if (initialOrder.isPaymentPending || initialOrder.isRefundPending) {
      context.read<OrdersProvider>().refreshPaymentStatus(
            initialOrder.orderId,
            syncOrderDetailsOnPaid: true,
          );
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (modalCtx, setSheetState) {
          final ordersProvider = modalCtx.watch<OrdersProvider>();
          final order = ordersProvider.orders
                  .where(
                    (o) =>
                        (initialOrder.id.isNotEmpty && o.id == initialOrder.id) ||
                        o.orderCode == initialOrder.orderCode,
                  )
                  .firstOrNull ??
              initialOrder;

          return DraggableScrollableSheet(
            initialChildSize: 0.72,
            minChildSize: 0.45,
            maxChildSize: 0.92,
            expand: false,
            builder: (_, scrollController) => ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Header: Store Name & Order Code
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            order.storeName ?? 'Assigned pharmacy',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.text,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '#${order.orderId} • ${_formatDateTime(order.createdAt)}',
                            style: const TextStyle(fontSize: 12, color: AppTheme.mutedText),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: _statusBgColor(order.status),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _statusTextColor(order.status).withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        order.status.displayTitle,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _statusTextColor(order.status),
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // Detailed Timeline Stepper
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0F2F1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppTheme.subsidyTeal.withValues(alpha: 0.35),
                    ),
                  ),
                  child: OrderTimelineStepper(
                    status: order.status,
                    statusHistory: order.statusHistory,
                    rejectionReason: order.rejectionReason,
                    cancellationReason: order.cancellationReason,
                    paymentStatus: order.paymentStatus,
                    merchantRefundId: order.merchantRefundId,
                    refundAmountPaise: order.refundAmountPaise,
                  ),
                ),

                if (order.isRefundPending || order.isRefundFailed) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (order.isRefundPending)
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: refreshingStatus
                                ? null
                                : () async {
                                    setSheetState(() => refreshingStatus = true);
                                    await ordersProvider.refreshPaymentStatus(
                                      order.orderId,
                                    );
                                    if (modalCtx.mounted) {
                                      setSheetState(() => refreshingStatus = false);
                                    }
                                  },
                            icon: refreshingStatus
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.refresh_rounded, size: 17),
                            label: const Text('Refresh Refund Status'),
                          ),
                        )
                      else
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red.shade700,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () {
                              Navigator.pop(sheetCtx);
                              showCustomerSupportSheet(context, orderId: order.orderId);
                            },
                            icon: const Icon(Icons.support_agent_rounded, size: 17),
                            label: const Text('Refund Issue — Contact Support'),
                          ),
                        ),
                    ],
                  ),
                ],

                const SizedBox(height: 20),

                // Itemized Bill Section
                const Text(
                  'ITEMS ORDERED',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.6,
                    color: AppTheme.mutedText,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.outlineBorder),
                  ),
                  child: Column(
                    children: [
                      ...order.items.map((item) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE0F2F1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(
                                    Icons.medication_outlined,
                                    size: 16,
                                    color: AppTheme.subsidyTeal,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      Text(
                                        '${item.pack} • Qty: ${item.quantity}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.mutedText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  item.formattedTotal,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          )),
                      const Divider(height: 20),
                      // Bill breakdown
                      _billRow(
                        'Items Total',
                        '₹${(order.itemsTotalPaise / 100).toStringAsFixed(2)}',
                      ),
                      if (order.deliveryFeePaise > 0)
                        _billRow(
                          'Delivery Fee',
                          '₹${(order.deliveryFeePaise / 100).toStringAsFixed(2)}',
                        )
                      else
                        _billRow('Delivery Fee', 'FREE', isSuccess: true),
                      if (order.discountPaise > 0)
                        _billRow(
                          'Discount',
                          '-₹${(order.discountPaise / 100).toStringAsFixed(2)}',
                          isSuccess: true,
                        ),
                      if (order.taxPaise > 0)
                        _billRow(
                          'Taxes & Charges',
                          '₹${(order.taxPaise / 100).toStringAsFixed(2)}',
                        ),
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Total Payable',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.text,
                            ),
                          ),
                          Text(
                            order.formattedTotal,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryDark,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Delivery Address Snapshot
                if (order.deliveryAddressText != null &&
                    order.deliveryAddressText!.isNotEmpty) ...[
                  const Text(
                    'DELIVERY ADDRESS',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.6,
                      color: AppTheme.mutedText,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.outlineBorder),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          color: AppTheme.primary,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (order.contactName != null &&
                                  order.contactName!.isNotEmpty)
                                Text(
                                  order.contactName!,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              Text(
                                order.deliveryAddressText!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.textSecondary,
                                  height: 1.3,
                                ),
                              ),
                              if (order.contactMobile != null &&
                                  order.contactMobile!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    'Mobile: ${order.contactMobile}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.mutedText,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],

                // Action Buttons inside Modal
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: const BorderSide(color: AppTheme.outlineBorder),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () {
                          Navigator.pop(sheetCtx);
                          Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => TaxInvoice(
                                orderId: order.orderId,
                                totalPaid: order.totalPayablePaise / 100.0,
                                orderDate: order.createdAt,
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.description_outlined, size: 18),
                        label: const Text('Invoice'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (order.isPaymentPending)
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFD97706),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => PaymentProcessing(
                                  amount: order.totalPayablePaise / 100.0,
                                  method: order.paymentMethod,
                                  existingOrder: order,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.payment_rounded, size: 18),
                          label: const Text('Pay / Verify'),
                        ),
                      )
                    else if (order.isActive)
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => LiveTracking(orderId: order.orderId),
                              ),
                            );
                          },
                          icon: const Icon(Icons.moped_rounded, size: 18),
                          label: const Text('Live Track'),
                        ),
                      )
                    else
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(sheetCtx);
                            _handleReorder(context, order);
                          },
                          icon: const Icon(Icons.replay_rounded, size: 18),
                          label: const Text('Reorder'),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static Widget _billRow(String label, String value, {bool isSuccess = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isSuccess ? const Color(0xFF16A34A) : AppTheme.text,
            ),
          ),
        ],
      ),
    );
  }

  static String _formatDateTime(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/${dt.year} at $h:$min';
  }

  static Color _statusBgColor(OrderStatus status) {
    switch (status) {
      case OrderStatus.DELIVERED:
      case OrderStatus.REFUNDED:
        return const Color(0xFFDCFCE7);
      case OrderStatus.CANCELLED:
      case OrderStatus.STORE_REJECTED:
      case OrderStatus.DELIVERY_FAILED:
        return const Color(0xFFFEE2E2);
      case OrderStatus.OUT_FOR_DELIVERY:
      case OrderStatus.DRIVER_ASSIGNED:
        return const Color(0xFFE0F2F1);
      default:
        return const Color(0xFFFEF3C7);
    }
  }

  static Color _statusTextColor(OrderStatus status) {
    switch (status) {
      case OrderStatus.DELIVERED:
      case OrderStatus.REFUNDED:
        return const Color(0xFF16A34A);
      case OrderStatus.CANCELLED:
      case OrderStatus.STORE_REJECTED:
      case OrderStatus.DELIVERY_FAILED:
        return Colors.red.shade700;
      case OrderStatus.OUT_FOR_DELIVERY:
      case OrderStatus.DRIVER_ASSIGNED:
        return AppTheme.primaryDark;
      default:
        return const Color(0xFFB45309);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ordersProvider = context.watch<OrdersProvider>();
    final orders = ordersProvider.orders;

    // Filter orders by search & tab
    final filteredOrders = orders.where((o) {
      final matchesTab = switch (filter) {
        'Active' => o.isActive,
        'Delivered' => o.status == OrderStatus.DELIVERED,
        'Cancelled' => o.status == OrderStatus.CANCELLED ||
            o.status == OrderStatus.STORE_REJECTED ||
            o.status == OrderStatus.DELIVERY_FAILED ||
            o.status == OrderStatus.REFUNDED,
        _ => true,
      };
      if (!matchesTab) return false;

      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.trim().toLowerCase();
      final matchesCode = o.orderId.toLowerCase().contains(q);
      final matchesItems = o.items.any((item) => item.name.toLowerCase().contains(q));
      final matchesStore = o.storeName?.toLowerCase().contains(q) ?? false;
      return matchesCode || matchesItems || matchesStore;
    }).toList();

    final activeOrders = filteredOrders.where((o) => o.isActive).toList();
    final pastOrders = filteredOrders.where((o) => !o.isActive).toList();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncRealtimeTimer();
    });

    final hPad = AppTheme.horizontalPadding(context);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          const AtmosphericHeaderBackdrop(height: 230),
          SafeArea(
            bottom: false,
            child: AppTheme.constrainWidth(
              Column(
                children: [
                  _buildOrdersHeader(context),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () => ordersProvider.refresh(),
                      color: AppTheme.primary,
                      child: orders.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                SizedBox(
                                  height: MediaQuery.of(context).size.height * 0.62,
                                  child: Center(
                                    child: Padding(
                                      padding: const EdgeInsets.all(32),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const MedicalBagIllustration(size: 112),
                                          const SizedBox(height: 16),
                                          const Text(
                                            'No orders placed yet',
                                            style: TextStyle(
                                              fontSize: 20,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.text,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          const Text(
                                            'When you place medicines or health orders, they will appear here with live tracking, refills and tax invoices.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: AppTheme.mutedText,
                                              height: 1.4,
                                            ),
                                          ),
                                          const SizedBox(height: 24),
                                          ElevatedButton.icon(
                                            onPressed: () => Navigator.push(
                                              context,
                                              MaterialPageRoute<void>(
                                                builder: (_) => const Search(),
                                              ),
                                            ),
                                            icon: const Icon(
                                              Icons.shopping_basket_outlined,
                                            ),
                                            label: const Text('Browse Medicines'),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: AppTheme.primary,
                                              foregroundColor: Colors.white,
                                              minimumSize: Size.zero,
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 24,
                                                vertical: 13,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(24),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 28),
                            children: [
                              // Rounded Pill Search Bar
                              Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(26),
                                  border: Border.all(
                                    color: AppTheme.outlineBorder
                                        .withValues(alpha: 0.7),
                                  ),
                                  boxShadow: AppTheme.pillShadow,
                                ),
                                child: TextField(
                                  controller: _searchController,
                                  textInputAction: TextInputAction.search,
                                  onChanged: (val) =>
                                      setState(() => _searchQuery = val),
                                  decoration: InputDecoration(
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      color: AppTheme.primary,
                                      size: 21,
                                    ),
                                    suffixIcon: _searchQuery.isNotEmpty
                                        ? IconButton(
                                            icon: const Icon(
                                              Icons.clear,
                                              size: 18,
                                            ),
                                            onPressed: () {
                                              _searchController.clear();
                                              setState(
                                                () => _searchQuery = '',
                                              );
                                            },
                                          )
                                        : null,
                                    hintText:
                                        'Search medicines, order ID or store...',
                                    hintStyle: const TextStyle(
                                      fontSize: 13.5,
                                      color: AppTheme.mutedText,
                                    ),
                                    filled: false,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    contentPadding:
                                        const EdgeInsets.symmetric(
                                      vertical: 13,
                                      horizontal: 14,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),

                              // Pill Filters + Quick Action Button
                              Row(
                                children: [
                                  Expanded(
                                    child: SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          ('All', 'All (${orders.length})'),
                                          ('Active', 'Active'),
                                          ('Delivered', 'Delivered'),
                                          ('Cancelled', 'Cancelled'),
                                        ].map((entry) {
                                          final value = entry.$1;
                                          final label = entry.$2;
                                          final selected = filter == value;
                                          return Padding(
                                            padding: const EdgeInsets.only(
                                              right: 8,
                                            ),
                                            child: Material(
                                              color: selected
                                                  ? AppTheme.primary
                                                  : Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(22),
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(22),
                                                onTap: () => setState(
                                                  () => filter = value,
                                                ),
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 14,
                                                    vertical: 8,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      22,
                                                    ),
                                                    border: Border.all(
                                                      color: selected
                                                          ? AppTheme.primary
                                                          : AppTheme
                                                              .outlineBorder
                                                              .withValues(
                                                                alpha: 0.85,
                                                              ),
                                                    ),
                                                    boxShadow: selected
                                                        ? null
                                                        : AppTheme.pillShadow,
                                                  ),
                                                  child: Text(
                                                    label,
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: selected
                                                          ? Colors.white
                                                          : AppTheme
                                                              .textSecondary,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        }).toList(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  CircleActionButton(
                                    icon: Icons.tune_rounded,
                                    tooltip: 'Order filters & support',
                                    size: 38,
                                    iconSize: 18,
                                    onTap: () => _showOrdersFilterMenu(context),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),

                              if (filteredOrders.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 40,
                                  ),
                                  child: Center(
                                    child: Text(
                                      'No orders match "$filter"',
                                      style: const TextStyle(
                                        color: AppTheme.mutedText,
                                      ),
                                    ),
                                  ),
                                )
                              else ...[
                                // ── 1. ACTIVE ORDERS SECTION ───────────────────
                                if (activeOrders.isNotEmpty &&
                                    (filter == 'All' || filter == 'Active')) ...[
                                  Row(
                                    children: [
                                      Container(
                                        width: 8,
                                        height: 8,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF16A34A),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Active Orders (${activeOrders.length})',
                                        style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.text,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  const Padding(
                                    padding: EdgeInsets.only(left: 16),
                                    child: Text(
                                      'Your order is on the way',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: AppTheme.mutedText,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  ...activeOrders.map(
                                    (order) => Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 14),
                                      child: _ActiveOrderCard(
                                        order: order,
                                        onTap: () => _showOrderDetailsSheet(
                                          context,
                                          order,
                                        ),
                                        onCancel: order.canCancel
                                            ? () => _showCancelOrderDialog(
                                                context,
                                                order,
                                              )
                                            : null,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                ],

                                // ── 2. PAST ORDERS ARCHIVE ─────────────────────
                                if (pastOrders.isNotEmpty &&
                                    (filter == 'All' ||
                                        filter == 'Delivered' ||
                                        filter == 'Cancelled')) ...[
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.history_rounded,
                                        size: 18,
                                        color: AppTheme.text,
                                      ),
                                      const SizedBox(width: 6),
                                      const Expanded(
                                        child: Text(
                                          'Past Orders',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.text,
                                          ),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () {
                                          if (filter != 'All') {
                                            setState(() => filter = 'All');
                                          }
                                        },
                                        style: TextButton.styleFrom(
                                          foregroundColor: AppTheme.primary,
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 4,
                                          ),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'View All',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            SizedBox(width: 3),
                                            Icon(
                                              Icons.arrow_forward_rounded,
                                              size: 15,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  ...pastOrders.asMap().entries.map(
                                    (entry) => Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 14),
                                      child: _PastOrderCard(
                                        order: entry.value,
                                        useCapsuleIcon: entry.key.isEven,
                                        onTap: () => _showOrderDetailsSheet(
                                          context,
                                          entry.value,
                                        ),
                                        onReorder: () => _handleReorder(
                                          context,
                                          entry.value,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrdersHeader(BuildContext context) {
    final isCompact = AppTheme.isCompactWidth(context);
    final hPad = AppTheme.horizontalPadding(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Your Orders',
                    style: TextStyle(
                      fontSize: isCompact ? 21.5 : 25,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.text,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Track, manage and view your orders',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.mutedText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 44,
                  height: 3,
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          MedicalBagIllustration(size: isCompact ? 56 : 74, compact: false),
          const SizedBox(width: 6),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleActionButton(
                icon: Icons.notifications_none_rounded,
                tooltip: 'Order Notifications',
                size: 40,
                iconSize: 20,
                onTap: () => showComingSoonSheet(
                  context,
                  title: 'Live Order Push Notifications',
                  description:
                      'Instant delivery status alerts, rider arrival pings, and refund updates will appear here soon.',
                  icon: Icons.notifications_active_outlined,
                ),
              ),
              const SizedBox(height: 6),
              CircleActionButton(
                icon: Icons.support_agent_rounded,
                tooltip: 'Order Support',
                size: 34,
                iconSize: 17,
                backgroundColor: const Color(0xFFE3F5F8),
                iconColor: AppTheme.primaryDark,
                onTap: () => showCustomerSupportSheet(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showOrdersFilterMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.outlineBorder,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Filter Orders',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.text,
                ),
              ),
              const SizedBox(height: 12),
              for (final option in ['All', 'Active', 'Delivered', 'Cancelled'])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    filter == option
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    color: filter == option
                        ? AppTheme.primary
                        : AppTheme.mutedText,
                  ),
                  title: Text(
                    option,
                    style: TextStyle(
                      fontWeight:
                          filter == option ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  onTap: () {
                    setState(() => filter = option);
                    Navigator.pop(ctx);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ── Active Order Card with 4-Step Compact Stepper & OTP Guard ──
class _ActiveOrderCard extends StatelessWidget {
  final OrderModel order;
  final VoidCallback onTap;
  final VoidCallback? onCancel;

  const _ActiveOrderCard({
    required this.order,
    required this.onTap,
    this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final statusColor = _OrderHistoryState._statusTextColor(order.status);
    final statusBgColor = _OrderHistoryState._statusBgColor(order.status);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: AppTheme.outlineBorder.withValues(alpha: 0.85),
            ),
            boxShadow: AppTheme.softCardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: 3D Bag Tile, Store Name & Status Pill
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 15, 14, 12),
                child: Row(
                  children: [
                    Container(
                      width: AppTheme.isCompactWidth(context) ? 44 : 52,
                      height: AppTheme.isCompactWidth(context) ? 44 : 52,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE5F6F9),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: MedicalBagIllustration(
                          size: AppTheme.isCompactWidth(context) ? 34 : 40,
                          compact: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            order.storeName ?? 'Assigned pharmacy',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: AppTheme.text,
                              letterSpacing: -0.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '#${order.orderId}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.mutedText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: statusBgColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            order.isPaymentPending
                                ? Icons.payment_rounded
                                : Icons.local_shipping_rounded,
                            size: 13,
                            color: statusColor,
                          ),
                          const SizedBox(width: 4),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: AppTheme.isCompactWidth(context)
                                  ? 92
                                  : 120,
                            ),
                            child: Text(
                              order.status.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: statusColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 14,
                            color: statusColor,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 4-Stage Visual Order Timeline Stepper
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
                child: OrderTimelineStepper(
                  status: order.status,
                  isCompact: true,
                ),
              ),

              // Doorstep Delivery OTP (Active orders)
              if (order.deliveryOtp != null &&
                  order.deliveryOtp!.trim().isNotEmpty &&
                  order.status.showDeliveryOtp)
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6F6F9),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.primary.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.key_rounded,
                        size: 16,
                        color: AppTheme.primary,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'Delivery OTP: ',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryDark,
                        ),
                      ),
                      Text(
                        order.deliveryOtp!,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                          color: AppTheme.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ),

              const Divider(height: 1, color: Color(0xFFF1F5F9)),

              // Footer: Total Bill + Pill Actions (wraps safely on narrow/scaled UI)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Total Bill',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.mutedText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            order.formattedTotal,
                            style: const TextStyle(
                              fontSize: 17.5,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.text,
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (onCancel != null)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFDC2626),
                                side: const BorderSide(color: Color(0xFFFCA5A5)),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 9,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(22),
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: onCancel,
                              icon: const Icon(Icons.cancel_outlined, size: 15),
                              label: const Text(
                                'Cancel',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: order.isPaymentPending
                                  ? const Color(0xFFD97706)
                                  : AppTheme.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 15,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(22),
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => order.isPaymentPending
                                      ? PaymentProcessing(
                                          amount:
                                              order.totalPayablePaise / 100.0,
                                          method: order.paymentMethod,
                                          existingOrder: order,
                                        )
                                      : LiveTracking(orderId: order.orderId),
                                ),
                              );
                            },
                            icon: Icon(
                              order.isPaymentPending
                                  ? Icons.payment_rounded
                                  : Icons.moped_rounded,
                              size: 16,
                            ),
                            label: Text(
                              order.isPaymentPending
                                  ? 'Pay / Verify'
                                  : 'Track Order',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ── Past Order Card with 3D Pill Icon, Invoice & Help/Reorder Pills ──
class _PastOrderCard extends StatelessWidget {
  final OrderModel order;
  final bool useCapsuleIcon;
  final VoidCallback onTap;
  final VoidCallback onReorder;

  const _PastOrderCard({
    required this.order,
    required this.useCapsuleIcon,
    required this.onTap,
    required this.onReorder,
  });

  String _formatDate(DateTime dt) {
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final isDelivered = order.status == OrderStatus.DELIVERED;
    final statusColor = _OrderHistoryState._statusTextColor(order.status);
    final statusBgColor = _OrderHistoryState._statusBgColor(order.status);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppTheme.outlineBorder.withValues(alpha: 0.8),
            ),
            boxShadow: AppTheme.softCardShadow,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F7FA),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Category3DIcon(
                    kind: useCapsuleIcon
                        ? CategoryVisualKind.antibiotics
                        : CategoryVisualKind.general,
                    size: 30,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                order.storeName ?? 'PharmaCustomer Pharmacy',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14.5,
                                  color: AppTheme.text,
                                  letterSpacing: -0.2,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '#${order.orderId} • ${_formatDate(order.createdAt)}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppTheme.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: statusBgColor,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            order.status.displayTitle,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...order.items.take(2).map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          '• ${item.name} × ${item.quantity}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (order.items.length > 2)
                      Text(
                        '+ ${order.items.length - 2} more items',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.mutedText,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    if (order.rejectionReason != null &&
                        order.rejectionReason!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Reason: ${order.rejectionReason}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.amber.shade900,
                          ),
                        ),
                      ),
                    if (order.cancellationReason != null &&
                        order.cancellationReason!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Reason: ${order.cancellationReason}',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.red.shade700,
                          ),
                        ),
                      ),
                    if (order.hasRefundActivity)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Row(
                          children: [
                            Icon(
                              order.isRefunded
                                  ? Icons.check_circle_rounded
                                  : (order.isRefundFailed
                                      ? Icons.error_rounded
                                      : Icons.schedule_rounded),
                              size: 14,
                              color: order.isRefunded
                                  ? const Color(0xFF16A34A)
                                  : (order.isRefundFailed
                                      ? Colors.red.shade700
                                      : const Color(0xFFB45309)),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                order.isRefunded
                                    ? 'Refund completed${order.merchantRefundId != null ? ' · Ref ${order.merchantRefundId}' : ''}'
                                    : (order.isRefundFailed
                                        ? 'Refund issue — contact support'
                                        : 'Refund in progress'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: order.isRefunded
                                      ? const Color(0xFF16A34A)
                                      : (order.isRefundFailed
                                          ? Colors.red.shade700
                                          : const Color(0xFFB45309)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Text(
                            order.formattedTotal,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.text,
                            ),
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppTheme.text,
                                  side: const BorderSide(
                                    color: Color(0xFFD6E4EA),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 7,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => TaxInvoice(
                                        orderId: order.orderId,
                                        totalPaid:
                                            order.totalPayablePaise / 100.0,
                                        orderDate: order.createdAt,
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.description_outlined,
                                  size: 14,
                                  color: AppTheme.text,
                                ),
                                label: const Text(
                                  'Invoice',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (isDelivered)
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppTheme.primaryDark,
                                    side: const BorderSide(
                                      color: Color(0xFFBCE4EA),
                                    ),
                                    backgroundColor: const Color(0xFFF0FAFC),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 7,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: onReorder,
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 14,
                                  ),
                                  label: const Text(
                                    'Reorder',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                )
                              else
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppTheme.primaryDark,
                                    side: const BorderSide(
                                      color: Color(0xFFBCE4EA),
                                    ),
                                    backgroundColor: const Color(0xFFF0FAFC),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 7,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () => showCustomerSupportSheet(
                                    context,
                                    orderId: order.orderId,
                                  ),
                                  icon: const Icon(
                                    Icons.support_agent_rounded,
                                    size: 14,
                                  ),
                                  label: const Text(
                                    'Help',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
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
    );
  }
}
