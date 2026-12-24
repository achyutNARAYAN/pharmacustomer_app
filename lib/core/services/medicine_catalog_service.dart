import 'package:flutter/material.dart';

import '../constants/app_assets.dart';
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
  final Color pastelBgColor;
  final CategoryVisualKind visualKind;

  const DynamicMedicineCategory({
    required this.label,
    required this.subtitle,
    required this.categoryQuery,
    required this.medicineCount,
    required this.icon,
    this.iconColor = AppTheme.primaryDark,
    this.pastelBgColor = const Color(0xFFE4F7FA),
    this.visualKind = CategoryVisualKind.general,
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
      final normalized = _canonicalCategory(rawCat);
      grouped.putIfAbsent(normalized, () => <Medicine>[]).add(med);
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

      final visual = _visualForCategory(categoryName);
      categories.add(
        DynamicMedicineCategory(
          label: categoryName,
          subtitle: subtitle,
          categoryQuery: categoryName,
          medicineCount: meds.length,
          icon: visual.icon,
          iconColor: visual.color,
          pastelBgColor: visual.pastelBg,
          visualKind: visual.kind,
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
          pastelBgColor: const Color(0xFFE6F4FB),
          visualKind: CategoryVisualKind.allMedicines,
        ),
      );
    }

    return categories;
  }

  static ({
    IconData icon,
    Color color,
    Color pastelBg,
    CategoryVisualKind kind,
  }) _visualForCategory(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('pain') || lower.contains('fever')) {
      return (
        icon: Icons.healing_rounded,
        color: Colors.red,
        pastelBg: const Color(0xFFFEECEB),
        kind: CategoryVisualKind.painFever,
      );
    }
    if (lower.contains('allergy') || lower.contains('respirat')) {
      return (
        icon: Icons.air_rounded,
        color: Colors.teal,
        pastelBg: const Color(0xFFE4F6FA),
        kind: CategoryVisualKind.allergyRespiratory,
      );
    }
    if (lower.contains('gastro') ||
        lower.contains('acid') ||
        lower.contains('digest')) {
      return (
        icon: Icons.medication_rounded,
        color: Colors.redAccent,
        pastelBg: const Color(0xFFFCEEEF),
        kind: CategoryVisualKind.gastro,
      );
    }
    if (lower.contains('antibiotic')) {
      return (
        icon: Icons.medication_liquid_rounded,
        color: AppTheme.primary,
        pastelBg: const Color(0xFFE0F7FA),
        kind: CategoryVisualKind.antibiotics,
      );
    }
    if (lower.contains('cardiac') ||
        lower.contains('heart') ||
        lower.contains('blood pressure')) {
      return (
        icon: Icons.favorite_rounded,
        color: Colors.redAccent,
        pastelBg: const Color(0xFFFEEBED),
        kind: CategoryVisualKind.cardiac,
      );
    }
    if (lower.contains('diabet')) {
      return (
        icon: Icons.bloodtype_rounded,
        color: Colors.deepOrange,
        pastelBg: const Color(0xFFFFF0EB),
        kind: CategoryVisualKind.diabetes,
      );
    }
    if (lower.contains('skin') || lower.contains('derma')) {
      return (
        icon: Icons.spa_rounded,
        color: Colors.pink,
        pastelBg: const Color(0xFFFDF0F6),
        kind: CategoryVisualKind.derma,
      );
    }
    if (lower.contains('vitamin') || lower.contains('supplement')) {
      return (
        icon: Icons.wb_sunny_rounded,
        color: Colors.amber,
        pastelBg: const Color(0xFFF2EEFE),
        kind: CategoryVisualKind.vitamins,
      );
    }
    if (lower.contains('antiseptic') || lower.contains('wound')) {
      return (
        icon: Icons.medical_services_rounded,
        color: Colors.indigo,
        pastelBg: const Color(0xFFEEF2FF),
        kind: CategoryVisualKind.allMedicines,
      );
    }
    if (lower.contains('cholesterol')) {
      return (
        icon: Icons.monitor_heart_rounded,
        color: Colors.deepPurple,
        pastelBg: const Color(0xFFF3EEFE),
        kind: CategoryVisualKind.cardiac,
      );
    }
    if (lower.contains('mental') || lower.contains('neuro')) {
      return (
        icon: Icons.psychology_rounded,
        color: Colors.blueGrey,
        pastelBg: const Color(0xFFF1F5F9),
        kind: CategoryVisualKind.mentalNeuro,
      );
    }
    return (
      icon: Icons.local_pharmacy_outlined,
      color: AppTheme.primaryDark,
      pastelBg: const Color(0xFFE4F7FA),
      kind: CategoryVisualKind.general,
    );
  }

  /// Normalizes overlapping backend category names (Appendix A) into a single
  /// canonical label so Search & Filter grids never show duplicate buckets.
  static String _canonicalCategory(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower == 'gastro' ||
        lower == 'gastrointestinal' ||
        lower == 'gastro & acid reflux' ||
        lower == 'acid reflux') {
      return 'Gastro & Acid Reflux';
    }
    if (lower == 'allergy' ||
        lower == 'allergy & respiratory' ||
        lower == 'respiratory') {
      return 'Allergy & Respiratory';
    }
    if (lower == 'cardiac' ||
        lower == 'cardiovascular' ||
        lower == 'cardiac & blood pressure') {
      return 'Cardiac & Blood Pressure';
    }
    return raw.trim();
  }
}
