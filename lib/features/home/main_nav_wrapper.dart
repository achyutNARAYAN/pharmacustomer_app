import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../cart/providers/cart_notifier.dart';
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
              )
            else
              const SizedBox.shrink(),
          ],
        ),
      ),
      bottomNavigationBar: Consumer2<CartNotifier, OrdersProvider>(
        builder: (_, cart, orders, _) => BottomNavigationBar(
          currentIndex: _currentIndex,
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.white,
          selectedItemColor: AppTheme.primary,
          unselectedItemColor: AppTheme.mutedText,
          selectedFontSize: 12,
          unselectedFontSize: 12,
          selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
          unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500),
          showUnselectedLabels: true,
          elevation: 8,
          onTap: (i) {
            setState(() {
              _currentIndex = i;
              _visitedTabs.add(i);
            });
            if (i == 3) {
              context.read<PrescriptionProvider>().ensureLoaded();
            } else if (i == 4) {
              context.read<CustomerAddressProvider>().ensureLoaded();
            }
          },
          items: [
            const BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.search_rounded),
              activeIcon: Icon(Icons.search_rounded),
              label: 'Search',
            ),
            BottomNavigationBarItem(
              icon: _BadgedIcon(
                icon: Icons.local_shipping_outlined,
                count: orders.activeCount,
                color: AppTheme.mutedText,
              ),
              activeIcon: _BadgedIcon(
                icon: Icons.local_shipping_rounded,
                count: orders.activeCount,
                color: AppTheme.primary,
              ),
              label: 'Orders',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.description_outlined),
              activeIcon: Icon(Icons.description_rounded),
              label: 'Rx Vault',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.person_outline_rounded),
              activeIcon: Icon(Icons.person_rounded),
              label: 'Profile',
            ),
          ],
        ),
      ),
      ),
    );
  }
}

// ── Helper widgets ────────────────────────────────────────────────────────────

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
    if (count == 0) return Icon(icon, color: color);
    return Semantics(
      label: '$count active ${count == 1 ? 'order' : 'orders'}',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(icon, color: color),
          Positioned(
            right: -7,
            top: -5,
            child: ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: const BoxDecoration(
                  color: AppTheme.error,
                  borderRadius: BorderRadius.all(Radius.circular(10)),
                ),
                child: Text(
                  '$count',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
