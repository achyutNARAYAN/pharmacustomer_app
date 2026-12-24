import 'package:flutter/material.dart';

import '../../../core/models/medicine_model.dart';
import '../../../core/theme.dart';
import '../models/search_filter_state.dart';

/// Horizontal quick-access strip for Search filters and sorting.
class SearchFilterQuickBar extends StatelessWidget {
  final SearchFilterState state;
  final VoidCallback onOpenFilterSheet;
  final VoidCallback onOpenSortSheet;
  final ValueChanged<SearchFilterState> onStateChanged;

  const SearchFilterQuickBar({
    super.key,
    required this.state,
    required this.onOpenFilterSheet,
    required this.onOpenSortSheet,
    required this.onStateChanged,
  });

  String _priceChipLabel() {
    final minP = state.minPricePaise;
    final maxP = state.maxPricePaise;
    if (minP == null && maxP != null) {
      return 'Under ${formatPaiseCompact(maxP)}';
    }
    if (minP != null && maxP == null) {
      return 'Above ${formatPaiseCompact(minP)}';
    }
    if (minP != null && maxP != null) {
      return '${formatPaiseCompact(minP)} – ${formatPaiseCompact(maxP)}';
    }
    return 'Under ₹100';
  }

  @override
  Widget build(BuildContext context) {
    final filterCount = state.activeFilterCount;
    final isSorted = state.sortBy != SearchSortOption.relevance;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          _QuickPill(
            key: const Key('search_filters_button'),
            icon: Icons.tune_rounded,
            label: filterCount > 0 ? 'Filters ($filterCount)' : 'Filters',
            selected: filterCount > 0,
            onTap: onOpenFilterSheet,
          ),
          const SizedBox(width: 8),
          _QuickPill(
            key: const Key('search_sort_button'),
            icon: Icons.swap_vert_rounded,
            trailingIcon: Icons.keyboard_arrow_down_rounded,
            label: isSorted ? state.sortBy.label : 'Sort',
            selected: isSorted,
            onTap: onOpenSortSheet,
          ),
          const SizedBox(width: 8),
          _QuickPill(
            key: const Key('quick_filter_in_stock'),
            leadingDotColor: const Color(0xFF16A34A),
            label: 'In Stock',
            selected: state.availableOnly,
            onTap: () => onStateChanged(
              state.copyWith(availableOnly: !state.availableOnly),
            ),
          ),
          const SizedBox(width: 8),
          _QuickPill(
            key: const Key('quick_filter_otc'),
            label: 'OTC',
            selected: state.prescription == PrescriptionFilter.otcOnly,
            onTap: () => onStateChanged(
              state.copyWith(
                prescription: state.prescription == PrescriptionFilter.otcOnly
                    ? PrescriptionFilter.all
                    : PrescriptionFilter.otcOnly,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _QuickPill(
            key: const Key('quick_filter_rx'),
            label: 'Rx Required',
            selected: state.prescription == PrescriptionFilter.rxOnly,
            onTap: () => onStateChanged(
              state.copyWith(
                prescription: state.prescription == PrescriptionFilter.rxOnly
                    ? PrescriptionFilter.all
                    : PrescriptionFilter.rxOnly,
              ),
            ),
          ),
          const SizedBox(width: 8),
          _QuickPill(
            key: const Key('quick_filter_price'),
            label: _priceChipLabel(),
            trailingIcon: state.hasPriceFilter ? Icons.close_rounded : null,
            selected: state.hasPriceFilter,
            onTap: () {
              if (state.hasPriceFilter) {
                onStateChanged(
                  state.copyWith(clearMinPrice: true, clearMaxPrice: true),
                );
              } else {
                onStateChanged(
                  state.copyWith(clearMinPrice: true, maxPricePaise: 10000),
                );
              }
            },
          ),
          for (final category in state.categories) ...[
            const SizedBox(width: 8),
            _QuickPill(
              label: category,
              trailingIcon: Icons.close_rounded,
              selected: true,
              onTap: () {
                final next = Set<String>.from(state.categories)
                  ..remove(category);
                onStateChanged(state.copyWith(categories: next));
              },
            ),
          ],
          if (state.hasActiveFiltersOrSort) ...[
            const SizedBox(width: 8),
            TextButton(
              key: const Key('quick_filter_reset'),
              onPressed: () => onStateChanged(state.resetAll()),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                foregroundColor: AppTheme.primaryDark,
              ),
              child: const Text(
                'Reset',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _QuickPill extends StatelessWidget {
  final IconData? icon;
  final IconData? trailingIcon;
  final Color? leadingDotColor;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _QuickPill({
    super.key,
    this.icon,
    this.trailingIcon,
    this.leadingDotColor,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = selected ? AppTheme.primaryContainer : Colors.white;
    final borderColor = selected
        ? AppTheme.primary
        : AppTheme.outlineBorder.withValues(alpha: 0.85);
    final fgColor = selected ? AppTheme.primaryDark : AppTheme.textSecondary;

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: borderColor),
            boxShadow: selected ? null : AppTheme.pillShadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leadingDotColor != null) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: leadingDotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              if (icon != null) ...[
                Icon(icon, size: 15, color: fgColor),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: fgColor,
                ),
              ),
              if (trailingIcon != null) ...[
                const SizedBox(width: 4),
                Icon(trailingIcon, size: 15, color: fgColor),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a compact bottom sheet to select sort ordering.
Future<SearchSortOption?> showSearchSortSheet(
  BuildContext context, {
  required SearchSortOption currentSort,
}) {
  return showModalBottomSheet<SearchSortOption>(
    context: context,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
              const Text(
                'Sort By',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.text,
                ),
              ),
              const SizedBox(height: 8),
              ...SearchSortOption.values.map((option) {
                final isSelected = option == currentSort;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(
                    option.label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected ? AppTheme.primaryDark : AppTheme.text,
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(Icons.check_circle, color: AppTheme.primary)
                      : const Icon(
                          Icons.radio_button_unchecked,
                          color: AppTheme.textDisabled,
                        ),
                  onTap: () => Navigator.pop(ctx, option),
                );
              }),
            ],
          ),
        ),
      );
    },
  );
}

/// Shows the full Filters & Sort modal bottom sheet.
Future<SearchFilterState?> showSearchFilterSheet(
  BuildContext context, {
  required SearchFilterState initialState,
  required List<Medicine> medicines,
  required List<String> fallbackCategories,
}) {
  return showModalBottomSheet<SearchFilterState>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _SearchFilterSheetBody(
      initialState: initialState,
      medicines: medicines,
      fallbackCategories: fallbackCategories,
    ),
  );
}

class _SearchFilterSheetBody extends StatefulWidget {
  final SearchFilterState initialState;
  final List<Medicine> medicines;
  final List<String> fallbackCategories;

  const _SearchFilterSheetBody({
    required this.initialState,
    required this.medicines,
    required this.fallbackCategories,
  });

  @override
  State<_SearchFilterSheetBody> createState() => _SearchFilterSheetBodyState();
}

class _SearchFilterSheetBodyState extends State<_SearchFilterSheetBody> {
  late SearchFilterState _draft;
  late final List<String> _categories;
  late final int _sliderMaxPaise;

  static const _pricePresets = <({String label, int? min, int? max})>[
    (label: 'Under ₹100', min: null, max: 10000),
    (label: '₹100 – ₹500', min: 10000, max: 50000),
    (label: 'Above ₹500', min: 50000, max: null),
  ];

  @override
  void initState() {
    super.initState();
    _draft = widget.initialState;
    _categories = _buildCategoryList();
    final bounds = extractPriceBoundsPaise(widget.medicines);
    final roundedMax = ((bounds.maxPaise / 10000).ceil() * 10000);
    _sliderMaxPaise = roundedMax < 50000 ? 50000 : roundedMax;
  }

  List<String> _buildCategoryList() {
    final dynamicCats = extractAvailableCategories(widget.medicines);
    final seen = <String>{for (final c in dynamicCats) c.toLowerCase()};
    final merged = <String>[...dynamicCats];
    for (final fallback in widget.fallbackCategories) {
      if (fallback.toLowerCase() == 'all') continue;
      if (seen.add(fallback.toLowerCase())) {
        merged.add(fallback);
      }
    }
    return merged;
  }

  void _toggleCategory(String category) {
    final next = Set<String>.from(_draft.categories);
    if (!next.add(category)) {
      next.remove(category);
    }
    setState(() => _draft = _draft.copyWith(categories: next));
  }

  void _togglePreset(int? min, int? max) {
    final isSame = _draft.minPricePaise == min && _draft.maxPricePaise == max;
    setState(() {
      _draft = _draft.copyWith(
        minPricePaise: isSame ? null : min,
        maxPricePaise: isSame ? null : max,
        clearMinPrice: isSame || min == null,
        clearMaxPrice: isSame || max == null,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final previewCount = widget.medicines.isEmpty
        ? null
        : applySearchFiltersAndSort(widget.medicines, _draft).length;

    final rawStart = (_draft.minPricePaise ?? 0).clamp(0, _sliderMaxPaise);
    final rawEnd = (_draft.maxPricePaise ?? _sliderMaxPaise).clamp(
      rawStart,
      _sliderMaxPaise,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Column(
                children: [
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Filters & Sort',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.text,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        icon: const Icon(Icons.close, color: AppTheme.mutedText),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionTitle('Sort By'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: SearchSortOption.values.map((option) {
                        final selected = _draft.sortBy == option;
                        return ChoiceChip(
                          label: Text(option.label),
                          selected: selected,
                          showCheckmark: true,
                          checkmarkColor: AppTheme.primaryDark,
                          selectedColor: AppTheme.primaryContainer,
                          backgroundColor: AppTheme.mutedBg,
                          side: BorderSide(
                            color: selected
                                ? AppTheme.primary
                                : AppTheme.outlineBorder,
                          ),
                          labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? AppTheme.primaryDark
                                : AppTheme.text,
                          ),
                          onSelected: (_) => setState(
                            () => _draft = _draft.copyWith(sortBy: option),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),

                    _sectionTitle('Prescription Requirement'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _rxChip('All', PrescriptionFilter.all),
                        _rxChip('OTC (No Rx)', PrescriptionFilter.otcOnly),
                        _rxChip('Rx Required', PrescriptionFilter.rxOnly),
                      ],
                    ),
                    const SizedBox(height: 20),

                    _sectionTitle('Availability'),
                    const SizedBox(height: 4),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'In Stock / Available Only',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.text,
                        ),
                      ),
                      subtitle: const Text(
                        'Hide currently out-of-stock or inactive items',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.mutedText,
                        ),
                      ),
                      activeThumbColor: AppTheme.primary,
                      value: _draft.availableOnly,
                      onChanged: (val) => setState(
                        () => _draft = _draft.copyWith(availableOnly: val),
                      ),
                    ),
                    const SizedBox(height: 16),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _sectionTitle('Price Range'),
                        Text(
                          '${formatPaiseCompact(rawStart)} – ${formatPaiseCompact(rawEnd)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _pricePresets.map((preset) {
                        final selected = _draft.minPricePaise == preset.min &&
                            _draft.maxPricePaise == preset.max;
                        return ChoiceChip(
                          label: Text(preset.label),
                          selected: selected,
                          showCheckmark: true,
                          checkmarkColor: AppTheme.primaryDark,
                          selectedColor: AppTheme.primaryContainer,
                          backgroundColor: AppTheme.mutedBg,
                          side: BorderSide(
                            color: selected
                                ? AppTheme.primary
                                : AppTheme.outlineBorder,
                          ),
                          labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? AppTheme.primaryDark
                                : AppTheme.text,
                          ),
                          onSelected: (_) =>
                              _togglePreset(preset.min, preset.max),
                        );
                      }).toList(),
                    ),
                    RangeSlider(
                      values: RangeValues(
                        rawStart.toDouble(),
                        rawEnd.toDouble(),
                      ),
                      min: 0,
                      max: _sliderMaxPaise.toDouble(),
                      divisions: (_sliderMaxPaise ~/ 5000).clamp(5, 40),
                      activeColor: AppTheme.primary,
                      inactiveColor: AppTheme.outlineBorder,
                      labels: RangeLabels(
                        formatPaiseCompact(rawStart),
                        formatPaiseCompact(rawEnd),
                      ),
                      onChanged: (values) {
                        final newMin = values.start.round();
                        final newMax = values.end.round();
                        setState(() {
                          _draft = _draft.copyWith(
                            minPricePaise: newMin <= 0 ? null : newMin,
                            maxPricePaise:
                                newMax >= _sliderMaxPaise ? null : newMax,
                            clearMinPrice: newMin <= 0,
                            clearMaxPrice: newMax >= _sliderMaxPaise,
                          );
                        });
                      },
                    ),
                    const SizedBox(height: 16),

                    _sectionTitle('Category'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _categories.map((cat) {
                        final selected = _draft.categories.contains(cat);
                        return FilterChip(
                          label: Text(cat),
                          selected: selected,
                          selectedColor: AppTheme.primaryContainer,
                          checkmarkColor: AppTheme.primaryDark,
                          backgroundColor: AppTheme.mutedBg,
                          labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? AppTheme.primaryDark
                                : AppTheme.text,
                          ),
                          onSelected: (_) => _toggleCategory(cat),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('filter_sheet_clear_all'),
                      onPressed: _draft.hasActiveFiltersOrSort
                          ? () => setState(() => _draft = _draft.resetAll())
                          : null,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Clear All'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      key: const Key('filter_sheet_apply'),
                      onPressed: () => Navigator.pop(context, _draft),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        previewCount == null
                            ? 'Apply Filters'
                            : 'Apply ($previewCount)',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        color: AppTheme.text,
      ),
    );
  }

  Widget _rxChip(String label, PrescriptionFilter value) {
    final selected = _draft.prescription == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: true,
      checkmarkColor: AppTheme.primaryDark,
      selectedColor: AppTheme.primaryContainer,
      backgroundColor: AppTheme.mutedBg,
      side: BorderSide(
        color: selected ? AppTheme.primary : AppTheme.outlineBorder,
      ),
      labelStyle: TextStyle(
        fontSize: 12.5,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        color: selected ? AppTheme.primaryDark : AppTheme.text,
      ),
      onSelected: (_) =>
          setState(() => _draft = _draft.copyWith(prescription: value)),
    );
  }
}
