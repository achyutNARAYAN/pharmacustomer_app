import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_assets.dart';
import '../../core/models/medicine_model.dart';
import '../../core/services/medicine_catalog_service.dart';
import '../../core/storage/key_value_store.dart';
import '../../core/theme.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/cart_icon_button.dart';
import '../../core/widgets/circle_action_button.dart';
import '../../core/widgets/customer_support_sheet.dart';
import '../cart/address.dart';
import '../cart/providers/cart_notifier.dart';
import '../medicine/medicine_detail.dart';
import 'search.dart';
import 'widgets/condition_item.dart';
import 'widgets/prescription_banner.dart';
import 'widgets/trending_card.dart';

class Home extends StatefulWidget {
  final String name;
  final String location;
  final ValueChanged<PlatformFile>? onPrescriptionUpload;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onExploreCategories;

  const Home({
    super.key,
    required this.name,
    this.location = 'Set delivery location',
    this.onPrescriptionUpload,
    this.onOpenSearch,
    this.onExploreCategories,
  });

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  static const String _locationPromptKey = 'home.location_prompt_shown';
  List<Medicine> _trendingMedicines = [];
  bool _isLoadingTrending = false;

  @override
  void initState() {
    super.initState();
    _loadCachedTrending();
    _fetchTrending();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final cart = context.read<CartNotifier>();
        if (cart.remoteCart == null && !cart.isHydrating) {
          cart.syncRemoteCart(force: false);
        }
        _maybeShowFirstLaunchLocationPrompt();
      }
    });
  }

  Future<void> _maybeShowFirstLaunchLocationPrompt() async {
    final isUnset = widget.location.trim().isEmpty ||
        widget.location.trim() == 'Set delivery location';
    if (!isUnset) return;

    KeyValueStore? store;
    try {
      store = context.read<KeyValueStore?>();
    } catch (_) {}
    if (store == null) return;

    final alreadyShown = await store.read(_locationPromptKey);
    if (alreadyShown == 'true' || !mounted) return;
    await store.write(_locationPromptKey, 'true');
    if (!mounted) return;

    final setNow = await showModalBottomSheet<bool>(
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
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.outlineBorder,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.add_location_alt_outlined,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Set your delivery location',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.text,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Add your delivery address to see real medicine availability and accurate delivery fees.',
                style: TextStyle(
                  fontSize: 13.5,
                  color: AppTheme.textSecondary,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Not now'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => Navigator.pop(ctx, true),
                      icon: const Icon(Icons.location_on_outlined, size: 18),
                      label: const Text('Set location'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (setNow == true && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const Address()),
      );
    }
  }

  Future<void> _handleRefresh() async {
    await Future.wait([
      _fetchTrending(force: true),
      context.read<CartNotifier>().refresh(force: true),
    ]);
  }

  void _loadCachedTrending() {
    final cached = MedicineCatalogService.getCachedMedicines();
    if (cached.isNotEmpty) {
      _trendingMedicines = cached;
    }
  }

  Future<void> _fetchTrending({bool force = false}) async {
    if (_trendingMedicines.isEmpty) {
      setState(() => _isLoadingTrending = true);
    }
    try {
      final parsed = await MedicineCatalogService.getAllMedicines(
        forceRefresh: force,
      );
      if (mounted) {
        setState(() {
          _trendingMedicines = parsed;
        });
      }
    } catch (_) {
      // Fallback gracefully if offline
    } finally {
      if (mounted) setState(() => _isLoadingTrending = false);
    }
  }

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  void _navigateToSearch({bool autoFocus = false}) {
    if (!autoFocus && widget.onExploreCategories != null) {
      widget.onExploreCategories!();
      return;
    }
    if (autoFocus && widget.onOpenSearch != null) {
      widget.onOpenSearch!();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => Search(autoFocus: autoFocus)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hPad = AppTheme.horizontalPadding(context);

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          const AtmosphericHeaderBackdrop(height: 295),
          SafeArea(
            bottom: false,
            child: AppTheme.constrainWidth(
              RefreshIndicator(
                onRefresh: _handleRefresh,
                color: AppTheme.primary,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 28),
                  children: [
                    _buildTopBar(context),
                    const SizedBox(height: 12),
                    _buildHeroGreetingAndLocation(context),
                    const SizedBox(height: 14),
                    _searchBar(context),
                    const SizedBox(height: 16),
                    _buildDoorstepHeroBanner(context),
                    const SizedBox(height: 14),
                    PrescriptionBanner(
                      onUploadSelected: widget.onPrescriptionUpload,
                    ),
                    const SizedBox(height: 24),
                    _browseByConcernHeader(context),
                    const SizedBox(height: 12),
                    _conditionRow(),
                    const SizedBox(height: 24),
                    _trendingHeader(context),
                    const SizedBox(height: 12),
                    _trendingRow(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: TwoToneBrandTitle(fontSize: 19, showIconBadge: true),
        ),
        const SizedBox(width: 8),
        CircleActionButton(
          icon: Icons.support_agent_rounded,
          tooltip: 'Help & Support',
          onTap: () => showCustomerSupportSheet(context),
        ),
        const SizedBox(width: 8),
        const CartIconButton(circular: true),
      ],
    );
  }

  Widget _buildHeroGreetingAndLocation(BuildContext context) {
    final isUnset = widget.location.trim().isEmpty ||
        widget.location.trim() == 'Set delivery location';
    final displayName = widget.name.trim().isNotEmpty
        ? widget.name.trim().split(' ').first
        : 'there';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                button: true,
                label: isUnset
                    ? 'Set delivery location'
                    : 'Delivering to ${widget.location}. Tap to change',
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => const Address()),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 14,
                              color: AppTheme.primaryDark,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isUnset ? 'Set location' : 'Delivering to',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: AppTheme.primaryDark,
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isUnset ? 'Add delivery address' : widget.location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: isUnset
                                ? AppTheme.primaryDark
                                : AppTheme.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$_greeting, $displayName 👋',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                  letterSpacing: -0.4,
                  color: AppTheme.text,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Your health, our priority • Delivered with care',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.mutedText,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: AppTheme.isCompactWidth(context) ? 72 : 92,
          height: AppTheme.isCompactWidth(context) ? 72 : 92,
          child: Image.asset(
            AppAssets.shieldPlusPills,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }

  Widget _searchBar(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Search medicines, brands, generics',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: () => _navigateToSearch(autoFocus: true),
          child: Container(
            height: 52,
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: AppTheme.outlineBorder.withValues(alpha: 0.75),
              ),
              boxShadow: AppTheme.pillShadow,
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.search_rounded,
                  color: AppTheme.textSecondary,
                  size: 21,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Search medicines, brands, generics...',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppTheme.mutedText,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: AppTheme.primary,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDoorstepHeroBanner(BuildContext context) {
    final isCompact = AppTheme.isCompactWidth(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFEDF8FA), Color(0xFFD0EFF4)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFC9EAF0)),
        boxShadow: AppTheme.softCardShadow,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(isCompact ? 13 : 16, 15, 8, 14),
        child: Row(
          children: [
            Expanded(
              flex: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          size: 13,
                          color: AppTheme.primary,
                        ),
                        SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            'Fast & Reliable',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryDark,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Medicines\n',
                          style: TextStyle(
                            fontSize: isCompact ? 18 : 21,
                            height: 1.1,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.text,
                            letterSpacing: -0.4,
                          ),
                        ),
                        TextSpan(
                          text: 'at your ',
                          style: TextStyle(
                            fontSize: isCompact ? 17 : 20,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.text,
                            letterSpacing: -0.3,
                          ),
                        ),
                        TextSpan(
                          text: 'Doorstep',
                          style: TextStyle(
                            fontSize: isCompact ? 17 : 20,
                            height: 1.15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Order now and stay healthy!',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: () => _navigateToSearch(autoFocus: false),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.coralCta,
                      foregroundColor: Colors.white,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompact ? 11 : 14,
                        vertical: 9,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(22),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            'Shop Medicines',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: 5),
                        Icon(Icons.arrow_forward_rounded, size: 15),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              flex: isCompact ? 8 : 10,
              child: Image.asset(
                AppAssets.heroScooterRider,
                height: isCompact ? 106 : 138,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.moped_rounded,
                  size: 76,
                  color: AppTheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _browseByConcernHeader(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Flexible(
          child: Text(
            'Browse by Category',
            style: TextStyle(
              fontSize: 17.5,
              fontWeight: FontWeight.w800,
              color: AppTheme.text,
              letterSpacing: -0.3,
            ),
          ),
        ),
        TextButton(
          onPressed: () => _navigateToSearch(autoFocus: false),
          style: TextButton.styleFrom(
            foregroundColor: AppTheme.primary,
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'View all',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              SizedBox(width: 3),
              Icon(Icons.arrow_forward_rounded, size: 15),
            ],
          ),
        ),
      ],
    );
  }

  Widget _conditionRow() {
    final dynamicCats = MedicineCatalogService.buildCategories(
      _trendingMedicines,
      includeAllTile: false,
    ).take(4).toList();

    final tiles = <Widget>[
      for (final cat in dynamicCats)
        ConditionItem(
          icon: cat.icon,
          label: cat.label,
          iconColor: cat.iconColor,
          pastelBgColor: cat.pastelBgColor,
          visualKind: cat.visualKind,
          categoryName: cat.categoryQuery,
        ),
      if (dynamicCats.isEmpty)
        const ConditionItem(
          icon: Icons.medication_outlined,
          label: 'All Medicines',
          iconColor: AppTheme.primary,
          pastelBgColor: Color(0xFFE0F7FA),
          visualKind: CategoryVisualKind.allMedicines,
          categoryName: 'All',
        ),
      ConditionItem(
        icon: Icons.grid_view_rounded,
        label: 'More',
        iconColor: AppTheme.textSecondary,
        categoryName: 'All',
        isMoreTile: true,
        onTap: () => _navigateToSearch(autoFocus: false),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final useHorizontalScroll =
            constraints.maxWidth < 305 || AppTheme.textScale(context) > 1.3;
        if (useHorizontalScroll) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: List.generate(tiles.length, (i) {
                return Padding(
                  padding: EdgeInsets.only(right: i == tiles.length - 1 ? 0 : 10),
                  child: SizedBox(width: 72, child: tiles[i]),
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
                padding: EdgeInsets.only(right: i == tiles.length - 1 ? 0 : 6),
                child: tiles[i],
              ),
            );
          }),
        );
      },
    );
  }

  Widget _trendingHeader(BuildContext context) {
    return Row(
      children: [
        const Text(
          'Popular Medicines',
          style: TextStyle(
            fontSize: 17.5,
            fontWeight: FontWeight.w800,
            color: AppTheme.text,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFFFEFEA),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.local_fire_department_rounded,
                size: 13,
                color: Color(0xFFEA580C),
              ),
              SizedBox(width: 4),
              Text(
                'Most Ordered',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFC2410C),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _trendingRow() {
    if (_isLoadingTrending && _trendingMedicines.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 28),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_trendingMedicines.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.outlineBorder),
        ),
        child: Center(
          child: Column(
            children: [
              const Icon(
                Icons.inventory_2_outlined,
                color: Colors.grey,
                size: 36,
              ),
              const SizedBox(height: 8),
              const Text(
                'No medicines are available to show right now.',
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: _fetchTrending,
                child: const Text('Pull down or tap to refresh'),
              ),
            ],
          ),
        ),
      );
    }

    final textScale = AppTheme.textScale(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final cardWidth = (screenWidth * 0.41).clamp(146.0, 178.0);
    final cardHeight = 234 + (textScale - 1.0).clamp(0.0, 1.2) * 76;
    return SizedBox(
      height: cardHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _trendingMedicines.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final med = _trendingMedicines[index];
          return SizedBox(
            width: cardWidth,
            child: GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => MedicineDetail(medicine: med),
                ),
              ),
              child: TrendingCard(
                id: med.id,
                title: med.name,
                subtitle: med.tag ?? med.description,
                price: med.price,
                mrp: med.mrp,
                discountPercent: med.discountPercent,
                imageUrl: med.imageUrl,
                requiresPrescription: med.requiresPrescription,
                tag: med.requiresPrescription ? 'Rx' : 'OTC',
                tagColor: med.requiresPrescription
                    ? const Color(0xFFFEF3C7)
                    : const Color(0xFFE6F6F9),
                tagTextColor: med.requiresPrescription
                    ? const Color(0xFF92400E)
                    : AppTheme.primaryDark,
              ),
            ),
          );
        },
      ),
    );
  }
}
