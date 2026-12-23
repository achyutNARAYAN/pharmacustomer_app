import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/errors/failures.dart';
import '../../core/models/cart_item.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/customer_support_sheet.dart';
import '../auth/login.dart';
import '../orders/order_history.dart';
import '../orders/providers/orders_provider.dart';
import 'order_placed.dart';
import 'phonepe_checkout_webview.dart';
import 'providers/cart_notifier.dart';

typedef PaymentUrlLauncher = Future<bool> Function(Uri uri);

enum _PaymentPhase {
  creatingOrder,
  initiatingSession,
  awaitingCheckout,
  launchFailed,
  verifyingStatus,
  pendingConfirmation,
  failed,
  refundStatus,
  authRequired,
}

/// Web return destination for PhonePe. The redirect itself is never treated as
/// proof of payment; this page confirms against the authenticated backend.
class PaymentReturnConfirmation extends StatefulWidget {
  const PaymentReturnConfirmation({super.key, required this.orderId});

  final String orderId;

  @override
  State<PaymentReturnConfirmation> createState() =>
      _PaymentReturnConfirmationState();
}

class _PaymentReturnConfirmationState extends State<PaymentReturnConfirmation> {
  PaymentStatusResult? _status;
  bool _checking = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  Future<void> _checkStatus() async {
    if (!mounted) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      for (var i = 0; i < 10; i++) {
        final status = await context
            .read<OrdersProvider>()
            .refreshPaymentStatus(widget.orderId, rethrowAuthFailure: true);
        if (!mounted) return;
        if (status != null) {
          _status = status;
          if (status.isCompleted || status.isFailed || status.isRefunded ||
              status.isRefundFailed) {
            break;
          }
        }
        if (i < 9) await Future<void>.delayed(const Duration(seconds: 3));
      }
    } on AuthFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Could not verify payment. Please check again.';
    }
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final completed = status?.isCompleted == true;
    final failed = status?.isFailed == true;
    final title = completed
        ? 'Order confirmed'
        : failed
        ? 'Payment failed'
        : status?.isRefunded == true
        ? 'Refund completed'
        : status?.isRefundPending == true
        ? 'Refund in progress'
        : 'Confirming your payment';
    return Scaffold(
      appBar: AppBar(title: const Text('Order confirmation')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(completed ? Icons.check_circle : Icons.receipt_long,
                  size: 64, color: completed ? Colors.green : null),
              const SizedBox(height: 16),
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text('Order ${status?.orderCode.isNotEmpty == true ? status!.orderCode : widget.orderId}'),
              if (status?.amountPaise != null && status!.amountPaise > 0)
                Text('₹${(status.amountPaise / 100).toStringAsFixed(2)}'),
              if (_checking) ...[
                const SizedBox(height: 20),
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                const Text('Verifying with PhonePe…'),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center),
              ],
              if (!_checking) ...[
                const SizedBox(height: 20),
                if (!completed && !failed)
                  FilledButton(onPressed: _checkStatus, child: const Text('Check payment status')),
                TextButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(builder: (_) => const OrderHistory()),
                  ),
                  child: const Text('View my orders'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class PaymentProcessing extends StatefulWidget {
  const PaymentProcessing({
    super.key,
    required this.amount,
    this.method = 'UPI',
    this.existingOrder,
    this.autoStart = true,
    this.pollInterval = const Duration(seconds: 3),
    this.maxPollAttempts = 10,
    this.urlLauncher,
  });

  final double amount;
  final String method;
  final OrderModel? existingOrder;
  final bool autoStart;
  final Duration pollInterval;
  final int maxPollAttempts;
  final PaymentUrlLauncher? urlLauncher;

  @override
  State<PaymentProcessing> createState() => _PaymentProcessingState();
}

class _PaymentProcessingState extends State<PaymentProcessing>
    with WidgetsBindingObserver {
  _PaymentPhase _phase = _PaymentPhase.creatingOrder;
  OrderModel? _placedOrder;
  String? _currentIdempotencyKey;
  bool _rotateKeyOnNextInitiate = false;
  PaymentInitiateResult? _activeSession;
  PaymentStatusResult? _latestStatus;
  String? _errorMessage;
  bool _maxAttemptsReached = false;
  bool _orderCreationOutcomeUnknown = false;
  bool _isActionInFlight = false;
  bool _isPolling = false;
  bool _isAwaitingPollInFlight = false;
  bool _sawAppPause = false;
  DateTime? _launchedAt;
  int _pollAttempt = 0;
  int _pollGeneration = 0;
  Timer? _awaitingPollTimer;
  bool _disposed = false;
  bool _didNavigateToOrderPlaced = false;
  bool _isWebViewOpen = false;
  String _activeRedirectUrl = ApiService.defaultPaymentRedirectUrl;

  // Snapshot captured before cart is cleared so OrderPlaced renders full receipt.
  late List<CartItem> _snapshotItems;
  late double _snapshotTotalPaid;
  late int _snapshotTotalCount;
  late double _snapshotItemsTotal;
  late double _snapshotDiscount;
  late double _snapshotDeliveryFee;
  String? _snapshotCouponCode;
  String? _snapshotAllocatedStore;

  bool get _isCod {
    final m = widget.method.toUpperCase();
    return m.contains('COD') || m.contains('CASH');
  }

  Duration get _effectivePollInterval => widget.pollInterval;

  String get _orderKey {
    final o = _placedOrder;
    if (o == null) return '';
    return o.orderCode.isNotEmpty ? o.orderCode : o.id;
  }

  List<String> get _allOrderKeys => [
    if (_placedOrder?.id.isNotEmpty == true) _placedOrder!.id,
    if (_placedOrder?.orderCode.isNotEmpty == true) _placedOrder!.orderCode,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _placedOrder = widget.existingOrder;
    _captureSnapshot();

    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) _startOrResumeFlow();
      });
    }
  }

  void _captureSnapshot() {
    final existing = widget.existingOrder;
    if (existing != null) {
      _snapshotItems = existing.items
          .map(
            (i) => CartItem(
              id: i.medicineId,
              name: i.name,
              pack: i.pack,
              price: i.price,
              quantity: i.quantity,
              requiresPrescription: i.isPrescriptionRequired,
            ),
          )
          .toList();
      _snapshotTotalPaid = existing.totalPayablePaise > 0
          ? existing.totalPayablePaise / 100.0
          : widget.amount;
      _snapshotTotalCount = existing.itemCount > 0
          ? existing.itemCount
          : _snapshotItems.length;
      _snapshotItemsTotal = existing.itemsTotalPaise / 100.0;
      _snapshotDiscount = existing.discountPaise / 100.0;
      _snapshotDeliveryFee = existing.deliveryFeePaise / 100.0;
      _snapshotCouponCode = null;
      _snapshotAllocatedStore = existing.storeName;
      return;
    }

    final cart = context.read<CartNotifier>();
    _snapshotItems = List<CartItem>.from(cart.items);
    _snapshotTotalPaid = widget.amount;
    _snapshotTotalCount = cart.totalCount > 0
        ? cart.totalCount
        : _snapshotItems.length;
    _snapshotItemsTotal = cart.itemsTotalPaise > 0
        ? cart.itemsTotalPaise / 100.0
        : _snapshotItems.fold<double>(0.0, (sum, i) => sum + i.total);
    _snapshotDiscount = cart.discountPaise > 0
        ? cart.discountPaise / 100.0
        : 0.0;
    _snapshotDeliveryFee = cart.deliveryFeePaise / 100.0;
    _snapshotCouponCode = cart.couponCode;
    _snapshotAllocatedStore = cart.allocatedStore;
  }

  @override
  void dispose() {
    _disposed = true;
    _pollGeneration++;
    _awaitingPollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    if (state == AppLifecycleState.paused) {
      if (_phase == _PaymentPhase.awaitingCheckout) {
        _sawAppPause = true;
      }
      return;
    }
    if (state == AppLifecycleState.inactive) return;
    if (state == AppLifecycleState.resumed &&
        _phase == _PaymentPhase.awaitingCheckout &&
        !_isPolling &&
        !_isActionInFlight) {
      final elapsedMs = _launchedAt != null
          ? DateTime.now().difference(_launchedAt!).inMilliseconds
          : 9999;
      if (_sawAppPause || elapsedMs >= 800) {
        _verifyPaymentStatus();
      }
    }
  }

  void _setPhase(_PaymentPhase phase, {String? error, int? pollAttempt}) {
    if (_disposed || !mounted) return;
    if (phase != _PaymentPhase.awaitingCheckout) {
      _awaitingPollTimer?.cancel();
      _awaitingPollTimer = null;
    }
    setState(() {
      _phase = phase;
      _errorMessage = error;
      if (pollAttempt != null) _pollAttempt = pollAttempt;
    });
  }

  Future<void> _startOrResumeFlow() async {
    if (_isActionInFlight || _disposed) return;

    if (ApiService.token == null || ApiService.token!.isEmpty) {
      _setPhase(
        _PaymentPhase.authRequired,
        error: 'Please sign in with your mobile number to place your order.',
      );
      return;
    }

    if (_isCod) {
      await _placeCodOrder();
      return;
    }

    // Resume flow for an existing PAYMENT_PENDING order: sync server state first.
    if (_placedOrder != null) {
      await _syncExistingOrderBeforeInitiate();
      return;
    }

    await _createOrderThenInitiate();
  }

  Future<void> _placeCodOrder() async {
    if (_placedOrder != null) {
      _navigateToOrderPlaced(placed: _placedOrder);
      return;
    }
    if (ApiService.token == null || ApiService.token!.isEmpty) {
      _setPhase(
        _PaymentPhase.authRequired,
        error: 'Please sign in with your mobile number to place your order.',
      );
      return;
    }
    _isActionInFlight = true;
    _setPhase(_PaymentPhase.creatingOrder);
    final cart = context.read<CartNotifier>();
    final ordersProvider = context.read<OrdersProvider>();

    try {
      OrderModel? placed;
      if (ApiService.token != null && ApiService.token!.isNotEmpty) {
        placed = await ordersProvider.placeOrder(
          paymentMethod: 'COD',
          customerNote: cart.orderCustomerNote,
        );
        _placedOrder = placed;
      }
      if (!mounted || _disposed) return;
      await cart.clearAll(clearRemote: false);
      if (!mounted || _disposed) return;
      _navigateToOrderPlaced(placed: placed);
    } catch (e) {
      _isActionInFlight = false;
      _orderCreationOutcomeUnknown = e is NetworkFailure;
      _setPhase(
        _PaymentPhase.failed,
        error: _orderCreationOutcomeUnknown
            ? 'We could not confirm whether your order was created. Check Your Orders before trying again.'
            : e is Failure
            ? e.message
            : 'We could not confirm your order. Please check Orders before retrying.',
      );
    }
  }

  Future<void> _createOrderThenInitiate() async {
    _isActionInFlight = true;
    _setPhase(_PaymentPhase.creatingOrder);
    final cart = context.read<CartNotifier>();
    final ordersProvider = context.read<OrdersProvider>();

    try {
      final order = await ordersProvider.placeOrder(
        paymentMethod: 'ONLINE',
        customerNote: cart.orderCustomerNote,
      );
      if (!mounted || _disposed) return;
      _placedOrder = order;
      // Server cart is now converted into this Order; clear local cart safely.
      await cart.clearAll(clearRemote: false);
    } catch (e) {
      _isActionInFlight = false;
      _orderCreationOutcomeUnknown = e is NetworkFailure;
      _setPhase(
        _PaymentPhase.failed,
        error: _orderCreationOutcomeUnknown
            ? 'We could not confirm whether your order was created. Check Your Orders before trying again.'
            : e is Failure
            ? e.message
            : 'We could not create your order. Please check Orders before retrying.',
      );
      return;
    }

    _isActionInFlight = false;
    await _initiateAndLaunchPayment();
  }

  Future<void> _syncExistingOrderBeforeInitiate() async {
    if (_isActionInFlight || _disposed || _placedOrder == null) return;
    _isActionInFlight = true;
    _setPhase(_PaymentPhase.verifyingStatus, pollAttempt: 1);
    final ordersProvider = context.read<OrdersProvider>();

    try {
      final savedKey = await ordersProvider.getSavedPaymentAttemptKey(
        _orderKey,
      );
      if (savedKey != null && savedKey.isNotEmpty) {
        _currentIdempotencyKey ??= savedKey;
      }

      final status = await ordersProvider.refreshPaymentStatus(
        _orderKey,
        syncOrderDetailsOnPaid: false,
        rethrowAuthFailure: true,
      );
      if (!mounted || _disposed) return;
      _latestStatus = status;

      if (status != null) {
        if (await _handleSettledStatus(status)) {
          _isActionInFlight = false;
          return;
        }
        if (status.isPending) {
          _isActionInFlight = false;
          await _verifyPaymentStatus();
          return;
        }
        if (status.isFailed) {
          await ordersProvider.clearPaymentAttemptKey(_allOrderKeys);
          _currentIdempotencyKey = null;
          _rotateKeyOnNextInitiate = true;
        }
      }
    } on AuthFailure catch (e) {
      _isActionInFlight = false;
      _handleAuthFailure(e);
      return;
    } catch (_) {
      // Proceed to initiate (or replay using saved Idempotency-Key).
    }

    _isActionInFlight = false;
    await _initiateAndLaunchPayment();
  }

  Future<String> _ensureIdempotencyKey(OrdersProvider ordersProvider) async {
    if (!_rotateKeyOnNextInitiate && _currentIdempotencyKey == null) {
      final saved = await ordersProvider.getSavedPaymentAttemptKey(_orderKey);
      if (saved != null && saved.isNotEmpty) {
        _currentIdempotencyKey = saved;
      }
    }
    if (_rotateKeyOnNextInitiate || _currentIdempotencyKey == null) {
      _currentIdempotencyKey = ApiService.createPaymentAttemptKey();
      _rotateKeyOnNextInitiate = false;
    }
    await ordersProvider.savePaymentAttemptKey(
      _orderKey,
      _currentIdempotencyKey!,
    );
    return _currentIdempotencyKey!;
  }

  Future<void> _initiateAndLaunchPayment({
    bool allowConflictAutoRetry = true,
  }) async {
    if (_isActionInFlight || _disposed || _placedOrder == null) return;
    _isActionInFlight = true;
    _setPhase(_PaymentPhase.initiatingSession);
    final ordersProvider = context.read<OrdersProvider>();

    try {
      final idempotencyKey = await _ensureIdempotencyKey(ordersProvider);
      final redirectUrl = ApiService.resolvePaymentRedirectUrl(orderId: _orderKey);
      _activeRedirectUrl = redirectUrl;
      final session = await ordersProvider.initiatePayment(
        orderIdOrCode: _orderKey,
        idempotencyKey: idempotencyKey,
        redirectUrl: redirectUrl,
      );
      if (!mounted || _disposed) return;

      _activeSession = session;
      _isActionInFlight = false;
      await _launchCheckoutUrl(session.paymentUrl);
    } on ConflictFailure catch (e) {
      if (!mounted || _disposed) return;
      await _reconcileAfterInitiateError(
        ordersProvider,
        e.message,
        autoRetryOnFailed: allowConflictAutoRetry,
      );
    } on AuthFailure catch (e) {
      _isActionInFlight = false;
      _handleAuthFailure(e);
    } on ValidationFailure catch (e) {
      _isActionInFlight = false;
      final lower = e.message.toLowerCase();
      if (lower.contains('5') ||
          lower.contains('maximum') ||
          lower.contains('attempt') ||
          lower.contains('cancelled') ||
          lower.contains('cod')) {
        await ordersProvider.clearPaymentAttemptKey(_allOrderKeys);
        _maxAttemptsReached =
            lower.contains('5') ||
            lower.contains('maximum') ||
            lower.contains('attempt');
      }
      _setPhase(_PaymentPhase.failed, error: e.message);
    } on NetworkFailure catch (e) {
      if (!mounted || _disposed) return;
      // 503 or network drop/timeout: check /status/:orderId BEFORE retrying with SAME Idempotency-Key.
      await _reconcileAfterInitiateError(ordersProvider, e.message);
    } catch (e) {
      if (!mounted || _disposed) return;
      await _reconcileAfterInitiateError(ordersProvider, e.toString());
    }
  }

  /// Checks live /payments/status/:orderId after 409/503/network failure before deciding next step.
  Future<void> _reconcileAfterInitiateError(
    OrdersProvider ordersProvider,
    String fallbackMessage, {
    bool autoRetryOnFailed = false,
  }) async {
    try {
      final status = await ordersProvider.refreshPaymentStatus(
        _orderKey,
        syncOrderDetailsOnPaid: false,
        rethrowAuthFailure: true,
      );
      if (!mounted || _disposed) return;
      _latestStatus = status;
      _isActionInFlight = false;

      if (status != null) {
        if (await _handleSettledStatus(status)) return;
        if (status.isPending) {
          await _verifyPaymentStatus();
          return;
        }
        if (status.isFailed) {
          await ordersProvider.clearPaymentAttemptKey(_allOrderKeys);
          _currentIdempotencyKey = null;
          _rotateKeyOnNextInitiate = true;
          if (autoRetryOnFailed) {
            await _initiateAndLaunchPayment(allowConflictAutoRetry: false);
            return;
          }
          _setPhase(
            _PaymentPhase.failed,
            error: 'Payment attempt failed. Tap Retry Payment to try again.',
          );
          return;
        }
      }
      // Keep exact same _currentIdempotencyKey so Retry replays safely.
      _setPhase(_PaymentPhase.failed, error: fallbackMessage);
    } on AuthFailure catch (e) {
      _isActionInFlight = false;
      _handleAuthFailure(e);
    }
  }

  void _handleAuthFailure(AuthFailure e) {
    if (e.statusCode == 403) {
      _maxAttemptsReached = true;
      _setPhase(_PaymentPhase.failed, error: e.message);
      return;
    }
    _setPhase(
      _PaymentPhase.authRequired,
      error: e.message.isNotEmpty
          ? e.message
          : 'Your session expired. Please sign in again to complete payment.',
    );
  }

  Future<void> _launchCheckoutUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      _setPhase(
        _PaymentPhase.launchFailed,
        error: 'Received an invalid PhonePe checkout URL.',
      );
      return;
    }

    _sawAppPause = false;
    _launchedAt = DateTime.now();
    _setPhase(_PaymentPhase.awaitingCheckout);
    _startAwaitingCheckoutPoll();

    if (!kIsWeb && widget.urlLauncher == null) {
      _isWebViewOpen = true;
      try {
        await Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => PhonePeCheckoutWebView(
              paymentUrl: rawUrl,
              redirectUrl: _activeRedirectUrl,
              orderCode: _orderKey,
            ),
          ),
        );
      } finally {
        _isWebViewOpen = false;
      }
      if (!mounted || _disposed || _didNavigateToOrderPlaced) return;
      if (_phase == _PaymentPhase.awaitingCheckout &&
          !_isPolling &&
          !_isActionInFlight) {
        await _verifyPaymentStatus();
      }
      return;
    }

    try {
      final launcher =
          widget.urlLauncher ??
          (u) => launchUrl(
            u,
            mode: kIsWeb
                ? LaunchMode.externalApplication
                : LaunchMode.inAppBrowserView,
          );
      final launched = await launcher(uri);
      if (!mounted || _disposed) return;
      if (!launched) {
        _setPhase(
          _PaymentPhase.launchFailed,
          error: 'Could not open PhonePe checkout in your browser.',
        );
      }
    } catch (_) {
      if (!mounted || _disposed) return;
      _setPhase(
        _PaymentPhase.launchFailed,
        error: 'Could not open PhonePe checkout in your browser.',
      );
    }
  }

  /// Polls /payments/status/:orderId while PhonePe checkout is open so settlement
  /// closes the in-app browser and navigates to OrderPlaced automatically.
  void _startAwaitingCheckoutPoll() {
    _awaitingPollTimer?.cancel();
    var checks = 0;
    const maxAwaitingChecks = 100;
    _awaitingPollTimer = Timer.periodic(_effectivePollInterval, (timer) async {
      checks++;
      if (_disposed ||
          !mounted ||
          _phase != _PaymentPhase.awaitingCheckout ||
          _isPolling ||
          checks > maxAwaitingChecks) {
        timer.cancel();
        if (identical(_awaitingPollTimer, timer)) {
          _awaitingPollTimer = null;
        }
        return;
      }
      await _checkAwaitingCheckoutStatus(timer);
    });
  }

  Future<void> _checkAwaitingCheckoutStatus([Timer? timer]) async {
    if (_disposed ||
        !mounted ||
        _phase != _PaymentPhase.awaitingCheckout ||
        _isPolling ||
        _isAwaitingPollInFlight) {
      return;
    }
    _isAwaitingPollInFlight = true;
    try {
      final status = await context.read<OrdersProvider>().refreshPaymentStatus(
        _orderKey,
      );
      if (!mounted || _disposed || _phase != _PaymentPhase.awaitingCheckout) {
        timer?.cancel();
        return;
      }
      if (status != null && (status.isCompleted || status.isFailed)) {
        _awaitingPollTimer?.cancel();
        _awaitingPollTimer = null;
        _latestStatus = status;
        if (_isWebViewOpen && mounted && Navigator.of(context).canPop()) {
          _isWebViewOpen = false;
          Navigator.of(context).pop(true);
        }
        await _handleSettledStatus(status);
        if (!kIsWeb && widget.urlLauncher == null) {
          try {
            await closeInAppWebView();
          } catch (_) {}
        }
      }
    } finally {
      _isAwaitingPollInFlight = false;
    }
  }

  Future<void> _verifyPaymentStatus() async {
    if (_isPolling || _disposed || _placedOrder == null) return;
    _isPolling = true;
    _awaitingPollTimer?.cancel();
    _awaitingPollTimer = null;
    final gen = ++_pollGeneration;
    final ordersProvider = context.read<OrdersProvider>();

    try {
      for (var i = 0; i < widget.maxPollAttempts; i++) {
        if (_disposed || !mounted || gen != _pollGeneration) return;
        _setPhase(_PaymentPhase.verifyingStatus, pollAttempt: i + 1);

        PaymentStatusResult? status;
        try {
          status = await ordersProvider.refreshPaymentStatus(
            _orderKey,
            syncOrderDetailsOnPaid: false,
            rethrowAuthFailure: true,
          );
        } on AuthFailure catch (e) {
          _isPolling = false;
          _handleAuthFailure(e);
          return;
        }

        if (_disposed || !mounted || gen != _pollGeneration) return;
        if (status != null) {
          _latestStatus = status;
          if (await _handleSettledStatus(status)) {
            _isPolling = false;
            return;
          }
        }

        if (i < widget.maxPollAttempts - 1) {
          await Future<void>.delayed(_effectivePollInterval);
        }
      }

      if (_disposed || !mounted || gen != _pollGeneration) return;
      _isPolling = false;
      _setPhase(_PaymentPhase.pendingConfirmation);
    } finally {
      if (gen == _pollGeneration) {
        _isPolling = false;
      }
    }
  }

  /// Handles terminal or settled statuses. Returns true if polling/flow should stop.
  Future<bool> _handleSettledStatus(PaymentStatusResult status) async {
    final ordersProvider = context.read<OrdersProvider>();
    if (status.isCompleted) {
      if (!mounted || _disposed) return true;
      // Local idempotency-key cleanup must never hold up a confirmed order.
      unawaited(
        ordersProvider.clearPaymentAttemptKey(_allOrderKeys).catchError((_) {}),
      );
      final latestOrder = ordersProvider.orders
          .where(
            (o) =>
                o.id == _placedOrder?.id ||
                (o.orderCode.isNotEmpty &&
                    o.orderCode == _placedOrder?.orderCode),
          )
          .firstOrNull;
      _navigateToOrderPlaced(
        placed: latestOrder ?? _placedOrder,
        paymentStatus: status,
      );
      return true;
    }

    if (status.isFailed) {
      await ordersProvider.clearPaymentAttemptKey(_allOrderKeys);
      _currentIdempotencyKey = null;
      _rotateKeyOnNextInitiate = true;
      _activeSession = null;
      _setPhase(
        _PaymentPhase.failed,
        error:
            'Payment failed or was cancelled. Tap Retry Payment to try again.',
      );
      return true;
    }

    if (status.isRefundPending || status.isRefunded || status.isRefundFailed) {
      await ordersProvider.clearPaymentAttemptKey(_allOrderKeys);
      _setPhase(_PaymentPhase.refundStatus);
      return true;
    }

    return false;
  }

  void _navigateToOrderPlaced({
    OrderModel? placed,
    PaymentStatusResult? paymentStatus,
  }) {
    if (!mounted || _disposed || _didNavigateToOrderPlaced) return;
    _didNavigateToOrderPlaced = true;
    final resolvedOrderId = placed?.orderCode.isNotEmpty == true
        ? placed!.orderCode
        : (paymentStatus?.orderCode.isNotEmpty == true
              ? paymentStatus!.orderCode
              : placed?.id);
    final totalPaid = placed != null && placed.totalPayablePaise > 0
        ? placed.totalPayablePaise / 100.0
        : (paymentStatus != null && paymentStatus.amountPaise > 0
              ? paymentStatus.amountPaise / 100.0
              : _snapshotTotalPaid);

    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(
        builder: (_) => OrderPlaced(
          orderId: resolvedOrderId,
          orderedItems: _snapshotItems,
          totalPaid: totalPaid,
          totalCount: _snapshotTotalCount,
          itemsTotal: _snapshotItemsTotal,
          discount: _snapshotDiscount,
          deliveryFee: _snapshotDeliveryFee,
          couponCode: _snapshotCouponCode,
          allocatedStore: placed?.storeName ?? _snapshotAllocatedStore,
          paymentMethod: widget.method,
          deliveryOtp: placed?.deliveryOtp,
          transactionRef:
              paymentStatus?.instrument?.displayLabel ??
              paymentStatus?.merchantTransactionId,
        ),
      ),
    );
  }

  Future<void> _reopenOrReplayCheckout() async {
    if (_activeSession != null && _activeSession!.paymentUrl.isNotEmpty) {
      await _launchCheckoutUrl(_activeSession!.paymentUrl);
      return;
    }
    if (_placedOrder != null) {
      await _initiateAndLaunchPayment();
    }
  }

  Future<void> _onRetryPressed() async {
    if (_orderCreationOutcomeUnknown) {
      _goToOrders();
      return;
    }
    if (_placedOrder == null) {
      await _startOrResumeFlow();
      return;
    }
    await _initiateAndLaunchPayment();
  }

  void _goToOrders() {
    if (widget.existingOrder != null) {
      Navigator.pop(context);
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const OrderHistory()),
      (route) => route.isFirst,
    );
  }

  Future<void> _handleBackNavigation() async {
    if (_placedOrder == null || _phase == _PaymentPhase.authRequired) {
      if (mounted) Navigator.pop(context);
      return;
    }
    if (widget.existingOrder != null) {
      if (mounted) Navigator.pop(context);
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Leave Payment Screen?'),
        content: Text(
          'Order #$_orderKey is saved in Your Orders. You can complete or verify payment anytime from Orders.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Go to Orders'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) {
      _goToOrders();
    }
  }

  @override
  Widget build(BuildContext context) {
    final canPopDirectly =
        _placedOrder == null ||
        _phase == _PaymentPhase.authRequired ||
        widget.existingOrder != null;

    return PopScope(
      canPop: canPopDirectly,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _handleBackNavigation();
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.background,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '✚  pharmaCustomer',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                    ),
                    if (_orderKey.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.outlineBorder),
                          ),
                          child: Text(
                            '#$_orderKey',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryDark,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                    child: _buildCenterContent(),
                  ),
                ),
              ),
              _buildFooterCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCenterContent() {
    switch (_phase) {
      case _PaymentPhase.creatingOrder:
        return _spinnerBlock(
          title: _isCod
              ? 'Securing Payment &\nConfirming Order…'
              : 'Creating Your Order…',
          subtitle: 'Reserving stock and preparing secure PhonePe checkout.',
        );

      case _PaymentPhase.initiatingSession:
        return _spinnerBlock(
          title: 'Connecting to PhonePe…',
          subtitle: 'Opening a verified payment session for your order.',
        );

      case _PaymentPhase.awaitingCheckout:
        return Column(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: AppTheme.surfaceLow,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.open_in_browser_rounded,
                color: AppTheme.primary,
                size: 36,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'Complete Payment in PhonePe',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text(
              'Finish payment in your browser or UPI app, then return here. We will verify your payment automatically.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _verifyPaymentStatus,
                icon: const Icon(Icons.verified_outlined),
                label: const Text('I\'ve Paid · Verify Status'),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _reopenOrReplayCheckout,
                icon: const Icon(Icons.launch_rounded),
                label: const Text('Reopen PhonePe Checkout'),
              ),
            ),
          ],
        );

      case _PaymentPhase.launchFailed:
        return Column(
          children: [
            _statusBadge(
              Icons.launch_rounded,
              Colors.amber.shade800,
              Colors.amber.shade50,
            ),
            const SizedBox(height: 18),
            const Text(
              'Could Not Open Checkout',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Text(
              _errorMessage ?? 'Unable to open PhonePe checkout automatically.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _reopenOrReplayCheckout,
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('Try Opening PhonePe Again'),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (_activeSession != null &&
                    _activeSession!.paymentUrl.isNotEmpty)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(
                          ClipboardData(text: _activeSession!.paymentUrl),
                        );
                        AppToast.info(
                          context,
                          'Payment link copied to clipboard',
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy Link'),
                    ),
                  ),
                if (_activeSession != null &&
                    _activeSession!.paymentUrl.isNotEmpty)
                  const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _verifyPaymentStatus,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Check Status'),
                  ),
                ),
              ],
            ),
          ],
        );

      case _PaymentPhase.verifyingStatus:
        return _spinnerBlock(
          title: 'Verifying Payment…',
          subtitle:
              'Confirming settlement with PhonePe (attempt $_pollAttempt/${widget.maxPollAttempts}). Please wait.',
        );

      case _PaymentPhase.pendingConfirmation:
        return Column(
          children: [
            _statusBadge(
              Icons.hourglass_top_rounded,
              const Color(0xFFB45309),
              const Color(0xFFFEF3C7),
            ),
            const SizedBox(height: 18),
            const Text(
              'Confirming Payment…',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            const Text(
              'PhonePe has not confirmed settlement yet. If money was debited, tap Check Payment Status or view updates in Orders.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _verifyPaymentStatus,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Check Payment Status'),
              ),
            ),
            const SizedBox(height: 10),
            if (_activeSession != null || _currentIdempotencyKey != null) ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _reopenOrReplayCheckout,
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('Reopen PhonePe Checkout'),
                ),
              ),
              const SizedBox(height: 10),
            ],
            TextButton(
              onPressed: _goToOrders,
              child: const Text('Go to Orders'),
            ),
          ],
        );

      case _PaymentPhase.failed:
        return Column(
          children: [
            _statusBadge(
              Icons.error_outline_rounded,
              Colors.red.shade700,
              Colors.red.shade50,
            ),
            const SizedBox(height: 18),
            Text(
              _placedOrder == null
                  ? 'We couldn’t place your order'
                  : 'Payment Failed',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
                color: Colors.red,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _errorMessage ??
                  'Your payment was not completed. Please retry to continue.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            if (!_maxAttemptsReached && !_orderCreationOutcomeUnknown) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _onRetryPressed,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(
                    _placedOrder == null ? 'Retry Order' : 'Retry Payment',
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_placedOrder == null && !_orderCreationOutcomeUnknown)
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Back to Review'),
                  )
                else ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _goToOrders,
                      child: const Text('View Orders'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          Navigator.popUntil(context, (route) => route.isFirst),
                      child: const Text('Back to Home'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        );

      case _PaymentPhase.refundStatus:
        final status = _latestStatus;
        final isRefunded = status?.isRefunded == true;
        final isRefundFailed = status?.isRefundFailed == true;
        final badgeColor = isRefunded
            ? AppTheme.successText
            : (isRefundFailed ? AppTheme.error : AppTheme.warningText);
        final badgeBg = isRefunded
            ? AppTheme.successBg
            : (isRefundFailed ? AppTheme.errorBg : AppTheme.warningBg);
        final title = isRefunded
            ? 'Refund Completed'
            : (isRefundFailed
                  ? 'Refund Issue — Contact Support'
                  : 'Refund in Progress');
        final detail = isRefunded
            ? 'Amount ${status!.formattedRefundAmount} refunded'
                  '${status.refund?.merchantRefundId != null ? ' (Ref: ${status.refund!.merchantRefundId})' : ''}.'
            : (isRefundFailed
                  ? 'We hit an issue processing this refund. Please contact support with Order #$_orderKey.'
                  : 'Your refund is being processed by PhonePe. Check again shortly.');

        return Column(
          children: [
            _statusBadge(
              isRefunded
                  ? Icons.check_circle_rounded
                  : (isRefundFailed
                        ? Icons.support_agent_rounded
                        : Icons.currency_rupee_rounded),
              badgeColor,
              badgeBg,
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
                color: badgeColor,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            if (status?.isRefundPending == true)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _verifyPaymentStatus,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Refresh Refund Status'),
                ),
              )
            else if (isRefundFailed)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () =>
                      showCustomerSupportSheet(context, orderId: _orderKey),
                  icon: const Icon(Icons.support_agent_rounded),
                  label: const Text('Contact Support'),
                ),
              ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _goToOrders,
                child: const Text('Back to Orders'),
              ),
            ),
          ],
        );

      case _PaymentPhase.authRequired:
        return Column(
          children: [
            _statusBadge(
              Icons.lock_outline_rounded,
              AppTheme.warningText,
              AppTheme.warningBg,
            ),
            const SizedBox(height: 18),
            const Text(
              'Sign In Required',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Text(
              _errorMessage ??
                  'Please sign in with your mobile number to place your order.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute<void>(builder: (_) => const Login()),
                ),
                child: const Text('Sign In'),
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Back to Review'),
            ),
          ],
        );
    }
  }

  Widget _spinnerBlock({required String title, required String subtitle}) {
    return Column(
      children: [
        const CircularProgressIndicator(strokeWidth: 3),
        const SizedBox(height: 26),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.textSecondary, height: 1.4),
        ),
      ],
    );
  }

  Widget _statusBadge(IconData icon, Color color, Color bg) {
    return Container(
      width: 68,
      height: 68,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: Icon(icon, color: color, size: 36),
    );
  }

  Widget _buildFooterCard() {
    final displayPaise = _placedOrder?.totalPayablePaise;
    final displayAmount = displayPaise != null && displayPaise > 0
        ? (displayPaise / 100.0)
        : widget.amount;

    return Container(
      margin: const EdgeInsets.all(20),
      padding: const EdgeInsets.all(18),
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.outlineBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'MERCHANT ENTITY',
            style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
          ),
          const Text(
            'pharmaCustomer Health Technologies Ltd.',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Order total · ₹${displayAmount.toStringAsFixed(2)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppTheme.primaryDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (!_isCod) ...[
                const SizedBox(width: 8),
                const Text(
                  'PhonePe v2 Secure',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.mutedText,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
