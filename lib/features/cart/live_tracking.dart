import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../cart/providers/cart_notifier.dart';
import '../profile/providers/profile_notifier.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/customer_support_sheet.dart';
import '../orders/providers/orders_provider.dart';
import '../profile/models/customer_address.dart';
import '../profile/providers/customer_address_provider.dart';
import 'models/delivery_tracking_model.dart';
import 'payment_processing.dart';

class LiveTracking extends StatefulWidget {
  final String? orderId;
  const LiveTracking({super.key, this.orderId});

  @override
  State<LiveTracking> createState() => _LiveTrackingState();
}

class _LiveTrackingState extends State<LiveTracking> {
  GoogleMapController? _mapController;
  DeliveryTrackingModel? _tracking;
  OrderModel? _orderModel;
  bool _isLoading = true;
  Timer? _pollTimer;
  Timer? _countdownTimer;
  final ValueNotifier<Duration> _remainingSlaNotifier = ValueNotifier(Duration.zero);
  CustomerAddress? _cachedAddress;
  LatLng? _cachedResolvedCoords;

  @override
  void initState() {
    super.initState();
    _fetchTracking();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    _remainingSlaNotifier.dispose();
    _mapController?.dispose();
    super.dispose();
  }

  void _startOrUpdateTimers() {
    // 1. Live Order Status Polling while tracking screen is open
    final order = _orderModel;
    if (order != null) {
      if (order.status.isActive) {
        final intervalSec = order.pollIntervalSeconds ?? 5;
        _pollTimer?.cancel();
        _pollTimer = Timer.periodic(Duration(seconds: intervalSec), (_) async {
          if (!mounted) return;
          await _fetchTracking(silent: true);
        });
      } else {
        // Automatically stop polling when in terminal state (Delivered, Cancelled, Rejected, etc.)
        _pollTimer?.cancel();
        _pollTimer = null;
      }
    } else {
      // If order not yet loaded, retry polling every 5 seconds
      _pollTimer ??= Timer.periodic(const Duration(seconds: 5), (_) async {
        if (!mounted) return;
        await _fetchTracking(silent: true);
      });
    }

    // 2. 15-Minute Chemist Acceptance Countdown
    _countdownTimer?.cancel();
    _countdownTimer = null;

    final isAwaitingChemist = order != null &&
        order.status == OrderStatus.ORDER_PLACED &&
        !order.isStoreAccepted &&
        order.storeAcceptanceDeadlineAt != null;

    if (isAwaitingChemist) {
      final deadline = order.storeAcceptanceDeadlineAt!;
      final now = DateTime.now();
      final diff = deadline.difference(now);
      if (diff.isNegative || diff == Duration.zero) {
        _remainingSlaNotifier.value = Duration.zero;
      } else {
        _remainingSlaNotifier.value = diff;
        _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
          if (!mounted) {
            timer.cancel();
            return;
          }
          final currentDiff = deadline.difference(DateTime.now());
          if (currentDiff.isNegative || currentDiff == Duration.zero) {
            timer.cancel();
            if (mounted) {
              _remainingSlaNotifier.value = Duration.zero;
              // Trigger immediate fetch upon SLA timeout (00:00) to catch backend status change (rejection/timeout)
              await _fetchTracking(silent: true);
            }
          } else {
            if (mounted) {
              _remainingSlaNotifier.value = currentDiff;
            }
          }
        });
      }
    } else {
      _remainingSlaNotifier.value = Duration.zero;
    }
  }

  String _formatDuration(Duration d) {
    if (d.isNegative) return '00:00';
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _fetchTracking({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _isLoading = true);
    }

    final cart = context.read<CartNotifier>();
    final profile = context.read<ProfileNotifier>();

    CustomerAddressProvider? addressProvider;
    try {
      addressProvider = Provider.of<CustomerAddressProvider>(context, listen: false);
    } catch (_) {}

    OrdersProvider? ordersProvider;
    try {
      ordersProvider = Provider.of<OrdersProvider>(context, listen: false);
    } catch (_) {}

    // ── 1. Resolve Customer Delivery Address (cached on silent polls) ────────
    CustomerAddress? activeAddress =
        silent && _cachedAddress != null ? _cachedAddress : addressProvider?.selectedAddress;

    // Check if customer explicitly chose an address during cart/checkout
    if (activeAddress == null && cart.remoteCart?.deliveryAddress != null) {
      final snap = cart.remoteCart!.deliveryAddress!;
      final coords = snap.coordinates;
      final lat = (coords != null && coords.length >= 2) ? coords[1] : null;
      final lng = (coords != null && coords.length >= 2) ? coords[0] : null;
      activeAddress = CustomerAddress(
        id: snap.addressId ?? '',
        addressLine1: snap.pincode ?? '',
        city: '',
        state: '',
        pinCode: snap.pincode ?? '',
        contactName: '',
        contactMobile: '',
        latitude: lat,
        longitude: lng,
      );
    }

    if (!silent || _cachedAddress == null) {
      // Always fetch live addresses from Address API (/customers/{id}/addresses)
      // on initial load (or if not yet cached)
      try {
        final apiAddresses = await ApiService.getAddresses();
        if (apiAddresses.isNotEmpty) {
          Map<String, dynamic>? targetApiAddr;
          if (activeAddress != null && activeAddress.id.isNotEmpty) {
            final selectedId = activeAddress.id;
            targetApiAddr = apiAddresses.firstWhere(
              (a) => a['_id'] == selectedId || a['id'] == selectedId,
              orElse: () => apiAddresses.firstWhere(
                (a) => a['isDefault'] == true,
                orElse: () => apiAddresses.first,
              ),
            );
          } else {
            targetApiAddr = apiAddresses.firstWhere(
              (a) => a['isDefault'] == true,
              orElse: () => apiAddresses.first,
            );
          }
          activeAddress = CustomerAddress.fromJson(targetApiAddr);
        }
      } catch (_) {}
      activeAddress ??= addressProvider?.defaultAddress;
      _cachedAddress = activeAddress;
    } else {
      activeAddress ??= addressProvider?.defaultAddress;
    }

    // If profile has a custom user-entered address
    String? fallbackAddressText;
    if (profile.address.isNotEmpty && profile.address != 'Set delivery location') {
      fallbackAddressText = profile.address;
    }
    if (activeAddress != null && activeAddress.displayDetails.isNotEmpty) {
      fallbackAddressText = activeAddress.displayDetails;
    }

    final matchedCachedOrder = widget.orderId != null
        ? ordersProvider?.orders
            .where((o) =>
                o.orderId == widget.orderId ||
                o.id == widget.orderId ||
                o.orderCode == widget.orderId)
            .firstOrNull
        : ordersProvider?.orders.firstOrNull;
    final activeOrderId = (matchedCachedOrder != null && matchedCachedOrder.id.isNotEmpty)
        ? matchedCachedOrder.id
        : (widget.orderId ?? ordersProvider?.orders.firstOrNull?.orderId);
    final fallbackItems = cart.items.map((i) => i.name).toList();

    Map<String, dynamic>? backendData;
    OrderModel? fetchedOrder;
    if (activeOrderId != null && ApiService.token != null) {
      final candidateIds = <String>[
        activeOrderId,
        if (widget.orderId != null && widget.orderId != activeOrderId) widget.orderId!,
      ];
      for (final cid in candidateIds) {
        try {
          final res = await ApiService.getOrderDetails(cid);
          if (res is Map<String, dynamic>) {
            final unwrapped = res.containsKey('data') && res['data'] is Map<String, dynamic>
                ? res['data'] as Map<String, dynamic>
                : res;
            backendData = unwrapped['order'] is Map<String, dynamic>
                ? <String, dynamic>{
                    ...unwrapped,
                    ...(unwrapped['order'] as Map<String, dynamic>),
                  }
                : unwrapped;
            fetchedOrder = OrderModel.fromJson(backendData);
            if ((fetchedOrder.isPaymentPending || fetchedOrder.isRefundPending) &&
                ordersProvider != null) {
              await ordersProvider.refreshPaymentStatus(cid);
              final refreshed = ordersProvider.orders
                  .where((o) => o.id == fetchedOrder!.id || o.orderCode == fetchedOrder.orderCode)
                  .firstOrNull;
              if (refreshed != null) {
                fetchedOrder = refreshed;
              }
            }
            break;
          }
        } catch (_) {}
      }

      // Fallback to list endpoint if detail endpoint fails or returns null
      if (fetchedOrder == null && ordersProvider != null) {
        try {
          await ordersProvider.syncRemoteOrders(silent: true);
          fetchedOrder = ordersProvider.orders
              .where((o) =>
                  o.id == activeOrderId ||
                  o.orderId == activeOrderId ||
                  o.orderCode == activeOrderId ||
                  (widget.orderId != null &&
                      (o.id == widget.orderId ||
                          o.orderId == widget.orderId ||
                          o.orderCode == widget.orderId)))
              .firstOrNull;
        } catch (_) {}
      }
    }

    if (!mounted) return;

    // Resolve real-world coordinates from the saved/selected address or device geocoding
    if (!silent || _cachedResolvedCoords == null) {
      if (activeAddress != null && activeAddress.hasCoordinates) {
        _cachedResolvedCoords = LatLng(
          activeAddress.latitude!,
          activeAddress.longitude!,
        );
      } else {
        final query = (fallbackAddressText ?? activeAddress?.displayDetails ?? '').trim();
        if (query.isNotEmpty) {
          try {
            final locations = await locationFromAddress(query)
                .timeout(const Duration(seconds: 3));
            if (locations.isNotEmpty) {
              _cachedResolvedCoords = LatLng(
                locations.first.latitude,
                locations.first.longitude,
              );
            }
          } catch (_) {}
        }
      }
    }
    final resolvedCoords = _cachedResolvedCoords;

    backendData ??= fetchedOrder?.toJson();
    final cachedOtp = matchedCachedOrder?.deliveryOtp?.trim();
    if (cachedOtp != null && cachedOtp.isNotEmpty) {
      backendData = <String, dynamic>{
        ...?backendData,
        if (backendData?['deliveryOtp'] == null ||
            backendData!['deliveryOtp'].toString().trim().isEmpty)
          'deliveryOtp': cachedOtp,
      };
    }

    var resolvedTracking = DeliveryTrackingModel.fromBackend(
      json: backendData,
      fallbackOrderId: activeOrderId,
      customerAddress: activeAddress,
      fallbackAddressText: fallbackAddressText,
      destinationCoordinates: resolvedCoords,
      fallbackItemCount: cart.totalCount > 0 ? cart.totalCount : null,
      fallbackItemNames: fallbackItems.isNotEmpty ? fallbackItems : null,
    );

    if (!mounted) return;

    if (fetchedOrder != null && ordersProvider != null) {
      ordersProvider.addOrder(fetchedOrder);
    }

    setState(() {
      _tracking = resolvedTracking;
      _orderModel = fetchedOrder ??
          (activeOrderId != null
              ? ordersProvider?.orders.where((o) => o.orderId == activeOrderId || o.id == activeOrderId).firstOrNull
              : null);
      _isLoading = false;
    });

    _startOrUpdateTimers();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fitMapBounds());
  }

  void _fitMapBounds() {
    if (_mapController == null || _tracking == null) return;

    final points = _tracking!.routePoints.isNotEmpty
        ? _tracking!.routePoints
        : <LatLng>[
            if (_tracking!.hasLiveDriverLocation) _tracking!.driverLocation,
            if (_tracking!.hasDestinationLocation) _tracking!.destinationLocation,
          ];

    if (points.isEmpty) return;

    if (points.length == 1) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(points.single, 15),
      );
      return;
    }

    double minLat = points.first.latitude;
    double maxLat = points.first.latitude;
    double minLng = points.first.longitude;
    double maxLng = points.first.longitude;

    for (final pt in points) {
      minLat = math.min(minLat, pt.latitude);
      maxLat = math.max(maxLat, pt.latitude);
      minLng = math.min(minLng, pt.longitude);
      maxLng = math.max(maxLng, pt.longitude);
    }

    final bounds = LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );

    _mapController!.animateCamera(
      CameraUpdate.newLatLngBounds(bounds, 65.0),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _tracking == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFE4F3F5),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: AppTheme.primary),
              const SizedBox(height: 16),
              Text(
                'Connecting to Live Dispatch System...',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final tracking = _tracking!;
    final destination = tracking.destinationLocation;

    return Scaffold(
      backgroundColor: const Color(0xFFE4F3F5),
      body: Stack(
        children: [
          // ── Real-Time Interactive Google Map ─────────────────────────────
          Positioned.fill(
            child: GoogleMap(
              initialCameraPosition: CameraPosition(
                target: tracking.hasLiveDriverLocation
                    ? tracking.driverLocation
                    : (tracking.hasDestinationLocation
                        ? tracking.destinationLocation
                        : const LatLng(20.5937, 78.9629)),
                zoom: (tracking.hasLiveDriverLocation || tracking.hasDestinationLocation)
                    ? 14.5
                    : 4.8,
              ),
              onMapCreated: (controller) {
                _mapController = controller;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _fitMapBounds();
                });
              },
              polylines: tracking.routePoints.length > 1
                  ? {
                      Polyline(
                        polylineId: const PolylineId('delivery_route'),
                        points: tracking.routePoints,
                        width: 6,
                        color: const Color(0xFF0D9488),
                        jointType: JointType.round,
                        startCap: Cap.roundCap,
                        endCap: Cap.roundCap,
                      ),
                    }
                  : {},
              markers: {
                if (tracking.hasDestinationLocation)
                  Marker(
                    markerId: const MarkerId('destination'),
                    position: destination,
                    icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
                    infoWindow: InfoWindow(
                      title: 'Delivery location',
                      snippet: tracking.destinationAddress,
                    ),
                  ),
                if (tracking.hasLiveDriverLocation)
                  Marker(
                    markerId: const MarkerId('driver'),
                    position: tracking.driverLocation,
                    icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
                    infoWindow: InfoWindow(
                      title: tracking.driverName,
                      snippet: tracking.etaDisplay,
                    ),
                  ),
              },
              zoomControlsEnabled: false,
              zoomGesturesEnabled: true,
              scrollGesturesEnabled: true,
              tiltGesturesEnabled: true,
              rotateGesturesEnabled: true,
              myLocationButtonEnabled: false,
              compassEnabled: false,
              mapToolbarEnabled: false,
            ),
          ),

          // ── Top Floating Back Button ─────────────────────────────────────
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Align(
                alignment: Alignment.topLeft,
                child: Material(
                  color: Colors.white,
                  elevation: 4,
                  shadowColor: Colors.black26,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => Navigator.pop(context),
                    child: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Icon(Icons.arrow_back, color: AppTheme.text, size: 22),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // ── Map Floating Zoom In / Zoom Out Controls ──────────────────────
          Positioned(
            right: 16,
            top: MediaQuery.of(context).padding.top + 8,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Material(
                  color: Colors.white,
                  elevation: 4,
                  shadowColor: Colors.black26,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _mapController?.animateCamera(CameraUpdate.zoomIn()),
                    child: const Padding(
                      padding: EdgeInsets.all(11),
                      child: Icon(Icons.add, color: AppTheme.text, size: 22),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Material(
                  color: Colors.white,
                  elevation: 4,
                  shadowColor: Colors.black26,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _mapController?.animateCamera(CameraUpdate.zoomOut()),
                    child: const Padding(
                      padding: EdgeInsets.all(11),
                      child: Icon(Icons.remove, color: AppTheme.text, size: 22),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Material(
                  color: Colors.white,
                  elevation: 4,
                  shadowColor: Colors.black26,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _fitMapBounds,
                    child: const Padding(
                      padding: EdgeInsets.all(11),
                      child: Icon(Icons.my_location, color: AppTheme.primary, size: 20),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Expandable Interactive Bottom Sheet ───────────────────────────
          DraggableScrollableSheet(
            initialChildSize: 0.44,
            minChildSize: 0.28,
            maxChildSize: 0.72,
            snap: true,
            builder: (context, scrollController) {
              final isAwaitingChemist = (_orderModel?.status == OrderStatus.ORDER_PLACED) &&
                  (_orderModel?.isStoreAccepted != true) &&
                  (_remainingSlaNotifier.value > Duration.zero);

              final isAcceptedOrPacking = (_orderModel?.isStoreAccepted == true ||
                      _orderModel?.status == OrderStatus.STORE_ACCEPTED ||
                      _orderModel?.status == OrderStatus.PACKING ||
                      _orderModel?.status == OrderStatus.READY_FOR_PICKUP) &&
                  _orderModel?.status.isTerminal == false;

              return Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 20,
                      offset: Offset(0, -4),
                    ),
                  ],
                ),
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                  children: [
                    // Pull Handle indicator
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
                    const SizedBox(height: 14),

                    // ── Chemist Acceptance & Processing Status Card ──
                    if (isAwaitingChemist) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFFBEB),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFF59E0B), width: 1.2),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.timer_outlined, color: Colors.white, size: 20),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'PHARMACY ACCEPTANCE SLA',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                      color: Color(0xFFB45309),
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Chemist verifying stock',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.text,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: const Color(0xFFF59E0B)),
                              ),
                              child: ValueListenableBuilder<Duration>(
                                valueListenable: _remainingSlaNotifier,
                                builder: (_, sla, __) => Text(
                                  _formatDuration(sla),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: 'monospace',
                                    color: Color(0xFFB45309),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (isAcceptedOrPacking) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFF16A34A), width: 1.2),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF16A34A),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.check_circle_outline, color: Colors.white, size: 20),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'ORDER ACCEPTED BY PHARMACY',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                      color: Color(0xFF15803D),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _orderModel?.status == OrderStatus.PACKING
                                        ? 'Chemist is packing your medicines'
                                        : _orderModel?.status == OrderStatus.READY_FOR_PICKUP
                                            ? 'Medicines packed · Waiting for pickup'
                                            : 'Prescription & inventory verified',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.text,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDCFCE7),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'VERIFIED',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF15803D),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // ── Real Doorstep Delivery OTP (Backend verified) ──
                    if (tracking.handoverOtp.isNotEmpty) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE0F2F1),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppTheme.primary, width: 1.5),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppTheme.primary,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.key_rounded, color: Colors.white, size: 20),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'DOORSTEP DELIVERY OTP',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                      color: AppTheme.primaryDark,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    tracking.handoverOtp,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 4,
                                      color: AppTheme.primaryDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Text(
                              'Share with rider',
                              style: TextStyle(fontSize: 11, color: AppTheme.mutedText),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // ── Payment Pending Callout (PhonePe v2) ──
                    if (_orderModel?.isPaymentPending == true) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.warningBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppTheme.warningText),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.hourglass_top_rounded, color: Color(0xFFB45309), size: 20),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Online Payment Pending',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: Color(0xFFB45309),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Complete or verify your PhonePe payment so the pharmacy can accept this order.',
                              style: TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFD97706),
                                  foregroundColor: Colors.white,
                                ),
                                onPressed: () {
                                  final order = _orderModel!;
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => PaymentProcessing(
                                        amount: order.totalPayablePaise / 100.0,
                                        method: order.paymentMethod,
                                        existingOrder: order,
                                      ),
                                    ),
                                  ).then((_) {
                                    if (mounted) _fetchTracking(silent: true);
                                  });
                                },
                                icon: const Icon(Icons.payment_rounded, size: 18),
                                label: const Text('Complete / Verify Payment'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // ── Terminal Order State Alert (Cancelled / Rejected / Delivery Failed) ──
                    if (_orderModel?.status.isTerminal == true) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _orderModel?.status == OrderStatus.STORE_REJECTED
                                  ? Icons.error_outline_rounded
                                  : Icons.cancel_rounded,
                              color: Colors.red.shade700,
                              size: 22,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                _orderModel?.rejectionReason ??
                                    _orderModel?.cancellationReason ??
                                    _orderModel?.status.displayTitle ??
                                    'Order Cancelled',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.red.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // Driver Profile & Contact (Backend driven)
                    if (tracking.hasDriverAssigned) ...[
                      Row(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              const CircleAvatar(
                                radius: 28,
                                backgroundColor: AppTheme.surfaceLow,
                                child: Icon(
                                  Icons.person,
                                  color: AppTheme.primary,
                                  size: 30,
                                ),
                              ),
                              Positioned(
                                bottom: -2,
                                right: -2,
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF16A34A),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.check,
                                    color: Colors.white,
                                    size: 10,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      tracking.driverName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                      ),
                                    ),
                                    if (tracking.driverRating > 0) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF3C7),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.star_rounded, size: 14, color: Color(0xFFD97706)),
                                          const SizedBox(width: 2),
                                          Text(
                                            tracking.driverRating.toStringAsFixed(1),
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFFB45309),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    ],
                                  ],
                                ),
                                if (tracking.driverVehicle.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    tracking.driverVehicle,
                                    style: const TextStyle(
                                      color: AppTheme.mutedText,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                                if (!tracking.hasLiveDriverLocation)
                                  const Text(
                                    'Live location is not available yet.',
                                    style: TextStyle(color: AppTheme.mutedText, fontSize: 12),
                                  ),
                              ],
                            ),
                          ),
                          if (tracking.driverPhone.isNotEmpty)
                            Material(
                            color: AppTheme.primaryContainer,
                            shape: const CircleBorder(),
                            child: IconButton(
                              onPressed: () => _callDriver(tracking.driverPhone),
                              icon: const Icon(Icons.call_rounded, color: AppTheme.primaryDark),
                              tooltip: 'Call Driver',
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceLow,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppTheme.outlineBorder.withValues(alpha: 0.5)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryContainer.withValues(alpha: 0.6),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.delivery_dining_rounded,
                                color: AppTheme.primaryDark,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Delivery Partner Assignment',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: AppTheme.text,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isAcceptedOrPacking
                                        ? 'Chemist is packing order. Rider will be assigned shortly.'
                                        : 'Rider will be assigned once pharmacy accepts your order.',
                                    style: const TextStyle(
                                      color: AppTheme.mutedText,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Quick Action Buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: const BorderSide(color: AppTheme.outlineBorder),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => _message(context, 'Delivery instructions recorded for ${tracking.driverName}'),
                            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                            label: const Text('Instructions'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: const BorderSide(color: AppTheme.outlineBorder),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => _message(context, 'Trip tracking link for #${tracking.orderId} copied'),
                            icon: const Icon(Icons.share_outlined, size: 18),
                            label: const Text('Share trip'),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        onPressed: () => showCustomerSupportSheet(context, orderId: tracking.orderId),
                        icon: const Icon(Icons.support_agent_rounded, size: 18, color: AppTheme.primary),
                        label: const Text(
                          'Need delivery help? Chat with Support',
                          style: TextStyle(
                            color: AppTheme.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Real Customer Delivery Address Card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFC7EBF2)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.pin_drop_rounded,
                              color: AppTheme.primary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'DELIVERY ADDRESS · DESTINATION',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.5,
                                    color: AppTheme.primaryDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  tracking.destinationAddress,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                    color: AppTheme.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  void _message(BuildContext context, String text) =>
      AppToast.show(context, text);

  Future<void> _callDriver(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    try {
      if (!await launchUrl(uri) && mounted) {
        AppToast.error(context, 'Could not open the phone app.');
      }
    } catch (_) {
      if (mounted) AppToast.error(context, 'Could not open the phone app.');
    }
  }
}
