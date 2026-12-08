import 'package:flutter/foundation.dart';

import '../../../core/models/medicine_model.dart';

/// Filter for medicine prescription requirement.
enum PrescriptionFilter {
  all,
  otcOnly,
  rxOnly,
}

/// Sort ordering for medicine search results.
enum SearchSortOption {
  relevance('Relevance'),
  priceLowToHigh('Price: Low to High'),
  priceHighToLow('Price: High to Low'),
  availability('Availability');

  final String label;
  const SearchSortOption(this.label);
}

/// Immutable filter and sort configuration for medicine search & browse.
@immutable
class SearchFilterState {
  final Set<String> categories;
  final int? minPricePaise;
  final int? maxPricePaise;
  final PrescriptionFilter prescription;
  final bool availableOnly;
  final SearchSortOption sortBy;

  const SearchFilterState({
    this.categories = const <String>{},
    this.minPricePaise,
    this.maxPricePaise,
    this.prescription = PrescriptionFilter.all,
    this.availableOnly = false,
    this.sortBy = SearchSortOption.relevance,
  });

  bool get hasPriceFilter => minPricePaise != null || maxPricePaise != null;

  bool get hasFilters =>
      categories.isNotEmpty ||
      hasPriceFilter ||
      prescription != PrescriptionFilter.all ||
      availableOnly;

  bool get hasActiveFiltersOrSort =>
      hasFilters || sortBy != SearchSortOption.relevance;

  /// Count of active filter dimensions (excludes sort option).
  int get activeFilterCount {
    var count = 0;
    if (categories.isNotEmpty) count++;
    if (hasPriceFilter) count++;
    if (prescription != PrescriptionFilter.all) count++;
    if (availableOnly) count++;
    return count;
  }

  SearchFilterState copyWith({
    Set<String>? categories,
    int? minPricePaise,
    int? maxPricePaise,
    bool clearMinPrice = false,
    bool clearMaxPrice = false,
    PrescriptionFilter? prescription,
    bool? availableOnly,
    SearchSortOption? sortBy,
  }) {
    return SearchFilterState(
      categories: categories != null
          ? Set<String>.unmodifiable(categories)
          : this.categories,
      minPricePaise:
          clearMinPrice ? null : (minPricePaise ?? this.minPricePaise),
      maxPricePaise:
          clearMaxPrice ? null : (maxPricePaise ?? this.maxPricePaise),
      prescription: prescription ?? this.prescription,
      availableOnly: availableOnly ?? this.availableOnly,
      sortBy: sortBy ?? this.sortBy,
    );
  }

  SearchFilterState clearFilters() {
    return SearchFilterState(sortBy: sortBy);
  }

  SearchFilterState resetAll() => const SearchFilterState();

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SearchFilterState &&
        setEquals(other.categories, categories) &&
        other.minPricePaise == minPricePaise &&
        other.maxPricePaise == maxPricePaise &&
        other.prescription == prescription &&
        other.availableOnly == availableOnly &&
        other.sortBy == sortBy;
  }

  @override
  int get hashCode => Object.hash(
        Object.hashAll(categories.toList()..sort()),
        minPricePaise,
        maxPricePaise,
        prescription,
        availableOnly,
        sortBy,
      );
}

/// Extracts sorted unique category names present in [medicines].
List<String> extractAvailableCategories(List<Medicine> medicines) {
  final seen = <String, String>{};
  for (final med in medicines) {
    final cat = med.category?.trim();
    if (cat != null && cat.isNotEmpty) {
      seen.putIfAbsent(cat.toLowerCase(), () => cat);
    }
  }
  final result = seen.values.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return result;
}

/// Computes the minimum and maximum medicine prices in paise for slider bounds.
({int minPaise, int maxPaise}) extractPriceBoundsPaise(
  List<Medicine> medicines,
) {
  var minP = -1;
  var maxP = 0;
  for (final med in medicines) {
    final p = med.effectivePricePaise;
    if (p <= 0) continue;
    if (minP == -1 || p < minP) minP = p;
    if (p > maxP) maxP = p;
  }
  if (minP == -1) return (minPaise: 0, maxPaise: 100000);
  return (minPaise: minP, maxPaise: maxP);
}

bool _matchesCategory(Medicine med, Set<String> selectedCategories) {
  if (selectedCategories.isEmpty) return true;
  final cat = (med.category ?? '').trim().toLowerCase();
  final subCat = (med.subCategory ?? '').trim().toLowerCase();
  if (cat.isEmpty && subCat.isEmpty) return false;
  for (final selected in selectedCategories) {
    final needle = selected.trim().toLowerCase();
    if (needle.isEmpty) continue;
    if (cat == needle ||
        subCat == needle ||
        (cat.isNotEmpty && (cat.contains(needle) || needle.contains(cat))) ||
        (subCat.isNotEmpty && subCat.contains(needle))) {
      return true;
    }
  }
  return false;
}

/// Applies [state] filters and sort to [source] without mutating [source].
List<Medicine> applySearchFiltersAndSort(
  List<Medicine> source,
  SearchFilterState state,
) {
  final indexed = <(int, Medicine)>[];
  for (var i = 0; i < source.length; i++) {
    final med = source[i];
    if (!_matchesCategory(med, state.categories)) continue;

    final pricePaise = med.effectivePricePaise;
    if (state.minPricePaise != null && pricePaise < state.minPricePaise!) {
      continue;
    }
    if (state.maxPricePaise != null && pricePaise > state.maxPricePaise!) {
      continue;
    }

    switch (state.prescription) {
      case PrescriptionFilter.all:
        break;
      case PrescriptionFilter.otcOnly:
        if (med.requiresPrescription) continue;
      case PrescriptionFilter.rxOnly:
        if (!med.requiresPrescription) continue;
    }

    if (state.availableOnly && !med.isAvailable) continue;

    indexed.add((i, med));
  }

  switch (state.sortBy) {
    case SearchSortOption.relevance:
      break;
    case SearchSortOption.priceLowToHigh:
      indexed.sort((a, b) {
        final cmp = a.$2.effectivePricePaise.compareTo(b.$2.effectivePricePaise);
        return cmp != 0 ? cmp : a.$1.compareTo(b.$1);
      });
    case SearchSortOption.priceHighToLow:
      indexed.sort((a, b) {
        final cmp = b.$2.effectivePricePaise.compareTo(a.$2.effectivePricePaise);
        return cmp != 0 ? cmp : a.$1.compareTo(b.$1);
      });
    case SearchSortOption.availability:
      indexed.sort((a, b) {
        final aAvail = a.$2.isAvailable ? 0 : 1;
        final bAvail = b.$2.isAvailable ? 0 : 1;
        final cmp = aAvail.compareTo(bAvail);
        return cmp != 0 ? cmp : a.$1.compareTo(b.$1);
      });
  }

  return indexed.map((entry) => entry.$2).toList(growable: false);
}

/// Formats integer paise to clean rupee string (e.g., 10000 -> "₹100").
String formatPaiseCompact(int paise) {
  if (paise % 100 == 0) {
    return '₹${paise ~/ 100}';
  }
  return '₹${(paise / 100).toStringAsFixed(2)}';
}
