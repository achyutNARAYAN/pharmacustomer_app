import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

import '../../core/constants/app_assets.dart';
import '../../core/models/medicine_model.dart';
import '../../core/models/cart_item.dart';
import '../../core/providers/wishlist_notifier.dart';
import '../cart/cart_add_helper.dart';
import '../../core/theme.dart';
import '../../core/widgets/atmospheric_background.dart';
import '../../core/widgets/cart_icon_button.dart';
import '../../core/widgets/circle_action_button.dart';
import '../../core/widgets/medicine_image.dart';
import '../../core/widgets/pharma_illustrations.dart';
import '../prescriptions/prescription_upload_sheet.dart';
import '../../core/services/api_service.dart';
import '../../core/services/medicine_catalog_service.dart';
import '../category/category_detail.dart';
import '../medicine/medicine_detail.dart';
import '../profile/providers/profile_notifier.dart';
import '../prescriptions/prescription_review.dart';
import 'models/search_filter_state.dart';
import 'widgets/search_filter_sheet.dart';

class Search extends StatefulWidget {
  final VoidCallback? onBack;
  final bool autoFocus;
  const Search({super.key, this.onBack, this.autoFocus = false});

  @override
  State<Search> createState() => _SearchState();
}

class _SearchState extends State<Search> {
  final TextEditingController _searchController = TextEditingController();
  final PageController _bannerController = PageController();
  final ScrollController _browseScrollController = ScrollController();
  final GlobalKey _categoriesSectionKey = GlobalKey();
  Timer? _debounceTimer;
  int _searchRequestId = 0;
  SearchFilterState _filterState = const SearchFilterState();
  List<Medicine> _liveMedicines = [];
  List<DynamicMedicineCategory> _categories = [];
  bool _isLoadingCategories = false;
  bool _categoriesLoadFailed = false;
  bool _isSearching = false;
  bool _searchFailed = false;
  String? _lastCompletedQuery;

  @override
  void initState() {
    super.initState();
    final cached = MedicineCatalogService.getCachedMedicines();
    if (cached.isNotEmpty) {
      _categories = MedicineCatalogService.buildCategories(cached);
    }
    _loadDynamicCategories();
  }

  Future<void> _loadDynamicCategories({bool forceRefresh = false}) async {
    if (_categories.isEmpty || forceRefresh) {
      setState(() {
        _isLoadingCategories = true;
        _categoriesLoadFailed = false;
      });
    }
    try {
      final medicines = await MedicineCatalogService.getAllMedicines(
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _categories = MedicineCatalogService.buildCategories(medicines);
        _categoriesLoadFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _categoriesLoadFailed = _categories.isEmpty);
    } finally {
      if (mounted) {
        setState(() => _isLoadingCategories = false);
      }
    }
  }

  void _onSearchChanged(String val) {
    _debounceTimer?.cancel();
    final trimmed = val.trim();
    if (trimmed.isEmpty) {
      _searchRequestId++;
      if (_filterState.hasActiveFiltersOrSort) {
        setState(() {
          _liveMedicines = [];
          _isSearching = true;
          _searchFailed = false;
          _lastCompletedQuery = null;
        });
        _fetchLiveMedicines('');
      } else {
        setState(() {
          _liveMedicines = [];
          _isSearching = false;
          _searchFailed = false;
          _lastCompletedQuery = null;
        });
      }
      return;
    }
    setState(() => _isSearching = true);
    _debounceTimer = Timer(const Duration(milliseconds: 350), () {
      _fetchLiveMedicines(trimmed);
    });
  }

  Future<void> _fetchLiveMedicines(String query) async {
    final currentRequestId = ++_searchRequestId;
    setState(() => _isSearching = true);
    try {
      final List<Medicine> parsed;
      if (query.isEmpty) {
        parsed = await MedicineCatalogService.getAllMedicines();
      } else {
        final items = await ApiService.searchMedicines(
          search: query,
          limit: 100,
        );
        parsed = items.map((m) => Medicine.fromJson(m)).toList();
      }
      if (mounted && currentRequestId == _searchRequestId) {
        setState(() {
          _liveMedicines = parsed;
          _lastCompletedQuery = query;
          _searchFailed = false;
        });
        if (query.trim().length >= 2) {
          try {
            context.read<CustomerPreferencesNotifier?>()?.recordSearch(query);
          } catch (_) {}
        }
      }
    } catch (_) {
      if (mounted && currentRequestId == _searchRequestId) {
        setState(() {
          _lastCompletedQuery = query;
          _searchFailed = true;
        });
      }
    } finally {
      if (mounted && currentRequestId == _searchRequestId) {
        setState(() => _isSearching = false);
      }
    }
  }

  void _updateFilterState(SearchFilterState nextState) {
    final query = _searchController.text.trim();
    setState(() => _filterState = nextState);
    if (query.isEmpty &&
        nextState.hasActiveFiltersOrSort &&
        _lastCompletedQuery != '' &&
        !_isSearching) {
      _fetchLiveMedicines('');
    }
  }

  Future<void> _openFilterSheet() async {
    final fallbackCategories = _categories
        .map((c) => c.categoryQuery)
        .where((c) => c.toLowerCase() != 'all')
        .toList();
    final updated = await showSearchFilterSheet(
      context,
      initialState: _filterState,
      medicines: _liveMedicines,
      fallbackCategories: fallbackCategories,
    );
    if (updated != null && mounted) {
      _updateFilterState(updated);
    }
  }

  Future<void> _openSortSheet() async {
    final selectedSort = await showSearchSortSheet(
      context,
      currentSort: _filterState.sortBy,
    );
    if (selectedSort != null && mounted) {
      _updateFilterState(_filterState.copyWith(sortBy: selectedSort));
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    _bannerController.dispose();
    _browseScrollController.dispose();
    super.dispose();
  }

  Future<void> _openPrescriptionUpload() async {
    final file = await showPrescriptionUploadSheet(context);
    if (file == null || !mounted) return;
    final name = context.read<ProfileNotifier?>()?.name;
    await Navigator.push<Object?>(
      context,
      MaterialPageRoute<Object?>(
        builder: (_) => PrescriptionReview(
          file: file,
          patientName: name?.isNotEmpty == true ? name! : 'Customer',
        ),
      ),
    );
  }

  void _runQuickSearch(String term) {
    _debounceTimer?.cancel();
    _searchController.text = term;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: term.length),
    );
    _fetchLiveMedicines(term);
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim();

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          const AtmosphericHeaderBackdrop(height: 220),
          SafeArea(
            bottom: false,
            child: AppTheme.constrainWidth(
              Column(
                children: [
                  _buildTopSearchHeader(context),
                  Expanded(child: _buildBody(query)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopSearchHeader(BuildContext context) {
    final hPad = AppTheme.horizontalPadding(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 8),
      child: Row(
        children: [
          CircleActionButton(
            icon: Icons.arrow_back_ios_new_rounded,
            tooltip: 'Back',
            size: 40,
            iconSize: 18,
            onTap: widget.onBack ?? () => Navigator.pop(context),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 46,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: AppTheme.outlineBorder.withValues(alpha: 0.75),
                ),
                boxShadow: AppTheme.pillShadow,
              ),
              child: TextField(
                controller: _searchController,
                autofocus: widget.autoFocus,
                onChanged: _onSearchChanged,
                onSubmitted: (val) {
                  _debounceTimer?.cancel();
                  final trimmed = val.trim();
                  if (trimmed.isNotEmpty) {
                    _fetchLiveMedicines(trimmed);
                  } else if (_filterState.hasActiveFiltersOrSort) {
                    _fetchLiveMedicines('');
                  } else {
                    setState(() {
                      _liveMedicines = [];
                      _isSearching = false;
                      _lastCompletedQuery = null;
                      _searchFailed = false;
                    });
                  }
                },
                decoration: InputDecoration(
                  hintText: 'Search medicines, brands...',
                  hintStyle: const TextStyle(
                    fontSize: 13.5,
                    color: AppTheme.mutedText,
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AppTheme.textSecondary,
                    size: 20,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: AppTheme.mutedText,
                          ),
                          onPressed: () {
                            _debounceTimer?.cancel();
                            _searchController.clear();
                            if (_filterState.hasActiveFiltersOrSort) {
                              setState(() {
                                _liveMedicines = [];
                                _isSearching = true;
                                _lastCompletedQuery = null;
                                _searchFailed = false;
                              });
                              _fetchLiveMedicines('');
                            } else {
                              setState(() {
                                _liveMedicines = [];
                                _isSearching = false;
                                _lastCompletedQuery = null;
                                _searchFailed = false;
                              });
                            }
                          },
                        )
                      : null,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 11),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          const CartIconButton(circular: true),
        ],
      ),
    );
  }

  Widget _buildBody(String query) {
    if (query.isEmpty && !_filterState.hasActiveFiltersOrSort) {
      return _buildBrowseCategoriesView();
    }
    if (_isSearching || _lastCompletedQuery != query) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      );
    }
    if (_searchFailed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Could not load search results. Check your connection and try again.',
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => _fetchLiveMedicines(query),
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    if (_liveMedicines.isEmpty) {
      return _buildNotFoundView(query);
    }
    final filteredMedicines = applySearchFiltersAndSort(
      _liveMedicines,
      _filterState,
    );
    if (filteredMedicines.isEmpty) {
      return _buildNoFilterMatchView(query);
    }
    return _buildSearchResultsView(query, filteredMedicines);
  }

  // ── Browse categories ─────────────────────────────────────────────────────

  List<String> _popularSearchTerms(BuildContext context) {
    CustomerPreferencesNotifier? prefs;
    try {
      prefs = context.watch<CustomerPreferencesNotifier>();
    } catch (_) {}

    final cached = MedicineCatalogService.getCachedMedicines();
    final defaults = [
      'Dolo 650',
      'Augmentin',
      'Crocin',
      'Pantocid',
      'Neurobion',
    ];
    final combined = <String>[
      ...(prefs?.recentSearches ?? const <String>[]),
      for (final med in cached.take(6)) med.name,
      ...defaults,
    ];
    final seen = <String>{};
    final result = <String>[];
    for (final raw in combined) {
      final clean = raw.trim();
      if (clean.isEmpty) continue;
      final short = clean.split(' ').take(2).join(' ');
      if (seen.add(short.toLowerCase())) {
        result.add(short);
        if (result.length >= 6) break;
      }
    }
    return result;
  }

  Widget _buildBrowseCategoriesView() {
    final popularTerms = _popularSearchTerms(context);
    final hPad = AppTheme.horizontalPadding(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final textScale = AppTheme.textScale(context);
    final gridCols = screenWidth < 305 ? 1 : (screenWidth >= 640 ? 3 : 2);

    return RefreshIndicator(
      onRefresh: () => _loadDynamicCategories(forceRefresh: true),
      color: AppTheme.primary,
      child: SingleChildScrollView(
        controller: _browseScrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── 1. Quick Filter & Sort Strip ──────────────────────────────
            SearchFilterQuickBar(
              state: _filterState,
              onOpenFilterSheet: _openFilterSheet,
              onOpenSortSheet: _openSortSheet,
              onStateChanged: _updateFilterState,
            ),
            const SizedBox(height: 16),

            // ── 2. Browse by Health Concern Hero Carousel ─────────────────
            _buildHeroCarousel(),
            const SizedBox(height: 10),
            Center(
              child: SmoothPageIndicator(
                controller: _bannerController,
                count: 3,
                effect: const ExpandingDotsEffect(
                  activeDotColor: AppTheme.primaryDark,
                  dotColor: Color(0xFFC5DEE4),
                  dotHeight: 6,
                  dotWidth: 6,
                  expansionFactor: 3.0,
                  spacing: 5,
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ── 3. Dynamic 2-Column Health Category Grid ──────────────────
            Container(
              key: _categoriesSectionKey,
              child: _isLoadingCategories && _categories.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: CircularProgressIndicator(color: AppTheme.primary),
                      ),
                    )
                  : _categoriesLoadFailed && _categories.isEmpty
                  ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.cloud_off_rounded,
                            color: AppTheme.mutedText,
                            size: 32,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Could not load categories from catalogue.',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppTheme.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () =>
                                _loadDynamicCategories(forceRefresh: true),
                            child: const Text('Tap to retry'),
                          ),
                        ],
                      ),
                    )
                  : GridView.builder(
                      itemCount: _categories.length,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: gridCols,
                        mainAxisSpacing: 11,
                        crossAxisSpacing: 11,
                        mainAxisExtent: 84 +
                            (textScale - 1.0).clamp(0.0, 1.2) * 48,
                      ),
                      itemBuilder: (context, index) {
                        final item = _categories[index];
                        return _buildClinicalCategoryCard(item);
                      },
                    ),
            ),
            const SizedBox(height: 18),

            // ── 4. Upload Prescription Promo Card ─────────────────────────
            _buildUploadPrescriptionCard(),
            const SizedBox(height: 20),

            // ── 5. Popular Searches Strip ─────────────────────────────────
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Popular Searches',
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.text,
                    letterSpacing: -0.2,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const CategoryDetail(categoryName: 'All'),
                    ),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.primary,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
                      Icon(Icons.arrow_forward_rounded, size: 15),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: popularTerms
                    .map(
                      (term) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(22),
                            onTap: () => _runQuickSearch(term),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                  color: AppTheme.outlineBorder
                                      .withValues(alpha: 0.85),
                                ),
                                boxShadow: AppTheme.pillShadow,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.search_rounded,
                                    size: 15,
                                    color: AppTheme.mutedText,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    term,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.text,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroCarousel() {
    final slides = [
      (
        pill: 'Your Health, Our Priority',
        pillIcon: Icons.favorite_rounded,
        pillIconColor: const Color(0xFF16A34A),
        headlineTop: 'Browse by',
        headlineAccent: 'Health Concern',
        subtitle: 'Find the right medicines, faster!',
        ctaLabel: 'Explore Categories',
        asset: AppAssets.bottleShieldHero,
        onTap: () {
          final ctx = _categoriesSectionKey.currentContext;
          if (ctx != null) {
            Scrollable.ensureVisible(
              ctx,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
            );
          }
        },
      ),
      (
        pill: 'Pharmacist Verified',
        pillIcon: Icons.verified_rounded,
        pillIconColor: AppTheme.primary,
        headlineTop: 'Order with',
        headlineAccent: 'Your Prescription',
        subtitle: 'Quick verification before dispensing',
        ctaLabel: 'Upload Rx',
        asset: AppAssets.rxClipboard,
        onTap: _openPrescriptionUpload,
      ),
      (
        pill: 'Fast Doorstep Delivery',
        pillIcon: Icons.bolt_rounded,
        pillIconColor: const Color(0xFFF59E0B),
        headlineTop: '100% Genuine',
        headlineAccent: 'Medicines & Care',
        subtitle: 'Browse our complete pharmacy catalogue',
        ctaLabel: 'Browse All',
        asset: AppAssets.heroScooterRider,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => const CategoryDetail(categoryName: 'All'),
          ),
        ),
      ),
    ];

    final textScale = AppTheme.textScale(context);
    final isCompact = AppTheme.isCompactWidth(context);
    final carouselHeight =
        (isCompact ? 174.0 : 182.0) + (textScale - 1.0).clamp(0.0, 1.5) * 90;

    return SizedBox(
      height: carouselHeight,
      child: PageView.builder(
        controller: _bannerController,
        itemCount: slides.length,
        itemBuilder: (context, index) {
          final s = slides[index];
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            padding: EdgeInsets.fromLTRB(isCompact ? 13 : 16, 13, 8, 13),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFEAF8FA), Color(0xFFC5ECF1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0xFFBFE6EC)),
              boxShadow: AppTheme.softCardShadow,
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 13,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                s.pill,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primaryDark,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(s.pillIcon, size: 12, color: s.pillIconColor),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s.headlineTop,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.text,
                          height: 1.1,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        s.headlineAccent,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primaryDark,
                          height: 1.15,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton(
                        onPressed: s.onTap,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryDark,
                          foregroundColor: Colors.white,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(s.ctaLabel),
                            const SizedBox(width: 4),
                            const Icon(Icons.arrow_forward_rounded, size: 14),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 9,
                  child: Image.asset(
                    s.asset,
                    height: 126,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.medical_services_rounded,
                      size: 64,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildUploadPrescriptionCard() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow =
            constraints.maxWidth < 315 || AppTheme.textScale(context) > 1.3;
        final cta = ElevatedButton(
          onPressed: _openPrescriptionUpload,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryDark,
            foregroundColor: Colors.white,
            minimumSize: Size(isNarrow ? double.infinity : 0, 40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
              Text('Upload'),
              SizedBox(width: 4),
              Icon(Icons.arrow_forward_rounded, size: 15),
            ],
          ),
        );

        final headerRow = Row(
          children: [
            SizedBox(
              width: isNarrow ? 52 : 62,
              height: isNarrow ? 52 : 62,
              child: Image.asset(
                AppAssets.rxClipboard,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Icon(
                  Icons.receipt_long_rounded,
                  size: 42,
                  color: AppTheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDDF5EB),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Quick & Easy',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  const Text(
                    'Upload Prescription',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Get your medicines with ease',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (!isNarrow) ...[const SizedBox(width: 8), cta],
          ],
        );

        return Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFE7F7F9), Color(0xFFCDEFF3)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFC2E8EE)),
            boxShadow: AppTheme.softCardShadow,
          ),
          child: isNarrow
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [headerRow, const SizedBox(height: 10), cta],
                )
              : headerRow,
        );
      },
    );
  }

  Widget _buildClinicalCategoryCard(DynamicMedicineCategory item) {
    return Semantics(
      button: true,
      label: '${item.label}, ${item.subtitle}',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) => CategoryDetail(categoryName: item.categoryQuery),
            ),
          ),
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: AppTheme.outlineBorder.withValues(alpha: 0.75),
              ),
              boxShadow: AppTheme.softCardShadow,
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: item.pastelBgColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Category3DIcon(kind: item.visualKind, size: 28),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.text,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.mutedText,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppTheme.primaryDark,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchResultsView(
    String query,
    List<Medicine> filteredMedicines,
  ) {
    final isFiltered =
        _filterState.hasFilters &&
        filteredMedicines.length != _liveMedicines.length;
    final headerCountText = query.isEmpty
        ? 'Showing ${filteredMedicines.length} medicines'
        : (isFiltered
              ? 'Showing ${filteredMedicines.length} of ${_liveMedicines.length} medicines for'
              : 'Showing ${filteredMedicines.length} medicines for');

    return RefreshIndicator(
      onRefresh: () => _fetchLiveMedicines(query),
      color: AppTheme.primary,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headerCountText,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: AppTheme.text,
                  ),
                ),
                Text(
                  query.isEmpty ? 'Filtered Catalogue' : query,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: AppTheme.text,
                  ),
                ),
                const Text(
                  'Availability depends on your delivery location',
                  style: TextStyle(color: AppTheme.mutedText, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            const SizedBox(height: 12),
            SearchFilterQuickBar(
              state: _filterState,
              onOpenFilterSheet: _openFilterSheet,
              onOpenSortSheet: _openSortSheet,
              onStateChanged: _updateFilterState,
            ),
            const SizedBox(height: 16),
            ...filteredMedicines.map(
              (med) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildMedicineCard(
                  medicine: med,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MedicineDetail(medicine: med),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMedicineCard({
    required Medicine medicine,
    String? footer,
    VoidCallback? onTap,
  }) {
    final parsedPrice =
        double.tryParse(medicine.price.replaceAll('₹', '').trim()) ?? 0.0;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 70,
                  height: 70,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: MedicineImage(
                      imageUrl: medicine.imageUrl,
                      medicineCode: medicine.medicineCode,
                      id: medicine.id,
                      name: medicine.name,
                      fit: BoxFit.contain,
                      fallbackIcon: Icons.medication,
                      fallbackIconSize: 36,
                    ),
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
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: medicine.requiresPrescription
                                  ? Colors.red.shade50
                                  : Colors.green.shade50,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              medicine.badge.isNotEmpty
                                  ? medicine.badge
                                  : (medicine.requiresPrescription
                                        ? 'Rx Required'
                                        : 'OTC'),
                              style: TextStyle(
                                fontSize: 12,
                                color: medicine.requiresPrescription
                                    ? Colors.red.shade700
                                    : Colors.green.shade700,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: medicine.isAvailable
                                  ? AppTheme.successBg
                                  : AppTheme.mutedBg,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              medicine.isAvailable ? 'In Stock' : 'Out of Stock',
                              style: TextStyle(
                                fontSize: 12,
                                color: medicine.isAvailable
                                    ? AppTheme.successText
                                    : AppTheme.mutedText,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        medicine.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: AppTheme.text,
                        ),
                      ),
                      Text(
                        medicine.description,
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        medicine.price.startsWith('₹')
                            ? medicine.price
                            : '₹${medicine.price}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppTheme.text,
                        ),
                      ),
                      if (medicine.mrp.isNotEmpty)
                        Text(
                          medicine.mrp.startsWith('₹')
                              ? medicine.mrp
                              : '₹${medicine.mrp}',
                          style: const TextStyle(
                            decoration: TextDecoration.lineThrough,
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      if (medicine.discount.isNotEmpty)
                        Text(
                          medicine.discount,
                          style: const TextStyle(
                            color: Colors.green,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: medicine.isAvailable
                      ? () => addMedicineToCartWithFeedback(
                          context,
                          CartItem(
                            id:
                                medicine.id ??
                                medicine.medicineCode ??
                                'search_${medicine.name}',
                            name: medicine.name,
                            pack: medicine.tag ?? '',
                            price: parsedPrice,
                            requiresPrescription: medicine.requiresPrescription,
                          ),
                        )
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: medicine.isAvailable
                        ? Colors.teal.shade50
                        : AppTheme.mutedBg,
                    foregroundColor: medicine.isAvailable
                        ? AppTheme.primary
                        : AppTheme.mutedText,
                    disabledBackgroundColor: AppTheme.mutedBg,
                    disabledForegroundColor: AppTheme.mutedText,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    minimumSize: const Size(80, 36),
                  ),
                  child: Text(
                    medicine.isAvailable ? '+ Add' : 'Out of Stock',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            if (footer != null) ...[
              const SizedBox(height: 6),
              Text(
                footer,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Not found ─────────────────────────────────────────────────────────────

  Widget _buildNotFoundView(String query) {
    return RefreshIndicator(
      onRefresh: () => _fetchLiveMedicines(query),
      color: AppTheme.primary,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 16),
            Stack(
              alignment: Alignment.topRight,
              children: [
                Container(
                  width: 70,
                  height: 70,
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.manage_search,
                    size: 36,
                    color: AppTheme.primary,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    color: Colors.red,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.priority_high,
                    color: Colors.white,
                    size: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'No matching medicines found',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: AppTheme.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Try a different medicine name or browse the full catalogue.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.teal.shade50.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.teal.shade100),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Upload Prescription & Pharmacist Will Source It',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: AppTheme.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Upload a prescription for pharmacist review. Availability will be checked before dispensing.',
                    style: TextStyle(color: Colors.black54, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final file = await showPrescriptionUploadSheet(context);
                      if (file == null || !context.mounted) return;
                      final name = context.read<ProfileNotifier?>()?.name;
                      await Navigator.push<Object?>(
                        context,
                        MaterialPageRoute<Object?>(
                          builder: (_) => PrescriptionReview(
                            file: file,
                            patientName: name?.isNotEmpty == true
                                ? name!
                                : 'Customer',
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.camera_alt_outlined, size: 16),
                    label: const Text('Upload Prescription Now'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      minimumSize: const Size(double.infinity, 40),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const CategoryDetail(categoryName: 'All'),
                  ),
                ),
                icon: const Icon(Icons.category_outlined),
                label: const Text('Browse Full Medicine Catalogue'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 46),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── No filter match ───────────────────────────────────────────────────────

  Widget _buildNoFilterMatchView(String query) {
    return RefreshIndicator(
      onRefresh: () => _fetchLiveMedicines(query),
      color: AppTheme.primary,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SearchFilterQuickBar(
              state: _filterState,
              onOpenFilterSheet: _openFilterSheet,
              onOpenSortSheet: _openSortSheet,
              onStateChanged: _updateFilterState,
            ),
            const SizedBox(height: 24),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Column(
                children: [
                  Icon(Icons.filter_alt_off, size: 48, color: AppTheme.primary),
                  SizedBox(height: 12),
                  Text(
                    'No Medicines Match These Exact Filters',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: AppTheme.text,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Try clearing one or more filters or searching by a different generic molecule.',
                    style: TextStyle(color: Colors.grey, fontSize: 12),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _updateFilterState(_filterState.resetAll()),
                icon: const Icon(Icons.refresh),
                label: const Text('Reset All Filters'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 46),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
