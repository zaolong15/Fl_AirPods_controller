import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/storage/platform_key_value_store.dart';

void main() {
  test('loads initial values and writes through on mutation', () {
    final List<Map<String, Object>> writes = <Map<String, Object>>[];
    final PlatformBackedKeyValueStore store = PlatformBackedKeyValueStore(
      initialValues: <String, Object>{
        'autoPause': false,
        'fx_bass': 120,
        'addr': 'AA:BB',
      },
      onPut: (String key, Object value) {
        writes.add(<String, Object>{key: value});
      },
    );
    expect(store.getBool('autoPause', true), isFalse);
    expect(store.getInt('fx_bass', 0), 120);
    expect(store.getString('addr', ''), 'AA:BB');
    store.putBool('caDuck', false);
    store.putInt('fx_virt', 300);
    store.putString('head_map', '1,2,3,4,5');
    expect(writes, <Map<String, Object>>[
      <String, Object>{'caDuck': false},
      <String, Object>{'fx_virt': 300},
      <String, Object>{'head_map': '1,2,3,4,5'},
    ]);
    expect(store.snapshot()['caDuck'], false);
    expect(store.getString('missing', 'fallback'), 'fallback');
  });
}
