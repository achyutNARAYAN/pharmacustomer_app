import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../profile/providers/profile_notifier.dart';
import '../../core/constants/app_assets.dart';
import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/circle_action_button.dart';
import '../../core/widgets/coming_soon_sheet.dart';
import '../../core/widgets/customer_support_sheet.dart';
import '../../core/widgets/pharma_illustrations.dart';
import '../../core/widgets/priority_trust_banner.dart';
import '../auth/login.dart';
import '../auth/providers/auth_provider.dart';
import '../cart/coupon_offers.dart';
import '../cart/providers/cart_notifier.dart';
import '../orders/order_history.dart';
import '../orders/providers/orders_provider.dart';
import '../prescriptions/prescription_vault.dart';
import '../prescriptions/providers/prescription_provider.dart';
import '../prescriptions/repositories/prescription_repository.dart';
import 'customer_address_screen.dart';
import 'models/patient_profile.dart';
import 'providers/customer_address_provider.dart';
import 'providers/patient_profiles_provider.dart';
import 'saved_patient_profiles_screen.dart';
import 'widgets/add_edit_patient_sheet.dart';

class ProfileHome extends StatefulWidget {
  const ProfileHome({
    super.key,
    required this.name,
    required this.phoneNumber,
    required this.email,
    required this.address,
    required this.onEdit,
    this.onSwitchTab,
  });
  final String name;
  final String phoneNumber;
  final String email;
  final String address;
  final VoidCallback onEdit;
  final ValueChanged<int>? onSwitchTab;

  @override
  State<ProfileHome> createState() => _ProfileHomeState();
}

class _ProfileHomeState extends State<ProfileHome> {
  List<PatientProfile> _cachedFamilyMembers = const [];
  PatientProfile? _localSelfProfile;

  @override
  void initState() {
    super.initState();
    _loadCachedFamilyMembers();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshBackendData(silent: true);
    });
  }

  static PatientRelation _parseRelation(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'self':
        return PatientRelation.self;
      case 'father':
        return PatientRelation.father;
      case 'mother':
        return PatientRelation.mother;
      case 'son':
        return PatientRelation.son;
      case 'daughter':
        return PatientRelation.daughter;
      default:
        return PatientRelation.other;
    }
  }

  static String _parseGender(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    return switch (raw.trim().toUpperCase()) {
      'MALE' || 'M' => 'Male',
      'FEMALE' || 'F' => 'Female',
      'OTHER' || 'O' => 'Other',
      'PREFER_NOT_TO_SAY' || 'PREFER NOT TO SAY' => 'Prefer not to say',
      _ => raw.trim(),
    };
  }

  void _loadCachedFamilyMembers() {
    final cached = ApiService.cachedCustomerProfile;
    if (cached == null) return;
    final cust = (cached['customer'] is Map ? cached['customer'] : cached)
        as Map<String, dynamic>;
    final rawMembers = cust['familyMembers'] as List<dynamic>? ?? const [];
    final parsed = <PatientProfile>[];
    for (final m in rawMembers) {
      if (m is Map) {
        final memberName =
            (m['fullName'] as String? ?? m['name'] as String? ?? '').trim();
        if (memberName.isEmpty) continue;
        final id = (m['_id'] as String? ?? m['id'] as String? ?? '').trim();
        final rawRel =
            (m['relation'] as String? ?? m['relationship'] as String? ?? '')
                .trim();
        final relation = _parseRelation(rawRel);
        final rawDob = m['dateOfBirth'] as String? ?? m['dob'] as String?;
        final dob = rawDob != null ? DateTime.tryParse(rawDob) : null;
        final conditions = (m['chronicConditions'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList();
        final allergies = (m['allergies'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList();
        parsed.add(
          PatientProfile(
            id: id.isNotEmpty
                ? id
                : '${memberName.toLowerCase()}_${relation.name}',
            name: memberName,
            relation: relation,
            customRelationLabel: relation == PatientRelation.other &&
                    rawRel.isNotEmpty &&
                    rawRel.toUpperCase() != 'OTHER'
                ? '${rawRel[0].toUpperCase()}${rawRel.substring(1).toLowerCase()}'
                : (m['customRelationLabel'] as String?),
            dob: dob,
            gender: _parseGender(m['gender'] as String?),
            phoneNumber:
                (m['phoneNumber'] as String? ?? m['phone'] as String? ?? '')
                    .trim(),
            chronicConditions: conditions,
            allergies: allergies,
            lastUpdated: DateTime.now(),
          ),
        );
      }
    }
    _cachedFamilyMembers = parsed;
  }

  Future<void> _refreshBackendData({bool silent = false}) async {
    OrdersProvider? ordersProvider;
    PrescriptionProvider? rxProvider;
    PatientProfilesProvider? patientProvider;
    try {
      ordersProvider = Provider.of<OrdersProvider>(context, listen: false);
    } catch (_) {}
    try {
      rxProvider = Provider.of<PrescriptionProvider>(context, listen: false);
    } catch (_) {}
    try {
      patientProvider = Provider.of<PatientProfilesProvider>(context, listen: false);
    } catch (_) {}

    await Future.wait([
      if (ordersProvider != null) ordersProvider.fetchOrders(silent: true, force: !silent),
      if (rxProvider != null) rxProvider.refresh(force: !silent),
      if (patientProvider != null)
        patientProvider.refresh()
      else if (!silent)
        ApiService.getCustomerProfile(),
    ]);
    if (!mounted) return;
    setState(_loadCachedFamilyMembers);
  }

  String _formatDisplayName(String raw) {
    if (raw.trim().isEmpty) return 'Customer';
    final parts = raw.trim().split(' ');
    return parts
        .map((p) => p.isNotEmpty ? '${p[0].toUpperCase()}${p.substring(1)}' : '')
        .join(' ');
  }

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _formatPhone(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Add phone number';
    return trimmed.startsWith('+') ? trimmed : '+91 $trimmed';
  }

  void _openOrders(BuildContext context) {
    if (widget.onSwitchTab != null) {
      widget.onSwitchTab!(2);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const OrderHistory()),
    ).then((_) => _refreshBackendData(silent: true));
  }

  void _openPrescriptions(BuildContext context, String displayName) {
    if (widget.onSwitchTab != null) {
      widget.onSwitchTab!(3);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PrescriptionVault(patientName: displayName),
      ),
    ).then((_) => _refreshBackendData(silent: true));
  }

  void _openOffersSheet(BuildContext context) {
    CartNotifier? cart;
    try {
      cart = context.read<CartNotifier>();
    } catch (_) {}
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => CouponOffers(
        applied: (cart?.couponCode ?? '').isNotEmpty,
        onApply: (_) {},
      ),
    );
  }

  void _openSettingsSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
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
                'Settings & Account',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.text,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.edit_outlined, color: AppTheme.primary),
                title: const Text('Edit profile details'),
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onEdit();
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.notifications_none_rounded,
                  color: AppTheme.primary,
                ),
                title: const Text('Notification preferences'),
                trailing: const Text(
                  'Soon',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryDark,
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  showComingSoonSheet(
                    context,
                    title: 'Notification Preferences',
                    description:
                        'Custom controls for order updates, refill reminders, and promotional alerts are coming soon.',
                    icon: Icons.notifications_active_outlined,
                  );
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.support_agent_rounded, color: AppTheme.primary),
                title: const Text('Help & Customer Support'),
                onTap: () {
                  Navigator.pop(ctx);
                  showCustomerSupportSheet(context);
                },
              ),
              const Divider(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.logout_rounded, color: AppTheme.error),
                title: const Text(
                  'Log out',
                  style: TextStyle(
                    color: AppTheme.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmLogout(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    CustomerAddressProvider? addressProvider;
    try {
      addressProvider = Provider.of<CustomerAddressProvider>(context);
    } catch (_) {}
    final resolvedAddress = widget.address.isNotEmpty
        ? widget.address
        : (addressProvider?.defaultAddress?.displayDetails ?? '');

    PatientProfilesProvider? patientProvider;
    try {
      patientProvider = Provider.of<PatientProfilesProvider>(context);
    } catch (_) {}

    OrdersProvider? ordersProvider;
    try {
      ordersProvider = Provider.of<OrdersProvider>(context);
    } catch (_) {}
    final orders = ordersProvider?.orders ?? const <OrderModel>[];

    PrescriptionProvider? rxProvider;
    try {
      rxProvider = Provider.of<PrescriptionProvider>(context);
    } catch (_) {}
    final prescriptions = rxProvider?.prescriptions ?? const <Prescription>[];

    // ── Live Order Metrics ──────────────────────────────────────────────────
    final totalOrdersCount = orders.length;
    final deliveredCount =
        orders.where((o) => o.status == OrderStatus.DELIVERED).length;
    final cancelledCount =
        orders.where((o) => o.status == OrderStatus.CANCELLED).length;

    final ordersBadges = <_QuickActionBadge>[
      _QuickActionBadge(
        label: '$deliveredCount Delivered',
        bg: deliveredCount > 0 ? const Color(0xFFE9F8EF) : const Color(0xFFF3F6F9),
        fg: deliveredCount > 0 ? const Color(0xFF15803D) : const Color(0xFF64748B),
        trailingIcon: Icons.shopping_bag_outlined,
      ),
      _QuickActionBadge(
        label: '$cancelledCount Cancelled',
        bg: cancelledCount > 0 ? const Color(0xFFFEEEEF) : const Color(0xFFF3F6F9),
        fg: cancelledCount > 0 ? const Color(0xFFDC2626) : const Color(0xFF64748B),
        trailingIcon: Icons.cancel_outlined,
      ),
    ];

    // ── Live Prescription Metrics ───────────────────────────────────────────
    final approvedRxCount = prescriptions
        .where((p) => p.status == PrescriptionStatus.approved)
        .length;
    final pendingRxCount = prescriptions
        .where((p) =>
            p.status == PrescriptionStatus.underReview ||
            p.status == PrescriptionStatus.uploaded)
        .length;
    final expiredRxCount = prescriptions
        .where((p) => p.status == PrescriptionStatus.expired)
        .length;

    final rxBadges = <_QuickActionBadge>[
      _QuickActionBadge(
        label: '$approvedRxCount Approved',
        bg: approvedRxCount > 0 ? const Color(0xFFE9F8EF) : const Color(0xFFF3F6F9),
        fg: approvedRxCount > 0 ? const Color(0xFF15803D) : const Color(0xFF64748B),
        trailingIcon: Icons.check_circle_outline_rounded,
      ),
      _QuickActionBadge(
        label: '$pendingRxCount Approval Pending',
        bg: pendingRxCount > 0 ? const Color(0xFFFEF6E6) : const Color(0xFFF3F6F9),
        fg: pendingRxCount > 0 ? const Color(0xFFD97706) : const Color(0xFF64748B),
        trailingIcon: Icons.access_time_rounded,
      ),
      _QuickActionBadge(
        label: '$expiredRxCount Expired',
        bg: expiredRxCount > 0 ? const Color(0xFFFEEEEF) : const Color(0xFFF3F6F9),
        fg: expiredRxCount > 0 ? const Color(0xFFDC2626) : const Color(0xFF64748B),
        trailingIcon: Icons.calendar_today_outlined,
      ),
    ];

    // ── Live Family Members ─────────────────────────────────────────────────
    final providerProfiles =
        patientProvider?.profiles ?? const <PatientProfile>[];
    final providerMembers = providerProfiles.where((p) => !p.isSelf).toList();
    final familyMembers = providerMembers.isNotEmpty
        ? providerMembers
        : _cachedFamilyMembers;
    final totalMembersCount = 1 + familyMembers.length;

    final liveProfileName = context.watch<ProfileNotifier>().name;
    final displayName = _formatDisplayName(
      liveProfileName.isNotEmpty ? liveProfileName : widget.name,
    );
    final initialLetter =
        displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U';

    final selfProfile = providerProfiles.cast<PatientProfile?>().firstWhere(
          (p) => p?.isSelf == true,
          orElse: () => null,
        ) ??
        _localSelfProfile ??
        PatientProfile(
          id: 'self',
          name: widget.name.isEmpty ? 'You' : widget.name,
          relation: PatientRelation.self,
          phoneNumber: widget.phoneNumber,
          isSelf: true,
          isDefault: true,
          lastUpdated: DateTime.now(),
        );

    final savedProfilesSubtitle = familyMembers.isEmpty
        ? 'Manage patient & family profiles'
        : 'Self, ${familyMembers.map((m) => m.name.split(' ').first).join(', ')}';

    final hPad = AppTheme.horizontalPadding(context);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          const AtmosphericHeaderBackdrop(height: 220),
          SafeArea(
            bottom: false,
            child: AppTheme.constrainWidth(
              RefreshIndicator(
                onRefresh: () => _refreshBackendData(),
                color: AppTheme.primary,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 32),
                children: [
                  // ── 0. Greeting & Header Actions ───────────────────────────
                  Row(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  AppTheme.heroTealStart,
                                  AppTheme.heroTealEnd,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                initialLetter,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            right: -2,
                            bottom: -2,
                            child: Container(
                              width: 19,
                              height: 19,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppTheme.outlineBorder,
                                ),
                              ),
                              child: const Icon(
                                Icons.verified_user_rounded,
                                size: 12,
                                color: AppTheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '$_greeting,',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.mutedText,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              '$displayName 👋',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.text,
                                letterSpacing: -0.3,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              _formatPhone(widget.phoneNumber),
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      CircleActionButton(
                        icon: Icons.notifications_none_rounded,
                        tooltip: 'Notifications',
                        showDot: true,
                        onTap: () => showComingSoonSheet(
                          context,
                          title: 'Notifications Center',
                          description:
                              'Delivery updates, prescription review alerts, and refill reminders will appear here soon.',
                          icon: Icons.notifications_active_outlined,
                        ),
                      ),
                      const SizedBox(width: 8),
                      CircleActionButton(
                        icon: Icons.settings_outlined,
                        tooltip: 'Settings',
                        onTap: () => _openSettingsSheet(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ── 1. Dark Teal Gradient Hero Card ────────────────────────
                  _HeroCard(
                    displayName: displayName,
                    resolvedAddress: resolvedAddress,
                    totalOrders: totalOrdersCount,
                    activeRx: approvedRxCount,
                    membersCount: totalMembersCount,
                    onEdit: widget.onEdit,
                    onTapOrders: () => _openOrders(context),
                    onTapRx: () => _openPrescriptions(context, displayName),
                    onTapMembers: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            SavedPatientProfilesScreen(userName: displayName),
                      ),
                    ).then((_) => _refreshBackendData(silent: true)),
                    onChangeAddress: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => CustomerAddressManagementScreen(
                          userName: displayName,
                          userPhone: widget.phoneNumber,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),

                  // ── 2. Managing Care For ───────────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Managing care for',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.text,
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => _openPatientSheet(
                          context,
                          existingMembers: familyMembers,
                        ),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 6,
                          ),
                          child: Text(
                            '+ Add Member',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        _FamilyPill(
                          label: displayName,
                          tag: 'Self',
                          isSelf: true,
                          onTap: () => _openPatientSheet(
                            context,
                            current: selfProfile,
                            existingMembers: familyMembers,
                          ),
                        ),
                        if (familyMembers.isNotEmpty) const SizedBox(width: 8),
                        ...familyMembers.map((m) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _FamilyPill(
                              label: m.name,
                              tag: m.relationName,
                              isSelf: false,
                              onTap: () => _openPatientSheet(
                                context,
                                current: m,
                                existingMembers: familyMembers,
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── 3. My Orders & Prescriptions 2-Col Cards ───────────────
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final stackCards = constraints.maxWidth < 310 ||
                          AppTheme.textScale(context) > 1.35;
                      final ordersCard = _QuickAction(
                        title: 'My Orders',
                        leadingWidget: const MiniScooterIllustration(size: 36),
                        badges: ordersBadges,
                        onTap: () => _openOrders(context),
                      );
                      final rxCard = _QuickAction(
                        title: 'Prescriptions',
                        leadingWidget: SizedBox(
                          width: 34,
                          height: 34,
                          child: Image.asset(
                            AppAssets.rxClipboard,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.receipt_long_rounded,
                              color: AppTheme.primary,
                              size: 28,
                            ),
                          ),
                        ),
                        badges: rxBadges,
                        onTap: () => _openPrescriptions(context, displayName),
                      );

                      if (stackCards) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ordersCard,
                            const SizedBox(height: 12),
                            rxCard,
                          ],
                        );
                      }
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: ordersCard),
                            const SizedBox(width: 12),
                            Expanded(child: rxCard),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 16),

                  // ── 4. Your health, our priority Banner ────────────────────
                  PriorityTrustBanner(
                    title: 'Your health, our priority',
                    subtitle:
                        'We ensure your medicines are safe, authentic & on time.',
                    actionLabel: 'Explore Services',
                    assetPath: AppAssets.bottleShieldHero,
                    onActionTap: () {
                      if (widget.onSwitchTab != null) {
                        widget.onSwitchTab!(1);
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  // ── 5. 5 Quick-Action Tiles Strip ──────────────────────────
                  _QuickServicesRow(
                    onHealthRecords: () => showComingSoonSheet(
                      context,
                      title: 'Health Records',
                      description:
                          'Store lab reports, medical summaries, and doctor notes safely in one place — coming soon.',
                      icon: Icons.medical_information_outlined,
                    ),
                    onReminders: () => showComingSoonSheet(
                      context,
                      title: 'Medicine Reminders',
                      description:
                          'Automated dosage schedules and prescription refill alerts are coming soon.',
                      icon: Icons.alarm_outlined,
                    ),
                    onOffers: () => _openOffersSheet(context),
                    onWallet: () => showComingSoonSheet(
                      context,
                      title: 'PharmaWallet',
                      description:
                          'Instant refunds, cashback rewards, and 1-tap wallet checkout are coming soon.',
                      icon: Icons.account_balance_wallet_outlined,
                    ),
                    onSupport: () => showCustomerSupportSheet(context),
                  ),
                  const SizedBox(height: 20),

                  // ── 6. Account & Preferences ───────────────────────────────
                  const Text(
                    'ACCOUNT & PREFERENCES',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.mutedText,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _SettingsGroup(
                    rows: [
                      _SettingsRowData(
                        icon: Icons.people_outline_rounded,
                        iconBg: const Color(0xFFE5F6F9),
                        iconColor: AppTheme.primaryDark,
                        title: 'Saved patient profiles',
                        subtitle: savedProfilesSubtitle,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => SavedPatientProfilesScreen(
                              userName: displayName,
                            ),
                          ),
                        ).then((_) => _refreshBackendData(silent: true)),
                      ),
                      _SettingsRowData(
                        icon: Icons.location_on_outlined,
                        iconBg: const Color(0xFFE5F6F9),
                        iconColor: AppTheme.primaryDark,
                        title: 'Address management',
                        subtitle: 'View and manage your saved addresses',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => CustomerAddressManagementScreen(
                              userName: displayName,
                              userPhone: widget.phoneNumber,
                            ),
                          ),
                        ),
                      ),
                      _SettingsRowData(
                        icon: Icons.credit_card_rounded,
                        iconBg: const Color(0xFFE5F6F9),
                        iconColor: AppTheme.primaryDark,
                        title: 'Payment methods',
                        subtitle: 'UPI, Cards & Wallets',
                        onTap: () => showComingSoonSheet(
                          context,
                          title: 'Saved Payment Methods',
                          description:
                              'Manage saved UPI IDs and cards for faster checkout — coming soon. You can still pick any UPI app at checkout!',
                          icon: Icons.credit_card_rounded,
                        ),
                      ),
                      _SettingsRowData(
                        icon: Icons.logout_rounded,
                        iconBg: AppTheme.errorBg,
                        iconColor: AppTheme.error,
                        title: 'Log out',
                        titleColor: AppTheme.error,
                        subtitle: 'Sign out of your account',
                        onTap: () => _confirmLogout(context),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openPatientSheet(
    BuildContext context, {
    PatientProfile? current,
    required List<PatientProfile> existingMembers,
  }) async {
    final value = await showAddEditPatientSheet(context, profile: current);
    if (value == null || !context.mounted) return;

    if (!value.isSelf) {
      final duplicate = existingMembers.any(
        (p) =>
            p.id != value.id &&
            p.name.toLowerCase() == value.name.toLowerCase() &&
            p.relation == value.relation,
      );
      if (duplicate) {
        AppToast.error(
          context,
          'A profile with this name and relation already exists.',
        );
        return;
      }
      final occupiedRelation = existingMembers.any(
        (p) =>
            p.id != value.id &&
            p.relation == value.relation &&
            (value.relation == PatientRelation.father ||
                value.relation == PatientRelation.mother),
      );
      if (occupiedRelation) {
        AppToast.error(
          context,
          'Only one ${value.relation.label} profile can be saved.',
        );
        return;
      }
    }

    PatientProfilesProvider? patientProvider;
    try {
      patientProvider = Provider.of<PatientProfilesProvider>(
        context,
        listen: false,
      );
    } catch (_) {}

    if (patientProvider != null && (current == null || !current.isSelf)) {
      await patientProvider.save(value, add: current == null);
      if (!mounted) return;
      setState(_loadCachedFamilyMembers);
      return;
    }

    if (current == null) {
      if (patientProvider != null) {
        await patientProvider.save(value, add: true);
        return;
      }
      setState(() {
        _cachedFamilyMembers = [..._cachedFamilyMembers, value];
      });
      if (ApiService.token != null) {
        final relStr = switch (value.relation) {
          PatientRelation.self => 'SELF',
          PatientRelation.father => 'FATHER',
          PatientRelation.mother => 'MOTHER',
          PatientRelation.son => 'SON',
          PatientRelation.daughter => 'DAUGHTER',
          PatientRelation.other => 'OTHER',
        };
        final genStr = switch (value.gender.trim().toUpperCase()) {
          'MALE' || 'M' => 'MALE',
          'FEMALE' || 'F' => 'FEMALE',
          'PREFER_NOT_TO_SAY' || 'PREFER NOT TO SAY' => 'PREFER_NOT_TO_SAY',
          _ => 'OTHER',
        };
        final dob = value.dob ??
            DateTime.now().subtract(const Duration(days: 365 * 30));
        await ApiService.addFamilyMember(
          ApiService.currentCustomerId,
          fullName: value.name,
          relation: relStr,
          gender: genStr,
          dateOfBirth: dob.toUtc().toIso8601String(),
        );
        await _refreshBackendData(silent: true);
      }
      return;
    }

    if (current.isSelf) {
      setState(() => _localSelfProfile = value);
      try {
        final notifier = context.read<ProfileNotifier>();
        if (patientProvider != null) {
          // The patient repository persists the self name remotely below.
          // Keep the profile header in sync without sending a duplicate PATCH.
          notifier.setName(value.name);
          if (value.phoneNumber.isNotEmpty) {
            notifier.setPhone(value.phoneNumber);
          }
        } else {
          notifier.update(
            name: value.name,
            phoneNumber: value.phoneNumber.isNotEmpty
                ? value.phoneNumber
                : notifier.phoneNumber,
            email: notifier.email,
            address: notifier.address,
            workAddress: notifier.workAddress,
            parentsAddress: notifier.parentsAddress,
            profileImagePath: notifier.profileImagePath,
          );
        }
      } catch (_) {}
      if (patientProvider != null) {
        await patientProvider.save(value, add: false);
      }
      return;
    }

    if (patientProvider != null) {
      await patientProvider.save(value, add: false);
      return;
    }

    setState(() {
      _cachedFamilyMembers = [
        for (final m in _cachedFamilyMembers)
          if (m.id == value.id) value else m,
      ];
    });
    if (ApiService.token != null && value.id.isNotEmpty) {
      final relStr = switch (value.relation) {
        PatientRelation.self => 'SELF',
        PatientRelation.father => 'FATHER',
        PatientRelation.mother => 'MOTHER',
        PatientRelation.son => 'SON',
        PatientRelation.daughter => 'DAUGHTER',
        PatientRelation.other => 'OTHER',
      };
      final genStr = switch (value.gender.trim().toUpperCase()) {
        'MALE' || 'M' => 'MALE',
        'FEMALE' || 'F' => 'FEMALE',
        'PREFER_NOT_TO_SAY' || 'PREFER NOT TO SAY' => 'PREFER_NOT_TO_SAY',
        _ => 'OTHER',
      };
      await ApiService.updateFamilyMember(
        ApiService.currentCustomerId,
        memberId: value.id,
        fullName: value.name,
        relation: relStr,
        gender: genStr,
        dateOfBirth: value.dob?.toUtc().toIso8601String(),
      );
      await _refreshBackendData(silent: true);
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showPharmaConfirmSheet(
      context,
      title: 'Log out of PharmaCustomer?',
      message: 'You can sign back in anytime with your mobile number.',
      confirmLabel: 'Yes, Log out',
      icon: Icons.logout_rounded,
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;

    try {
      await context.read<AuthProvider>().logout();
    } catch (_) {
      if (context.mounted) {
        AppToast.error(context, 'Could not log out. Please try again.');
      }
      return;
    }
    if (!context.mounted) return;
    await Navigator.of(context).pushAndRemoveUntil<void>(
      MaterialPageRoute<void>(builder: (_) => const Login()),
      (_) => false,
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.displayName,
    required this.resolvedAddress,
    required this.totalOrders,
    required this.activeRx,
    required this.membersCount,
    required this.onEdit,
    required this.onTapOrders,
    required this.onTapRx,
    required this.onTapMembers,
    required this.onChangeAddress,
  });

  final String displayName;
  final String resolvedAddress;
  final int totalOrders;
  final int activeRx;
  final int membersCount;
  final VoidCallback onEdit;
  final VoidCallback onTapOrders;
  final VoidCallback onTapRx;
  final VoidCallback onTapMembers;
  final VoidCallback onChangeAddress;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.heroTealStart, AppTheme.heroTealEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primaryDark.withValues(alpha: 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: -30,
            right: -24,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Positioned(
            bottom: -44,
            left: 16,
            child: Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              children: [
                // ── Top identity + 3D graphic row ──
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                      ),
                      child: const Icon(
                        Icons.health_and_safety_rounded,
                        size: 28,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.check_circle_rounded,
                                      size: 11,
                                      color: Colors.white,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      'Verified',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: onEdit,
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.25),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    'Edit Profile',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(
                      width: AppTheme.isCompactWidth(context) ? 58 : 78,
                      height: AppTheme.isCompactWidth(context) ? 58 : 76,
                      child: Image.asset(
                        AppAssets.bottleShieldHero,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ── Frosted Stats Strip ──
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.11),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(
                    children: [
                      Expanded(
                        child: _StatItem(
                          icon: Icons.shopping_bag_outlined,
                          label: 'Total Orders',
                          value: '$totalOrders',
                          onTap: onTapOrders,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 36,
                        color: Colors.white.withValues(alpha: 0.28),
                      ),
                      Expanded(
                        child: _StatItem(
                          icon: Icons.description_outlined,
                          label: 'Active Rx',
                          value: '$activeRx',
                          onTap: onTapRx,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 36,
                        color: Colors.white.withValues(alpha: 0.28),
                      ),
                      Expanded(
                        child: _StatItem(
                          icon: Icons.people_outline_rounded,
                          label: 'Members',
                          value: '$membersCount',
                          onTap: onTapMembers,
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Address Bar ──
                const SizedBox(height: 10),
                InkWell(
                  onTap: onChangeAddress,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            resolvedAddress.isNotEmpty
                                ? 'Home: $resolvedAddress'
                                : 'Add your delivery address',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: 0.92),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Change ›',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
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

class _StatItem extends StatelessWidget {
  const _StatItem({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Column(
        children: [
          Icon(icon, size: 16, color: Colors.white.withValues(alpha: 0.85)),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _FamilyPill extends StatelessWidget {
  const _FamilyPill({
    required this.label,
    this.tag,
    required this.isSelf,
    required this.onTap,
  });

  final String label;
  final String? tag;
  final bool isSelf;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelf
                  ? AppTheme.primary.withValues(alpha: 0.6)
                  : AppTheme.outlineBorder.withValues(alpha: 0.9),
              width: isSelf ? 1.4 : 1,
            ),
            boxShadow: AppTheme.pillShadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.person_outline_rounded,
                size: 16,
                color: isSelf ? AppTheme.primary : AppTheme.textSecondary,
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.text,
                  ),
                ),
              ),
              if (tag != null && tag!.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isSelf ? AppTheme.primary : const Color(0xFFE5F6F9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    tag!,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: isSelf ? Colors.white : AppTheme.primaryDark,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionBadge {
  const _QuickActionBadge({
    required this.label,
    required this.bg,
    required this.fg,
    required this.trailingIcon,
  });

  final String label;
  final Color bg;
  final Color fg;
  final IconData trailingIcon;
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.title,
    required this.leadingWidget,
    required this.badges,
    required this.onTap,
  });

  final String title;
  final Widget leadingWidget;
  final List<_QuickActionBadge> badges;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppTheme.outlineBorder.withValues(alpha: 0.75),
            ),
            boxShadow: AppTheme.softCardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  leadingWidget,
                  const SizedBox(width: 6),
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.text,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    width: 24,
                    height: 24,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF1F5F9),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ...badges.map(
                (b) => Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: b.bg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            b.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: b.fg,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(b.trailingIcon, size: 14, color: b.fg),
                      ],
                    ),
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

class _QuickServicesRow extends StatelessWidget {
  final VoidCallback onHealthRecords;
  final VoidCallback onReminders;
  final VoidCallback onOffers;
  final VoidCallback onWallet;
  final VoidCallback onSupport;

  const _QuickServicesRow({
    required this.onHealthRecords,
    required this.onReminders,
    required this.onOffers,
    required this.onWallet,
    required this.onSupport,
  });

  @override
  Widget build(BuildContext context) {
    final tiles = [
      (
        label: 'Health\nRecords',
        icon: Icons.medical_information_outlined,
        bg: const Color(0xFFE7F6F9),
        fg: AppTheme.primaryDark,
        onTap: onHealthRecords,
      ),
      (
        label: 'Reminders',
        icon: Icons.notifications_none_rounded,
        bg: const Color(0xFFE7F6F9),
        fg: AppTheme.primaryDark,
        onTap: onReminders,
      ),
      (
        label: 'Offers',
        icon: Icons.local_offer_outlined,
        bg: const Color(0xFFE8F7EE),
        fg: const Color(0xFF15803D),
        onTap: onOffers,
      ),
      (
        label: 'Wallet',
        icon: Icons.account_balance_wallet_outlined,
        bg: const Color(0xFFE7F6F9),
        fg: AppTheme.primaryDark,
        onTap: onWallet,
      ),
      (
        label: 'Help &\nSupport',
        icon: Icons.support_agent_rounded,
        bg: const Color(0xFFE7F6F9),
        fg: AppTheme.primaryDark,
        onTap: onSupport,
      ),
    ];

    Widget buildTile(({
      String label,
      IconData icon,
      Color bg,
      Color fg,
      VoidCallback onTap,
    }) t) {
      return Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: t.onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppTheme.outlineBorder.withValues(alpha: 0.7),
              ),
              boxShadow: AppTheme.pillShadow,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: t.bg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(t.icon, size: 18, color: t.fg),
                ),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 26),
                  child: Center(
                    child: Text(
                      t.label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        height: 1.15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.text,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final useHorizontalScroll =
            constraints.maxWidth < 330 || AppTheme.textScale(context) > 1.22;
        if (useHorizontalScroll) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: List.generate(tiles.length, (i) {
                return Padding(
                  padding: EdgeInsets.only(right: i == tiles.length - 1 ? 0 : 8),
                  child: SizedBox(width: 78, child: buildTile(tiles[i])),
                );
              }),
            ),
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List.generate(tiles.length, (i) {
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i == tiles.length - 1 ? 0 : 7),
                child: buildTile(tiles[i]),
              ),
            );
          }),
        );
      },
    );
  }
}

class _SettingsRowData {
  const _SettingsRowData({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.titleColor,
    this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Color? titleColor;
  final VoidCallback? onTap;
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.rows});
  final List<_SettingsRowData> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppTheme.outlineBorder.withValues(alpha: 0.8),
        ),
        boxShadow: AppTheme.softCardShadow,
      ),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                indent: 68,
                color: Color(0xFFF1F5F9),
              ),
            _SettingsRow(data: rows[i]),
          ],
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.data});
  final _SettingsRowData data;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: data.onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: data.iconBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(data.icon, size: 20, color: data.iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: data.titleColor ?? AppTheme.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    data.subtitle,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.mutedText,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppTheme.mutedText,
            ),
          ],
        ),
      ),
    );
  }
}
