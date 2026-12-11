import 'package:flutter/material.dart';

import '../models/medicine_model.dart';
import '../storage/medicines_cache.dart';
import '../theme.dart';
import 'api_service.dart';

/// Dynamically derived medicine category built strictly from live backend medicines.
@immutable
class DynamicMedicineCategory {
  final String label;
  final String subtitle;
  final String categoryQuery;
  final int medicineCount;
  final IconData icon;
  final Color iconColor;

  const DynamicMedicineCategory({
    required this.label,
    required this.subtitle,
    required this.categoryQuery,
    required this.medicineCount,
    required this.icon,
    this.iconColor = AppTheme.primaryDark,
  });
}

/// Shared catalog cache + dynamic category builder backed by `GET /api/v1/medicines`.
class MedicineCatalogService {
  MedicineCatalogService._();

  static const Duration _cacheTtl = Duration(minutes: 5);
  static List<Medicine> _cachedMedicines = const [];
  static DateTime? _lastFetchedAt;
  static Future<List<Medicine>>? _inFlightFetch;

  /// Returns synchronously cached medicines (in-memory or Hive) for instant first paint.
  static List<Medicine> getCachedMedicines() {
    if (_cachedMedicines.isNotEmpty) {
      return _cachedMedicines;
    }
    final raw = MedicinesCache.loadTrending();
    if (raw.isNotEmpty) {
      _cachedMedicines = raw.map((m) => Medicine.fromJson(m)).toList();
    }
    return _cachedMedicines;
  }

  /// Fetches all paginated medicines from the backend with TTL caching and
  /// single-flight deduplication across Home, Search, and Category screens.
  static Future<List<Medicine>> getAllMedicines({bool forceRefresh = false}) {
    if (!forceRefresh &&
        _cachedMedicines.isNotEmpty &&
        _lastFetchedAt != null &&
        DateTime.now().difference(_lastFetchedAt!) < _cacheTtl) {
      return Future.value(_cachedMedicines);
    }

    final existing = _inFlightFetch;
    if (existing != null && !forceRefresh) {
      return existing;
    }

    final future = _fetchAndCache();
    _inFlightFetch = future;
    return future.whenComplete(() {
      if (identical(_inFlightFetch, future)) {
        _inFlightFetch = null;
      }
    });
  }

  static Future<List<Medicine>> _fetchAndCache() async {
    final rawItems = await ApiService.fetchAllMedicines();
    final parsed = rawItems.map((m) => Medicine.fromJson(m)).toList();
    _cachedMedicines = parsed;
    _lastFetchedAt = DateTime.now();
    await MedicinesCache.saveTrending(rawItems);
    return parsed;
  }

  /// Groups live [medicines] by their backend `category` field, generating
  /// real brand/medicine subtitles and counts without any hardcoded lists.
  static List<DynamicMedicineCategory> buildCategories(
    List<Medicine> medicines, {
    bool includeAllTile = true,
  }) {
    if (medicines.isEmpty) return const [];

    final grouped = <String, List<Medicine>>{};
    for (final med in medicines) {
      final rawCat = (med.category ?? '').trim();
      if (rawCat.isEmpty) continue;
      grouped.putIfAbsent(rawCat, () => <Medicine>[]).add(med);
    }

    final categories = <DynamicMedicineCategory>[];
    grouped.forEach((categoryName, meds) {
      final previewNames = <String>[];
      final seenPreview = <String>{};
      for (final med in meds) {
        final candidate = (med.brand != null && med.brand!.trim().isNotEmpty)
            ? med.brand!.trim()
            : med.name.trim();
        if (candidate.isEmpty) continue;
        if (seenPreview.add(candidate.toLowerCase())) {
          previewNames.add(candidate);
          if (previewNames.length >= 3) break;
        }
      }

      final subtitle = previewNames.isNotEmpty
          ? previewNames.join(', ')
          : '${meds.length} ${meds.length == 1 ? 'medicine' : 'medicines'}';

      final visual = _iconForCategory(categoryName);
      categories.add(
        DynamicMedicineCategory(
          label: categoryName,
          subtitle: subtitle,
          categoryQuery: categoryName,
          medicineCount: meds.length,
          icon: visual.icon,
          iconColor: visual.color,
        ),
      );
    });

    // Sort categories with more medicines first while keeping deterministic order.
    categories.sort((a, b) => b.medicineCount.compareTo(a.medicineCount));

    if (includeAllTile) {
      categories.add(
        DynamicMedicineCategory(
          label: 'All Medicines',
          subtitle: 'Browse all ${medicines.length} medicines',
          categoryQuery: 'All',
          medicineCount: medicines.length,
          icon: Icons.grid_view_rounded,
          iconColor: AppTheme.primary,
        ),
      );
    }

    return categories;
  }

  static ({IconData icon, Color color}) _iconForCategory(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('pain') || lower.contains('fever')) {
      return (icon: Icons.healing_rounded, color: Colors.red);
    }
    if (lower.contains('allergy') || lower.contains('respirat')) {
      return (icon: Icons.air_rounded, color: Colors.teal);
    }
    if (lower.contains('gastro') ||
        lower.contains('acid') ||
        lower.contains('digest')) {
      return (icon: Icons.medication_rounded, color: Colors.cyan);
    }
    if (lower.contains('antibiotic')) {
      return (icon: Icons.medication_liquid_rounded, color: Colors.teal);
    }
    if (lower.contains('cardiac') ||
        lower.contains('heart') ||
        lower.contains('blood pressure')) {
      return (icon: Icons.favorite_rounded, color: Colors.redAccent);
    }
    if (lower.contains('diabet')) {
      return (icon: Icons.bloodtype_rounded, color: Colors.deepOrange);
    }
    if (lower.contains('skin') || lower.contains('derma')) {
      return (icon: Icons.spa_rounded, color: Colors.pink);
    }
    if (lower.contains('vitamin') || lower.contains('supplement')) {
      return (icon: Icons.wb_sunny_rounded, color: Colors.amber);
    }
    if (lower.contains('antiseptic') || lower.contains('wound')) {
      return (icon: Icons.medical_services_rounded, color: Colors.indigo);
    }
    if (lower.contains('cholesterol')) {
      return (icon: Icons.monitor_heart_rounded, color: Colors.deepPurple);
    }
    if (lower.contains('mental') || lower.contains('neuro')) {
      return (icon: Icons.psychology_rounded, color: Colors.blueGrey);
    }
    return (icon: Icons.local_pharmacy_outlined, color: AppTheme.primaryDark);
  }
}
