import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../profile/providers/profile_notifier.dart';
import '../prescriptions/providers/prescription_provider.dart';
import '../prescriptions/repositories/prescription_repository.dart';
import '../orders/providers/orders_provider.dart';
import 'home.dart';
import 'search.dart';
import '../prescriptions/prescription_vault.dart';
import '../orders/order_history.dart';
import '../profile/profile_home.dart';
import '../profile/profile_edit.dart';
import '../profile/providers/customer_address_provider.dart';
import '../prescriptions/prescription_review.dart';

class MainNavWrapper extends StatefulWidget {
  final String name;
  final String phoneNumber;
  final String email;
  final String location;
  const MainNavWrapper({
    super.key,
    required this.name,
    this.phoneNumber = '',
    this.email = '',
    this.location = 'Set delivery location',
  });

  @override
  State<MainNavWrapper> createState() => _MainNavWrapperState();
}

class _MainNavWrapperState extends State<MainNavWrapper> {
  int _currentIndex = 0;
  final Set<int> _visitedTabs = {0};
  DateTime? _lastBackPress;
  @override
  void initState() {
    super.initState();
    final profile = context.read<ProfileNotifier>();
    final initialLocation = (widget.location.isNotEmpty && widget.location != 'Set delivery location')
        ? widget.location
        : (profile.address != 'Set delivery location' ? profile.address : '');
    // The constructor arguments are login-time values and can be stale when
    // a restored profile has already been hydrated from local or remote data.
    if (profile.name.isEmpty) {
      profile.initialize(
        name: widget.name,
        phoneNumber: widget.phoneNumber,
        email: widget.email,
        address: initialLocation,
        workAddress: profile.workAddress,
        parentsAddress: profile.parentsAddress,
      );
    }
  }

  void _switchToTab(int i) {
    setState(() {
      _currentIndex = i;
      _visitedTabs.add(i);
    });
    if (i == 3) {
      context.read<PrescriptionProvider>().ensureLoaded();
    } else if (i == 4) {
      context.read<CustomerAddressProvider>().ensureLoaded();
    }
  }

  Future<void> _editProfile() async {
    final profile = context.read<ProfileNotifier>();
    final updated = await Navigator.push<ProfileDetails>(
      context,
      MaterialPageRoute(builder: (_) => ProfileEdit(details: ProfileDetails(
        name: profile.name,
        phoneNumber: profile.phoneNumber,
        email: profile.email,
        address: profile.address,
        workAddress: profile.workAddress,
        parentsAddress: profile.parentsAddress,
      ))),
    );
    if (updated != null && mounted) {
      context.read<ProfileNotifier>().update(
        name: updated.name,
        phoneNumber: updated.phoneNumber,
        email: updated.email,
        address: updated.address,
        workAddress: updated.workAddress,
        parentsAddress: updated.parentsAddress,
      );
    }
  }

  Future<void> _reviewHomePrescription(PlatformFile file) async {
    final patientName = context.read<ProfileNotifier>().name;
    final pName = patientName.isNotEmpty ? patientName : 'Customer';
    final uploadedRx = await Navigator.of(context).push<Prescription?>(MaterialPageRoute(
      builder: (_) => PrescriptionReview(
        file: file,
        patientName: pName,
      ),
    ));

    if (uploadedRx != null && mounted) {
      setState(() => _currentIndex = 3);
    }
  }

  @override
  Widget build(BuildContext context) {
    // IndexedStack preserves scroll + state across visited tabs without eagerly
    // mounting unvisited tabs on login.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_currentIndex != 0) {
          setState(() => _currentIndex = 0);
          return;
        }
        final now = DateTime.now();
        if (_lastBackPress == null ||
            now.difference(_lastBackPress!) > const Duration(seconds: 2)) {
          _lastBackPress = now;
          AppToast.info(context, 'Press back again to exit');
          return;
        }
        SystemNavigator.pop();
      },
      child: Scaffold(
      body: Selector<ProfileNotifier, ({String name, String phoneNumber, String email, String address})>(
        selector: (_, p) => (
          name: p.name,
          phoneNumber: p.phoneNumber,
          email: p.email,
          address: p.address,
        ),
        builder: (context, profile, _) => IndexedStack(
          index: _currentIndex,
          children: [
            Consumer<CustomerAddressProvider>(
              builder: (_, addresses, _) {
                final loc = addresses.defaultAddress?.displayDetails ??
                    (profile.address.isNotEmpty && profile.address != 'Set delivery location'
                        ? profile.address
                        : 'Set delivery location');
                return Home(
                  name: profile.name,
                  location: loc,
                  onPrescriptionUpload: _reviewHomePrescription,
                  onExploreCategories: () => _switchToTab(1),
                );
              },
            ),
            if (_visitedTabs.contains(1))
              Search(onBack: () => setState(() => _currentIndex = 0))
            else
              const SizedBox.shrink(),
            if (_visitedTabs.contains(2))
              OrderHistory(isActiveTab: _currentIndex == 2)
            else
              const SizedBox.shrink(),
            if (_visitedTabs.contains(3))
              PrescriptionVault(
                patientName: profile.name,
                isTabRoot: true,
                onBack: () => setState(() => _currentIndex = 0),
              )
            else
              const SizedBox.shrink(),
            if (_visitedTabs.contains(4))
              ProfileHome(
                name: profile.name,
                phoneNumber: profile.phoneNumber,
                email: profile.email,
                address: profile.address,
                onEdit: _editProfile,
                onSwitchTab: _switchToTab,
              )
            else
              const SizedBox.shrink(),
          ],
        ),
      ),
      bottomNavigationBar: Consumer<OrdersProvider>(
        builder: (_, orders, _) => _PharmaBottomNavBar(
          currentIndex: _currentIndex,
          activeOrderCount: orders.activeCount,
          onTap: _switchToTab,
        ),
      ),
      ),
    );
  }
}

// ── Helper widgets ────────────────────────────────────────────────────────────

class _PharmaBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final int activeOrderCount;
  final ValueChanged<int> onTap;

  const _PharmaBottomNavBar({
    required this.currentIndex,
    required this.activeOrderCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      const (
        icon: Icons.home_outlined,
        activeIcon: Icons.home_rounded,
        label: 'Home',
        badge: 0,
      ),
      const (
        icon: Icons.search_rounded,
        activeIcon: Icons.search_rounded,
        label: 'Search',
        badge: 0,
      ),
      (
        icon: Icons.local_shipping_outlined,
        activeIcon: Icons.local_shipping_rounded,
        label: 'Orders',
        badge: activeOrderCount,
      ),
      const (
        icon: Icons.description_outlined,
        activeIcon: Icons.description_rounded,
        label: 'Rx Vault',
        badge: 0,
      ),
      const (
        icon: Icons.person_outline_rounded,
        activeIcon: Icons.person_rounded,
        label: 'Profile',
        badge: 0,
      ),
    ];

    final clampedTextScale = AppTheme.textScale(context).clamp(1.0, 1.25);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(
          top: BorderSide(color: Color(0xFFE5F0F4)),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.05),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(clampedTextScale),
          ),
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTheme.maxContentWidth,
                minHeight: 60,
              ),
              child: Row(
                children: List.generate(items.length, (i) {
                  final item = items[i];
                  final selected = currentIndex == i;
                  final color =
                      selected ? AppTheme.primary : AppTheme.mutedText;

                  return Expanded(
                    child: Semantics(
                      button: true,
                      selected: selected,
                      label: item.badge > 0
                          ? '${item.label}, ${item.badge} active'
                          : item.label,
                      child: InkWell(
                        onTap: () => onTap(i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 7,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _BadgedIcon(
                                icon: selected ? item.activeIcon : item.icon,
                                count: item.badge,
                                color: color,
                              ),
                              const SizedBox(height: 3),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  item.label,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: color,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                curve: Curves.easeOutCubic,
                                height: 3,
                                width: selected ? 22 : 0,
                                decoration: BoxDecoration(
                                  color: AppTheme.primary,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BadgedIcon extends StatelessWidget {
  final IconData icon;
  final int count;
  final Color color;

  const _BadgedIcon({
    required this.icon,
    required this.count,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    if (count == 0) return Icon(icon, color: color, size: 23);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(icon, color: color, size: 23),
        Positioned(
          right: -8,
          top: -5,
          child: ExcludeSemantics(
            child: Container(
              constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: AppTheme.error,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: Text(
                count > 99 ? '99+' : '$count',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
