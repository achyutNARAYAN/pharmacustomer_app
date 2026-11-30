import 'package:hive_ce_flutter/hive_flutter.dart';
import 'key_value_store.dart';

/// [KeyValueStore] backed by a Hive CE [Box<String>] with per-key serialized
/// writes and corrupt-box recovery.
class HiveKeyValueStore implements KeyValueStore {
  final Box<String> _box;
  final Map<String, Future<void>> _writeQueues = {};

  HiveKeyValueStore(this._box);

  /// Initializes Hive CE for Flutter and opens [boxName].
  /// Deletes and recreates the box if disk data is corrupted.
  static Future<HiveKeyValueStore> open({
    String boxName = 'app_kv_store',
  }) async {
    await Hive.initFlutter();
    try {
      final box = await Hive.openBox<String>(boxName);
      return HiveKeyValueStore(box);
    } catch (_) {
      await Hive.deleteBoxFromDisk(boxName);
      final box = await Hive.openBox<String>(boxName);
      return HiveKeyValueStore(box);
    }
  }

  Future<void> _enqueue(String key, Future<void> Function() op) {
    final prev = _writeQueues[key] ?? Future<void>.value();
    final next = prev.catchError((Object _) {}).then((_) => op());
    _writeQueues[key] = next;
    return next.whenComplete(() {
      if (identical(_writeQueues[key], next)) {
        _writeQueues.remove(key);
      }
    });
  }

  @override
  Future<String?> read(String key) async {
    final pending = _writeQueues[key];
    if (pending != null) {
      await pending.catchError((Object _) {});
    }
    return _box.get(key);
  }

  @override
  Future<void> write(String key, String value) {
    return _enqueue(key, () => _box.put(key, value));
  }

  @override
  Future<void> remove(String key) {
    return _enqueue(key, () => _box.delete(key));
  }

  @override
  Future<Set<String>> keys({String? prefix}) async {
    if (_writeQueues.isNotEmpty) {
      await Future.wait(
        _writeQueues.values.map((f) => f.catchError((Object _) {})),
      );
    }
    final all = _box.keys.whereType<String>();
    if (prefix == null || prefix.isEmpty) {
      return all.toSet();
    }
    return all.where((k) => k.startsWith(prefix)).toSet();
  }
}
