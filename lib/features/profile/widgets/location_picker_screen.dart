import 'dart:async';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/app_toast.dart';

/// Resolved delivery location returned by [LocationPickerScreen] or GPS auto-fill.
@immutable
class LocationPickResult {
  final double latitude;
  final double longitude;
  final String addressLine1;
  final String addressLine2;
  final String city;
  final String state;
  final String pinCode;
  final String formattedAddress;

  const LocationPickResult({
    required this.latitude,
    required this.longitude,
    this.addressLine1 = '',
    this.addressLine2 = '',
    this.city = '',
    this.state = '',
    this.pinCode = '',
    this.formattedAddress = '',
  });

  /// Builds a clean, deduplicated [LocationPickResult] from a device [Placemark].
  factory LocationPickResult.fromPlacemark({
    required double latitude,
    required double longitude,
    required Placemark placemark,
  }) {
    final city = (placemark.locality ?? placemark.subAdministrativeArea ?? '').trim();
    final state = (placemark.administrativeArea ?? '').trim();
    final pinCode = (placemark.postalCode ?? '').trim();
    final subLocality = (placemark.subLocality ?? '').trim();
    final country = (placemark.country ?? '').trim();

    final adminLower = <String>{
      if (subLocality.isNotEmpty) subLocality.toLowerCase(),
      if (city.isNotEmpty) city.toLowerCase(),
      if (state.isNotEmpty) state.toLowerCase(),
      if (pinCode.isNotEmpty) pinCode.toLowerCase(),
      if (country.isNotEmpty) country.toLowerCase(),
    };

    List<String> splitClean(String? raw) {
      if (raw == null || raw.trim().isEmpty) return const [];
      return raw
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
    }

    // 1. Address Line 1: prefer platform-formatted street; only fall back to
    // subThoroughfare + thoroughfare when street is absent so we never repeat
    // "1-99, Stockton St, 1-99 Stockton St".
    String normalizeAlnum(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

    final streetRaw = (placemark.street ?? '').trim();
    final combinedThoroughfare = [
      if ((placemark.subThoroughfare ?? '').trim().isNotEmpty)
        placemark.subThoroughfare!.trim(),
      if ((placemark.thoroughfare ?? '').trim().isNotEmpty)
        placemark.thoroughfare!.trim(),
    ].join(' ');
    final primaryStreet = streetRaw.isNotEmpty ? streetRaw : combinedThoroughfare;

    final seenLine1 = <String>{};
    final line1Tokens = <String>[];
    final candidateLine1 = <String>[
      ...splitClean(placemark.name),
      ...splitClean(primaryStreet),
    ];

    final primaryStreetNorm = normalizeAlnum(primaryStreet);
    for (final token in candidateLine1) {
      final lower = token.toLowerCase();
      final norm = normalizeAlnum(token);
      if (adminLower.contains(lower) || norm.isEmpty) continue;
      // Skip placemark.name token if primaryStreet already contains it (e.g. "1-99" inside "1-99 Stockton St")
      if (primaryStreetNorm.isNotEmpty &&
          norm != primaryStreetNorm &&
          primaryStreetNorm.contains(norm) &&
          line1Tokens.isEmpty) {
        continue;
      }
      if (seenLine1.add(norm)) {
        line1Tokens.add(token);
      }
    }
    var line1 = line1Tokens.join(', ');
    if (line1.isEmpty) {
      final fallback = [
        placemark.name?.trim(),
        primaryStreet,
      ].firstWhere((s) => s != null && s.isNotEmpty, orElse: () => '') ?? '';
      line1 = fallback;
    }

    // 2. Address Line 2: sub-locality / neighborhood not already inside line1
    final seenLine2 = <String>{...seenLine1};
    final line2Tokens = <String>[];
    final line1Norm = normalizeAlnum(line1);
    for (final token in splitClean(subLocality)) {
      final lower = token.toLowerCase();
      final norm = normalizeAlnum(token);
      if (city.isNotEmpty && lower == city.toLowerCase()) continue;
      if (line1Norm.contains(norm)) continue;
      if (seenLine2.add(norm)) {
        line2Tokens.add(token);
      }
    }
    final line2 = line2Tokens.join(', ');

    // 3. Full formatted address with strict normalized token deduplication
    final seenAll = <String>{};
    final allTokens = <String>[];
    for (final segment in [line1, line2, city, state, pinCode]) {
      for (final token in splitClean(segment)) {
        final norm = normalizeAlnum(token);
        if (norm.isNotEmpty && seenAll.add(norm)) {
          allTokens.add(token);
        }
      }
    }

    return LocationPickResult(
      latitude: latitude,
      longitude: longitude,
      addressLine1: line1,
      addressLine2: line2,
      city: city,
      state: state,
      pinCode: pinCode,
      formattedAddress: allTokens.join(', '),
    );
  }
}

/// Full-screen Blinkit/Zepto-style Google Map delivery pin picker.
class LocationPickerScreen extends StatefulWidget {
  final double? initialLatitude;
  final double? initialLongitude;
  final String? initialSearchQuery;

  const LocationPickerScreen({
    super.key,
    this.initialLatitude,
    this.initialLongitude,
    this.initialSearchQuery,
  });

  static Future<LocationPickResult?> show(
    BuildContext context, {
    double? initialLatitude,
    double? initialLongitude,
    String? initialSearchQuery,
  }) {
    return Navigator.of(context).push<LocationPickResult>(
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          initialLatitude: initialLatitude,
          initialLongitude: initialLongitude,
          initialSearchQuery: initialSearchQuery,
        ),
      ),
    );
  }

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  // Neutral geographic center of India used ONLY as an unconfirmed starting
  // viewport when neither an existing pin nor GPS nor a search query exists.
  static const LatLng _indiaViewportCenter = LatLng(20.5937, 78.9629);
  static const double _overviewZoom = 4.8;
  static const double _pinZoom = 17.2;
  static const double _minConfirmZoom = 11.5;

  GoogleMapController? _mapController;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  late LatLng _cameraTarget;
  late double _cameraZoom;
  bool _hasSpecificPin = false;
  bool _isDragging = false;
  bool _isResolvingAddress = false;
  bool _isLocatingGps = false;
  bool _isSearching = false;
  bool _hasSearchText = false;
  LocationPickResult? _resolvedResult;
  String? _statusMessage;

  Timer? _geocodeDebounce;
  int _geocodeRequestSeq = 0;

  bool get _hasInitialCoords =>
      widget.initialLatitude != null &&
      widget.initialLongitude != null &&
      widget.initialLatitude!.isFinite &&
      widget.initialLongitude!.isFinite &&
      !(widget.initialLatitude == 0 && widget.initialLongitude == 0);

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      final hasText = _searchController.text.isNotEmpty;
      if (hasText != _hasSearchText && mounted) {
        setState(() => _hasSearchText = hasText);
      }
    });

    if (_hasInitialCoords) {
      _cameraTarget = LatLng(widget.initialLatitude!, widget.initialLongitude!);
      _cameraZoom = _pinZoom;
      _hasSpecificPin = true;
      _reverseGeocode(_cameraTarget);
    } else {
      _cameraTarget = _indiaViewportCenter;
      _cameraZoom = _overviewZoom;
      _hasSpecificPin = false;
      _resolveInitialViewport();
    }
  }

  @override
  void dispose() {
    _geocodeDebounce?.cancel();
    _mapController?.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _resolveInitialViewport() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled) {
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.whileInUse ||
            permission == LocationPermission.always) {
          Position? pos;
          try {
            pos = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 8),
              ),
            );
          } catch (_) {
            pos = await Geolocator.getLastKnownPosition();
          }
          if (pos != null && mounted) {
            await _moveCameraTo(
              LatLng(pos.latitude, pos.longitude),
              zoom: _pinZoom,
            );
            return;
          }
        }
      }
    } catch (_) {}

    final query = widget.initialSearchQuery?.trim() ?? '';
    if (query.isNotEmpty) {
      try {
        final searchText =
            query.toLowerCase().contains('india') ? query : '$query, India';
        final locations =
            await locationFromAddress(searchText).timeout(const Duration(seconds: 5));
        if (locations.isNotEmpty && mounted) {
          await _moveCameraTo(
            LatLng(locations.first.latitude, locations.first.longitude),
            zoom: 15.8,
          );
          return;
        }
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _statusMessage = 'Search your area or tap "Use current location" below.';
      });
    }
  }

  Future<void> _moveCameraTo(LatLng target, {double zoom = _pinZoom}) async {
    _cameraTarget = target;
    _cameraZoom = zoom;
    _hasSpecificPin = zoom >= _minConfirmZoom;
    if (mounted) {
      setState(() => _statusMessage = null);
    }
    final controller = _mapController;
    if (controller != null) {
      await controller.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(target: target, zoom: zoom),
        ),
      );
    }
    _reverseGeocode(target);
  }

  Future<void> _goToMyLocation() async {
    if (_isLocatingGps) return;
    setState(() => _isLocatingGps = true);

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          AppToast.info(
            context,
            'Please turn on GPS / location services to auto-locate.',
          );
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            AppToast.error(context, 'Location permission denied.');
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          AppToast.error(
            context,
            'Location permission is permanently denied. Enable it in app settings.',
          );
          await Geolocator.openAppSettings();
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );

      if (!mounted) return;
      await _moveCameraTo(
        LatLng(position.latitude, position.longitude),
        zoom: _pinZoom,
      );
    } catch (_) {
      if (mounted) {
        AppToast.error(
          context,
          'Could not get current GPS fix. You can search or pan the map.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLocatingGps = false);
      }
    }
  }

  Future<void> _searchPlace() async {
    final raw = _searchController.text.trim();
    if (raw.isEmpty || _isSearching) return;

    _searchFocusNode.unfocus();
    setState(() {
      _isSearching = true;
      _statusMessage = null;
    });

    try {
      final query = raw.toLowerCase().contains('india') ? raw : '$raw, India';
      final results =
          await locationFromAddress(query).timeout(const Duration(seconds: 6));

      if (!mounted) return;
      if (results.isEmpty) {
        AppToast.info(context, 'No matching location found for "$raw".');
        return;
      }

      final match = results.first;
      await _moveCameraTo(
        LatLng(match.latitude, match.longitude),
        zoom: 16.5,
      );
    } catch (_) {
      if (mounted) {
        AppToast.error(
          context,
          'Could not find "$raw". Try a nearby landmark, street, or PIN.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSearching = false);
      }
    }
  }

  void _scheduleReverseGeocode(LatLng target) {
    _geocodeDebounce?.cancel();
    if (_cameraZoom < _minConfirmZoom) {
      setState(() {
        _isResolvingAddress = false;
        _resolvedResult = null;
        _statusMessage =
            'Zoom in closer to your building or street to drop the pin.';
      });
      return;
    }

    _geocodeDebounce = Timer(const Duration(milliseconds: 350), () {
      _reverseGeocode(target);
    });
  }

  Future<void> _reverseGeocode(LatLng target) async {
    final requestSeq = ++_geocodeRequestSeq;
    if (mounted) {
      setState(() {
        _isResolvingAddress = true;
        _statusMessage = null;
      });
    }

    try {
      final placemarks = await placemarkFromCoordinates(
        target.latitude,
        target.longitude,
      ).timeout(const Duration(seconds: 5));

      if (!mounted || requestSeq != _geocodeRequestSeq) return;

      if (placemarks.isNotEmpty) {
        setState(() {
          _resolvedResult = LocationPickResult.fromPlacemark(
            latitude: target.latitude,
            longitude: target.longitude,
            placemark: placemarks.first,
          );
          _isResolvingAddress = false;
        });
      } else {
        setState(() {
          _resolvedResult = LocationPickResult(
            latitude: target.latitude,
            longitude: target.longitude,
          );
          _isResolvingAddress = false;
        });
      }
    } catch (_) {
      if (!mounted || requestSeq != _geocodeRequestSeq) return;
      setState(() {
        _resolvedResult = LocationPickResult(
          latitude: target.latitude,
          longitude: target.longitude,
        );
        _isResolvingAddress = false;
      });
    }
  }

  void _confirmLocation() {
    if (!_hasSpecificPin || _cameraZoom < _minConfirmZoom) {
      AppToast.info(
        context,
        'Please zoom in or search your locality to place an accurate delivery pin.',
      );
      return;
    }

    final result = _resolvedResult != null &&
            (_resolvedResult!.latitude - _cameraTarget.latitude).abs() < 1e-6 &&
            (_resolvedResult!.longitude - _cameraTarget.longitude).abs() < 1e-6
        ? _resolvedResult!
        : LocationPickResult(
            latitude: _cameraTarget.latitude,
            longitude: _cameraTarget.longitude,
            addressLine1: _resolvedResult?.addressLine1 ?? '',
            addressLine2: _resolvedResult?.addressLine2 ?? '',
            city: _resolvedResult?.city ?? '',
            state: _resolvedResult?.state ?? '',
            pinCode: _resolvedResult?.pinCode ?? '',
            formattedAddress: _resolvedResult?.formattedAddress ?? '',
          );

    Navigator.of(context).pop(result);
  }

  String _headlineText() {
    if (_statusMessage != null) return 'Pin your location';
    if (_isDragging) return 'Adjusting pin...';
    if (_isResolvingAddress) return 'Fetching address...';
    final r = _resolvedResult;
    if (r == null) return 'Selected location';
    if (r.addressLine2.isNotEmpty && r.city.isNotEmpty) {
      return '${r.addressLine2}, ${r.city}';
    }
    if (r.addressLine2.isNotEmpty) return r.addressLine2;
    if (r.addressLine1.isNotEmpty) return r.addressLine1;
    if (r.city.isNotEmpty) return r.city;
    return 'Selected location';
  }

  @override
  Widget build(BuildContext context) {
    final canConfirm =
        _hasSpecificPin && _cameraZoom >= _minConfirmZoom && !_isDragging;

    return Scaffold(
      backgroundColor: AppTheme.background,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          // ── Full-bleed Google Map ─────────────────────────────────────────
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: _cameraTarget,
              zoom: _cameraZoom,
            ),
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            compassEnabled: false,
            padding: const EdgeInsets.only(top: 90, bottom: 230),
            onMapCreated: (controller) {
              _mapController = controller;
              if (_cameraTarget != _indiaViewportCenter ||
                  _cameraZoom != _overviewZoom) {
                controller.moveCamera(
                  CameraUpdate.newCameraPosition(
                    CameraPosition(target: _cameraTarget, zoom: _cameraZoom),
                  ),
                );
              }
            },
            onCameraMoveStarted: () {
              _geocodeDebounce?.cancel();
              if (!_isDragging && mounted) {
                setState(() => _isDragging = true);
              }
            },
            onCameraMove: (position) {
              _cameraTarget = position.target;
              _cameraZoom = position.zoom;
              if (position.zoom >= _minConfirmZoom) {
                _hasSpecificPin = true;
              }
            },
            onCameraIdle: () {
              if (!mounted) return;
              setState(() => _isDragging = false);
              _scheduleReverseGeocode(_cameraTarget);
            },
          ),

          // ── Blinkit / Zepto Fixed Center Pin ──────────────────────────────
          IgnorePointer(
            child: Center(
              child: Padding(
                // Keep pin tip visually aligned with the padded map center.
                padding: const EdgeInsets.only(bottom: 185),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOut,
                      transform: Matrix4.translationValues(
                        0,
                        _isDragging ? -12 : 0,
                        0,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.text,
                              borderRadius: BorderRadius.circular(12),
                              boxShadow: const [
                                BoxShadow(
                                  color: Colors.black26,
                                  blurRadius: 10,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Text(
                              _isDragging
                                  ? 'Move map to adjust pin'
                                  : 'Order will be delivered here',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          CustomPaint(
                            size: const Size(14, 7),
                            painter: _PinTooltipArrowPainter(AppTheme.text),
                          ),
                          const SizedBox(height: 2),
                          Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppTheme.primary.withValues(alpha: 0.16),
                                ),
                              ),
                              const Icon(
                                Icons.location_pin,
                                size: 46,
                                color: AppTheme.primary,
                              ),
                              Positioned(
                                top: 12,
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: _isDragging ? 8 : 16,
                      height: _isDragging ? 3 : 5,
                      decoration: BoxDecoration(
                        color: Colors.black38,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── Top Floating Search Bar ───────────────────────────────────────
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: Colors.white,
                    elevation: 6,
                    shadowColor: Colors.black12,
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(0xFFE2EFF2),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: AppTheme.text,
                            ),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              focusNode: _searchFocusNode,
                              textInputAction: TextInputAction.search,
                              onSubmitted: (_) => _searchPlace(),
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.text,
                              ),
                              decoration: const InputDecoration(
                                hintText: 'Search for area, street name...',
                                hintStyle: TextStyle(
                                  fontSize: 14,
                                  color: AppTheme.mutedText,
                                  fontWeight: FontWeight.w400,
                                ),
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                disabledBorder: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                            ),
                          ),
                          if (_hasSearchText && !_isSearching)
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 19,
                                color: AppTheme.mutedText,
                              ),
                              onPressed: () => _searchController.clear(),
                            ),
                          if (_isSearching)
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 14),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          else
                            IconButton(
                              icon: const Icon(
                                Icons.search_rounded,
                                color: AppTheme.primary,
                              ),
                              tooltip: 'Search location',
                              onPressed: _searchPlace,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── Bottom Zepto/Blinkit Confirmation Sheet ───────────────────────
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Floating "Use current location" pill centered above sheet
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Material(
                    color: Colors.white,
                    elevation: 4,
                    shadowColor: Colors.black26,
                    borderRadius: BorderRadius.circular(28),
                    child: InkWell(
                      onTap: _isLocatingGps ? null : _goToMyLocation,
                      borderRadius: BorderRadius.circular(28),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: AppTheme.primary.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_isLocatingGps)
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.primary,
                                ),
                              )
                            else
                              const Icon(
                                Icons.my_location_rounded,
                                size: 17,
                                color: AppTheme.primary,
                              ),
                            const SizedBox(width: 8),
                            Text(
                              _isLocatingGps
                                  ? 'Locating...'
                                  : 'Use current location',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // Bottom Sheet Card
                Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 18,
                        offset: Offset(0, -4),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Container(
                              width: 38,
                              height: 4,
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade300,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          const Text(
                            'SELECT DELIVERY LOCATION',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.9,
                              color: AppTheme.mutedText,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  Icons.location_on_rounded,
                                  size: 22,
                                  color: AppTheme.primary,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _headlineText(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.text,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    if (_isResolvingAddress && !_isDragging)
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: const LinearProgressIndicator(
                                          minHeight: 3,
                                          backgroundColor: AppTheme.mutedBg,
                                          color: AppTheme.primary,
                                        ),
                                      )
                                    else
                                      Text(
                                        _statusMessage ??
                                            (_resolvedResult?.formattedAddress
                                                        .isNotEmpty ==
                                                    true
                                                ? _resolvedResult!
                                                    .formattedAddress
                                                : 'Pan map to position the pin accurately'),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          height: 1.35,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton(
                              onPressed: canConfirm ? _confirmLocation : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.primary,
                                disabledBackgroundColor:
                                    AppTheme.surfaceContainerDim,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                elevation: 0,
                              ),
                              child: Text(
                                canConfirm
                                    ? 'Confirm Location'
                                    : 'Zoom in or Search to Pin Location',
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                ),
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
          ),
        ],
      ),
    );
  }
}

class _PinTooltipArrowPainter extends CustomPainter {
  final Color color;
  const _PinTooltipArrowPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PinTooltipArrowPainter oldDelegate) =>
      oldDelegate.color != color;
}
