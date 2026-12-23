import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core/models/medicine_model.dart';
import '../cart/providers/cart_notifier.dart';
import '../../core/services/medicine_catalog_service.dart';
import '../../core/storage/key_value_store.dart';
import '../../core/widgets/cart_icon_button.dart';
import '../../core/widgets/customer_support_sheet.dart';
import 'search.dart';
import '../cart/address.dart';
import '../medicine/medicine_detail.dart';
import 'widgets/condition_item.dart';
import 'widgets/prescription_banner.dart';
import 'widgets/trending_card.dart';

class Home extends StatefulWidget {
  final String name;
  final String location;
  final ValueChanged<PlatformFile>? onPrescriptionUpload;

  const Home({
    super.key,
    required this.name,
    this.location = 'Set delivery location',
    this.onPrescriptionUpload,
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

  // ── Time-of-day greeting ───────────────────────────────────────────────────
  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: _buildAppBar(),
      body: RefreshIndicator(
        onRefresh: _handleRefresh,
        color: AppTheme.primary,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _welcomeRow(context),
              const SizedBox(height: 14),
              _locationChip(context),
              const SizedBox(height: 16),
              _searchBar(context),
              const SizedBox(height: 22),
              PrescriptionBanner(onUploadSelected: widget.onPrescriptionUpload),
              const SizedBox(height: 28),
              _browseByConcernHeader(context),
              const SizedBox(height: 14),
              _conditionRow(),
              const SizedBox(height: 28),
              _trendingHeader(context),
              const SizedBox(height: 14),
              _trendingRow(),
            ],
          ),
        ),
      ),
    );
  }

  // ── AppBar ────────────────────────────────────────────────────────────────

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      automaticallyImplyLeading: false,
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppTheme.primary,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.local_pharmacy_outlined,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'PharmaCustomer',
                maxLines: 1,
                style: TextStyle(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.support_agent_rounded),
          tooltip: 'Help & Support',
          onPressed: () => showCustomerSupportSheet(context),
        ),
        const CartIconButton(),
        const SizedBox(width: 4),
      ],
    );
  }

  // ── Section builders ───────────────────────────────────────────────────────

  Widget _welcomeRow(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'WELCOME BACK',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: AppTheme.mutedText,
            letterSpacing: 1,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$_greeting, ${widget.name}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(fontSize: 20, height: 1.15),
        ),
      ],
    );
  }

  Widget _locationChip(BuildContext context) {
    final isUnset = widget.location.trim().isEmpty ||
        widget.location.trim() == 'Set delivery location';

    return Semantics(
      button: true,
      label: isUnset
          ? 'Set delivery location'
          : 'Delivering to ${widget.location}. Tap to change',
      child: Material(
        color: isUnset ? AppTheme.primaryContainer : Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const Address()),
            );
          },
          child: ExcludeSemantics(
            child: Container(
              constraints: const BoxConstraints(minHeight: 50),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isUnset ? AppTheme.primary : AppTheme.outlineBorder,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isUnset
                        ? Icons.add_location_alt_outlined
                        : Icons.location_on_rounded,
                    size: 20,
                    color: AppTheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isUnset ? 'Set delivery location' : 'Delivering to',
                          style: TextStyle(
                            fontSize: isUnset ? 13 : 12,
                            fontWeight:
                                isUnset ? FontWeight.w700 : FontWeight.w600,
                            color: isUnset
                                ? AppTheme.primaryDark
                                : AppTheme.mutedText,
                          ),
                        ),
                        if (!isUnset)
                          Text(
                            widget.location,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.text,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: AppTheme.primaryDark,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _searchBar(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const Search(autoFocus: true)),
      ),
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.outlineBorder),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
            ),
          ],
        ),
        child: Row(
          children: [
            const Icon(Icons.search, color: AppTheme.primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Search medicines, brands, generics...',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppTheme.mutedText, fontSize: 14),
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
        Flexible(
          child: Text(
            'Browse by Condition',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        TextButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const Search()),
          ),
          child: const Text(
            'View all  ›',
            style: TextStyle(
              color: AppTheme.primary,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }

  Widget _conditionRow() {
    final dynamicCats = MedicineCatalogService.buildCategories(
      _trendingMedicines,
      includeAllTile: false,
    ).take(3).toList();

    return Row(
      children: [
        for (final cat in dynamicCats) ...[
          Expanded(
            child: ConditionItem(
              icon: cat.icon,
              label: cat.label,
              iconColor: cat.iconColor,
              categoryName: cat.categoryQuery,
            ),
          ),
          const SizedBox(width: 8),
        ],
        const Expanded(
          child: ConditionItem(
            icon: Icons.category_outlined,
            label: 'All Meds',
            iconColor: AppTheme.primary,
            categoryName: 'All',
          ),
        ),
      ],
    );
  }

  Widget _trendingHeader(BuildContext context) => Text(
    'Popular medicines',
    style: Theme.of(context).textTheme.headlineSmall,
  );

  Widget _trendingRow() {
    if (_isLoadingTrending && _trendingMedicines.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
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
          borderRadius: BorderRadius.circular(16),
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

    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final cardHeight = 240 + (textScale - 1.0).clamp(0.0, 1.0) * 64;
    return SizedBox(
      height: cardHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _trendingMedicines.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final med = _trendingMedicines[index];
          return SizedBox(
            width: 180,
            child: GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MedicineDetail(medicine: med),
                ),
              ),
              child: TrendingCard(
                id: med.id,
                title: med.name,
                subtitle: med.tag ?? med.description,
                price: '₹${med.price}',
                imageUrl: med.imageUrl,
                requiresPrescription: med.requiresPrescription,
                tag: med.requiresPrescription ? 'Rx' : 'OTC',
                tagColor: med.requiresPrescription
                    ? Colors.amber.shade50
                    : Colors.teal.shade50,
                tagTextColor: med.requiresPrescription
                    ? Colors.amber.shade900
                    : Colors.teal.shade800,
              ),
            ),
          );
        },
      ),
    );
  }
}
