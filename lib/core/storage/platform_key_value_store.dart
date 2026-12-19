import 'key_value_store.dart';

/// [KeyValueStore] backed by the legacy `podsbridge` SharedPreferences file
/// through the platform bridge: loaded once at startup, written through
/// asynchronously on every mutation.
class PlatformBackedKeyValueStore implements KeyValueStore {
  PlatformBackedKeyValueStore({
    required Map<String, Object> initialValues,
    required void Function(String key, Object value) onPut,
  })  : _values = Map<String, Object>.of(initialValues),
        _onPut = onPut;

  final Map<String, Object> _values;
  final void Function(String key, Object value) _onPut;

  Map<String, Object> snapshot() => Map<String, Object>.unmodifiable(_values);

  /// Replaces the local cache with a fresh snapshot loaded from the platform.
  void loadValues(Map<String, Object> values) {
    _values
      ..clear()
      ..addAll(values);
  }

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
    _onPut(key, value);
  }

  @override
  void putInt(String key, int value) {
    _values[key] = value;
    _onPut(key, value);
  }

  @override
  void putString(String key, String value) {
    _values[key] = value;
    _onPut(key, value);
  }
}
