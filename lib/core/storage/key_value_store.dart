/// Port for the legacy `Prefs` wrapper (Android SharedPreferences, file
/// `podsbridge`). Modules depend on this interface instead of a concrete store.
abstract interface class KeyValueStore {
  bool getBool(String key, bool fallback);
  int getInt(String key, int fallback);
  String getString(String key, String fallback);

  void putBool(String key, bool value);
  void putInt(String key, int value);
  void putString(String key, String value);
}

/// Simple in-memory implementation used by unit tests and golden adapters.
class InMemoryKeyValueStore implements KeyValueStore {
  InMemoryKeyValueStore([Map<String, Object>? initial]) {
    if (initial != null) {
      _values.addAll(initial);
    }
  }

  final Map<String, Object> _values = <String, Object>{};

  Map<String, Object> snapshot() => Map<String, Object>.unmodifiable(_values);

  @override
  bool getBool(String key, bool fallback) {
    final Object? value = _values[key];
    return value is bool ? value : fallback;
  }

  @override
  int getInt(String key, int fallback) {
    final Object? value = _values[key];
    return value is int ? value : fallback;
  }

  @override
  String getString(String key, String fallback) {
    final Object? value = _values[key];
    return value is String ? value : fallback;
  }

  @override
  void putBool(String key, bool value) {
    _values[key] = value;
  }

  @override
  void putInt(String key, int value) {
    _values[key] = value;
  }

  @override
  void putString(String key, String value) {
    _values[key] = value;
  }
}
