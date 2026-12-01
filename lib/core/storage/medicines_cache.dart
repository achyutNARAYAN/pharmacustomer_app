import 'dart:convert';
import 'package:hive_ce_flutter/hive_flutter.dart';

/// Lightweight Hive cache for trending medicines so Home renders immediately
/// on cold starts while fresh data loads in the background.
class MedicinesCache {
  static const String _boxName = 'app_kv_store';
  static const String _trendingKey = 'cached_trending_medicines_v1';

  static Box<String>? get _box =>
      Hive.isBoxOpen(_boxName) ? Hive.box<String>(_boxName) : null;

  static List<Map<String, dynamic>> loadTrending() {
    try {
      final raw = _box?.get(_trendingKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {
      // Ignore corrupt cache and fall back to network.
    }
    return const [];
  }

  static Future<void> saveTrending(List<Map<String, dynamic>> items) async {
    try {
      final box = _box;
      if (box == null) return;
      await box.put(_trendingKey, jsonEncode(items));
    } catch (_) {
      // Ignore cache write failures.
    }
  }
}
