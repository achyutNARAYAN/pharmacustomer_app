abstract interface class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
  Future<Set<String>> keys({String? prefix});
}

/// In-memory implementation of [KeyValueStore] for tests and fast execution.
class InMemoryKeyValueStore implements KeyValueStore {
  final Map<String, String> _data = {};

  InMemoryKeyValueStore([Map<String, String>? initial]) {
    if (initial != null) {
      _data.addAll(initial);
    }
  }

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _data.remove(key);
  }

  @override
  Future<Set<String>> keys({String? prefix}) async {
    if (prefix == null || prefix.isEmpty) {
      return _data.keys.toSet();
    }
    return _data.keys.where((k) => k.startsWith(prefix)).toSet();
  }

  void clear() => _data.clear();
}
