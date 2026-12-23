import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../cart/providers/cart_notifier.dart';
import '../../core/models/medicine_model.dart';
import '../../core/models/cart_item.dart';
import '../cart/cart.dart';
import '../cart/cart_add_helper.dart';
import '../../core/theme.dart';
import '../../core/widgets/medicine_image.dart';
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim();

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: BackButton(
          color: AppTheme.text,
          onPressed: widget.onBack ?? () => Navigator.pop(context),
        ),
        title: Container(
          height: 48,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.outlineBorder),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primary.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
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
              hintText: 'Search medicines, brands, generics...',
              prefixIcon: const Icon(
                Icons.search,
                color: AppTheme.primary,
                size: 20,
              ),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_searchController.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: Colors.grey,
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
                    ),
                ],
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),
        actions: [
          Consumer<CartNotifier>(
            builder: (context, cart, child) => Stack(
              children: [
                IconButton(
                  tooltip: 'View cart',
                  icon: const Icon(
                    Icons.shopping_cart_outlined,
                    color: AppTheme.primary,
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => const Cart()),
                  ),
                ),
                if (cart.totalCount > 0)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${cart.totalCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      body: _buildBody(query),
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

  Widget _buildBrowseCategoriesView() {
    return RefreshIndicator(
      onRefresh: () => _loadDynamicCategories(forceRefresh: true),
      color: AppTheme.primary,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── 1. Quick Filter & Sort Strip ───────────────────────────────────
            SearchFilterQuickBar(
              state: _filterState,
              onOpenFilterSheet: _openFilterSheet,
              onOpenSortSheet: _openSortSheet,
              onStateChanged: _updateFilterState,
            ),
            const SizedBox(height: 20),

            // ── 2. Shop by Health Concern Header ───────────────────────────────
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.grid_view_rounded,
                    color: AppTheme.primary,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Browse by Health Concern',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.text,
                    letterSpacing: -0.2,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Padding(
              padding: EdgeInsets.only(left: 30),
              child: Text(
                'Browse prescription and over-the-counter medicines',
                style: TextStyle(color: AppTheme.mutedText, fontSize: 12),
              ),
            ),
            const SizedBox(height: 16),

            // ── 3. Dynamic 2-Column Health Category Grid ────────────────────
            if (_isLoadingCategories && _categories.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: CircularProgressIndicator(color: AppTheme.primary),
                ),
              )
            else if (_categoriesLoadFailed && _categories.isEmpty)
              Container(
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
            else
              GridView.builder(
                itemCount: _categories.length,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.45,
                ),
                itemBuilder: (context, index) {
                  final item = _categories[index];
                  return _buildClinicalCategoryCard(item);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildClinicalCategoryCard(DynamicMedicineCategory item) {
    return Semantics(
      button: true,
      label: '${item.label}, ${item.subtitle}',
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CategoryDetail(categoryName: item.categoryQuery),
            ),
          ),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppTheme.primary.withValues(alpha: 0.15),
                          width: 1,
                        ),
                      ),
                      child: Icon(
                        item.icon,
                        color: AppTheme.primaryDark,
                        size: 20,
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 11,
                      color: Color(0xFF94A3B8),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.text,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppTheme.mutedText,
                        height: 1.2,
                      ),
                    ),
                  ],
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
                  style: TextStyle(color: Colors.grey, fontSize: 11),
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
                                fontSize: 10,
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
                                fontSize: 10,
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
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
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
                    if (medicine.mrp.isNotEmpty) ...[
                      const SizedBox(width: 6),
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
                    ],
                    if (medicine.discount.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Text(
                        medicine.discount,
                        style: const TextStyle(
                          color: Colors.green,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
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
                            pack: medicine.tag ?? '1 Unit',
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
                style: const TextStyle(fontSize: 11, color: Colors.grey),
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
                    style: TextStyle(color: Colors.black54, fontSize: 11),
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
