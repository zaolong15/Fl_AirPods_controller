import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/head_codec.dart';
import 'package:podsbridge/core/aap/proto_reader.dart';
import 'package:podsbridge/core/storage/key_value_store.dart';

ProtoFixed32 _f32(double value) {
  final ByteData data = ByteData(4)..setFloat32(0, value, Endian.little);
  return ProtoFixed32(data.getInt32(0, Endian.little));
}

void main() {
  group('FieldMap', () {
    test('parses leniently and requires exactly five Int32 values', () {
      expect(
        FieldMap.parse('1,2,3,4,5'),
        const FieldMap(o1: 1, o2: 2, o3: 3, ax: 4, ay: 5),
      );
      expect(
        FieldMap.parse(' 1 ,, 2 , 3 , 4 , x , 5 '),
        const FieldMap(o1: 1, o2: 2, o3: 3, ax: 4, ay: 5),
      );
      expect(
        FieldMap.parse('+1,-2,3,4,5'),
        const FieldMap(o1: 1, o2: -2, o3: 3, ax: 4, ay: 5),
      );
      expect(FieldMap.parse('1,2,3,4'), isNull);
      expect(FieldMap.parse('1,2,3,4,5,6'), isNull);
      expect(FieldMap.parse('2147483648,1,2,3,4'), isNull);
      expect(FieldMap.parse(''), isNull);
    });

    test('encodes as comma-separated ints', () {
      const FieldMap map = FieldMap(o1: 1, o2: -2, o3: 3, ax: 4, ay: 5);
      expect(map.encode(), '1,-2,3,4,5');
    });
  });

  group('HeadCodec.numbers', () {
    test('keeps first-seen order and last value for duplicates', () {
      final Map<int, double> numbers = HeadCodec.numbers(<ProtoField>[
        const ProtoField(number: 2, value: ProtoFixed32(-1)),
        const ProtoField(number: 1, value: ProtoVarint(7)),
        const ProtoField(number: 2, value: ProtoVarint(9)),
        ProtoField(number: 3, value: ProtoBytes(Uint8List.fromList(<int>[1]))),
      ]);
      expect(numbers.keys.toList(), <int>[2, 1]);
      expect(numbers[2], 9.0);
      expect(numbers[1], 7.0);
    });

    test('fixed32 uses float only when finite and below 1e5', () {
      final Map<int, double> numbers = HeadCodec.numbers(<ProtoField>[
        ProtoField(number: 1, value: _f32(1.5)),
        ProtoField(number: 2, value: _f32(99999.99)),
        ProtoField(number: 3, value: _f32(100000.0)),
        const ProtoField(number: 4, value: ProtoFixed32(0x7FC00000)),
        const ProtoField(number: 5, value: ProtoFixed32(0x7F800000)),
        const ProtoField(number: 6, value: ProtoFixed32(-1)),
      ]);
      expect(numbers[1], 1.5);
      expect(numbers[2], closeTo(99999.99, 0.01));
      // 100000.0f is not < 1e5f, so the signed int bits are used.
      expect(numbers[3], 1203982336.0);
      expect(numbers[4], 2143289344.0);
      expect(numbers[5], 2139095040.0);
      expect(numbers[6], -1.0);
    });
  });

  group('HeadCodec.decode', () {
    test('falls back to positional fields when map is missing', () {
      final HeadCodec codec = HeadCodec(InMemoryKeyValueStore());
      final HeadSample? sample = codec.decode(<ProtoField>[
        const ProtoField(number: 10, value: ProtoVarint(1)),
        const ProtoField(number: 20, value: ProtoVarint(2)),
        const ProtoField(number: 30, value: ProtoVarint(3)),
      ]);
      expect(
          sample, const HeadSample(o1: 1000, o2: 2000, o3: 3000, ax: 0, ay: 0));
      expect(codec.decode(<ProtoField>[]), isNull);
    });

    test('uses map values and falls back per missing mapped field', () {
      final HeadCodec codec = HeadCodec(InMemoryKeyValueStore());
      final List<ProtoField> fields = <ProtoField>[
        const ProtoField(number: 20, value: ProtoVarint(2)),
        const ProtoField(number: 30, value: ProtoVarint(3)),
        const ProtoField(number: 50, value: ProtoVarint(5)),
      ];
      const FieldMap map = FieldMap(o1: 10, o2: 20, o3: 30, ax: 40, ay: 50);
      expect(
        codec.decodeWithMap(fields, map),
        const HeadSample(o1: 2000, o2: 2000, o3: 3000, ax: 0, ay: 5000),
      );
    });

    test('quantizes with half-up rounding and clamps to +/-1e5', () {
      final HeadCodec codec = HeadCodec(InMemoryKeyValueStore());
      final HeadSample? sample = codec.decode(<ProtoField>[
        ProtoField(number: 1, value: _f32(0.0005)),
        ProtoField(number: 2, value: _f32(-0.0005)),
        ProtoField(number: 3, value: _f32(-1.5)),
        ProtoField(number: 4, value: _f32(99999.99)),
        ProtoField(number: 5, value: _f32(-99999.99)),
      ]);
      expect(
        sample,
        const HeadSample(
          o1: 1,
          o2: -1,
          o3: -1500,
          ax: 99999992,
          ay: -99999992,
        ),
      );
      final HeadSample? clamped = codec.decode(<ProtoField>[
        const ProtoField(number: 1, value: ProtoVarint(200000)),
        const ProtoField(number: 2, value: ProtoVarint(-200000)),
        const ProtoField(number: 3, value: ProtoVarint(0)),
      ]);
      expect(clamped,
          const HeadSample(o1: 100000000, o2: -100000000, o3: 0, ax: 0, ay: 0));
    });

    test('loads and persists calibration map through KeyValueStore', () {
      final InMemoryKeyValueStore store = InMemoryKeyValueStore();
      final HeadCodec codec = HeadCodec(store);
      final FieldMap? calibrated = codec.calibrate(<ProtoField>[
        const ProtoField(number: 7, value: ProtoVarint(1)),
        const ProtoField(number: 8, value: ProtoVarint(2)),
        const ProtoField(number: 9, value: ProtoVarint(3)),
      ]);
      expect(
        calibrated,
        const FieldMap(o1: 7, o2: 8, o3: 9, ax: 7, ay: 8),
      );
      expect(store.getString('head_map', ''), '7,8,9,7,8');
      expect(codec.loadMap(), calibrated);
      expect(
        codec.decode(<ProtoField>[
          const ProtoField(number: 7, value: ProtoVarint(4)),
          const ProtoField(number: 8, value: ProtoVarint(5)),
          const ProtoField(number: 9, value: ProtoVarint(6)),
        ]),
        const HeadSample(o1: 4000, o2: 5000, o3: 6000, ax: 4000, ay: 5000),
      );
      expect(codec.calibrate(<ProtoField>[]), isNull);
    });
  });

  test('describe renders all value kinds', () {
    expect(
      HeadCodec.describe(<ProtoField>[
        const ProtoField(number: 1, value: ProtoVarint(-5)),
        const ProtoField(number: 2, value: ProtoFixed32(-1)),
        const ProtoField(number: 3, value: ProtoFixed64(42)),
        ProtoField(
          number: 4,
          value: ProtoBytes(Uint8List.fromList(<int>[1, 2, 3])),
        ),
      ]),
      '1=-5 2=-1 3=42 4=[3B]',
    );
  });
}
