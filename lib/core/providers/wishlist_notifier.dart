import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../storage/key_value_store.dart';

/// Persisted per-user wishlist & recent search state backed by [KeyValueStore].
class CustomerPreferencesNotifier extends ChangeNotifier {
  final KeyValueStore _store;

  String _userId = '';
  Set<String> _wishlistIds = <String>{};
  List<String> _recentSearches = <String>[];
  bool _disposed = false;

  CustomerPreferencesNotifier(this._store) {
    unawaited(_load());
  }

  Set<String> get wishlistIds => Set.unmodifiable(_wishlistIds);
  List<String> get recentSearches => List.unmodifiable(_recentSearches);

  String get _scope => _userId.isNotEmpty ? _userId : 'guest';
  String get _wishlistKey => 'prefs.$_scope.wishlist_ids';
  String get _recentSearchKey => 'prefs.$_scope.recent_searches';

  bool isWishlisted(String medicineId) => _wishlistIds.contains(medicineId);

  void bindUser(String? userId) {
    final next = userId ?? '';
    if (_userId == next) return;
    _userId = next;
    _wishlistIds = <String>{};
    _recentSearches = <String>[];
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final rawWish = await _store.read(_wishlistKey);
      final rawSearch = await _store.read(_recentSearchKey);
      if (_disposed) return;

      if (rawWish != null && rawWish.isNotEmpty) {
        final decoded = jsonDecode(rawWish);
        if (decoded is List) {
          _wishlistIds = decoded.map((e) => e.toString()).toSet();
        }
      }
      if (rawSearch != null && rawSearch.isNotEmpty) {
        final decoded = jsonDecode(rawSearch);
        if (decoded is List) {
          _recentSearches = decoded
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .take(8)
              .toList();
        }
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> toggleWishlist(String medicineId) async {
    final id = medicineId.trim();
    if (id.isEmpty) return;
    final next = Set<String>.from(_wishlistIds);
    if (!next.add(id)) {
      next.remove(id);
    }
    _wishlistIds = next;
    if (!_disposed) notifyListeners();
    try {
      await _store.write(_wishlistKey, jsonEncode(next.toList()));
    } catch (_) {}
  }

  Future<void> recordSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) return;
    final next = <String>[
      trimmed,
      ..._recentSearches.where(
        (existing) => existing.toLowerCase() != trimmed.toLowerCase(),
      ),
    ].take(8).toList();
    _recentSearches = next;
    if (!_disposed) notifyListeners();
    try {
      await _store.write(_recentSearchKey, jsonEncode(next));
    } catch (_) {}
  }

  Future<void> wipeUser(String uid) async {
    if (uid.isEmpty) return;
    try {
      final keys = await _store.keys(prefix: 'prefs.$uid.');
      for (final k in keys) {
        await _store.remove(k);
      }
    } catch (_) {}
    if (_userId == uid) {
      _wishlistIds = <String>{};
      _recentSearches = <String>[];
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
