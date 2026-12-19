import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/storage/key_value_store.dart';

void main() {
  group('InMemoryKeyValueStore', () {
    test('returns fallbacks for missing keys and type mismatches', () {
      final InMemoryKeyValueStore store =
          InMemoryKeyValueStore(<String, Object>{
        'flag': true,
        'count': 7,
        'name': 'AirPods',
      });

      expect(store.getBool('flag', false), isTrue);
      expect(store.getBool('count', false), isFalse);
      expect(store.getInt('count', 0), 7);
      expect(store.getInt('name', 3), 3);
      expect(store.getString('name', ''), 'AirPods');
      expect(store.getString('missing', 'fallback'), 'fallback');
    });

    test('stores bool, int and string values', () {
      final InMemoryKeyValueStore store = InMemoryKeyValueStore();
      store.putBool('b', false);
      store.putInt('i', -5);
      store.putString('s', '值');

      expect(store.getBool('b', true), isFalse);
      expect(store.getInt('i', 0), -5);
      expect(store.getString('s', ''), '值');
      expect(store.snapshot(), <String, Object>{'b': false, 'i': -5, 's': '值'});
    });

    test('later writes overwrite earlier values', () {
      final InMemoryKeyValueStore store = InMemoryKeyValueStore();
      store.putString('head_map', '1,2,3,4,5');
      store.putString('head_map', '5,4,3,2,1');

      expect(store.getString('head_map', ''), '5,4,3,2,1');
    });
  });
}
