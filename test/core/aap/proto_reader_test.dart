import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/proto_reader.dart';

Uint8List _bytes(List<int> values) => Uint8List.fromList(values);

void main() {
  group('ProtoReader', () {
    test('empty input yields no fields', () {
      expect(ProtoReader(_bytes(const <int>[])).readAll(), isEmpty);
    });

    test('decodes varint fields around the 7-bit boundary', () {
      final List<ProtoField> fields = ProtoReader(
        _bytes(<int>[0x08, 0x7F, 0x10, 0x80, 0x01]),
      ).readAll();
      expect(fields, hasLength(2));
      expect(fields[0].number, 1);
      expect((fields[0].value as ProtoVarint).value, 127);
      expect(fields[1].number, 2);
      expect((fields[1].value as ProtoVarint).value, 128);
    });

    test('decodes negative 64-bit varint values', () {
      final Uint8List input = _bytes(<int>[
        0x08,
        0xFF,
        0xFF,
        0xFF,
        0xFF,
        0xFF,
        0xFF,
        0xFF,
        0xFF,
        0xFF,
        0x01,
      ]);
      final List<ProtoField> fields = ProtoReader(input).readAll();
      expect(fields, hasLength(1));
      expect((fields.single.value as ProtoVarint).value, -1);
    });

    test('keeps only bit 0 of the 10th varint byte', () {
      final Uint8List input = _bytes(<int>[
        0x08,
        0x80,
        0x80,
        0x80,
        0x80,
        0x80,
        0x80,
        0x80,
        0x80,
        0x80,
        0x7F,
      ]);
      final List<ProtoField> fields = ProtoReader(input).readAll();
      expect(fields, hasLength(1));
      expect(
        (fields.single.value as ProtoVarint).value,
        -0x7FFFFFFFFFFFFFFF - 1,
      );
    });

    test('10th byte with continuation bit yields partial result', () {
      final Uint8List input = _bytes(<int>[
        0x08,
        0x05,
        0x10,
        0x80,
        0x80,
        0x80,
        0x80,
        0x80,
        0x80,
        0x80,
        0x80,
        0x80,
        0x80,
      ]);
      final List<ProtoField> fields = ProtoReader(input).readAll();
      expect(fields, hasLength(1));
      expect((fields.single.value as ProtoVarint).value, 5);
    });

    test('decodes fixed32 as signed 32-bit little-endian', () {
      final List<ProtoField> positive = ProtoReader(
        _bytes(<int>[0x15, 0x78, 0x56, 0x34, 0x12]),
      ).readAll();
      expect((positive.single.value as ProtoFixed32).value, 0x12345678);

      final List<ProtoField> negative = ProtoReader(
        _bytes(<int>[0x15, 0xFF, 0xFF, 0xFF, 0xFF]),
      ).readAll();
      expect((negative.single.value as ProtoFixed32).value, -1);
    });

    test('decodes fixed64 as signed 64-bit little-endian', () {
      final List<ProtoField> positive = ProtoReader(
        _bytes(<int>[0x19, 0xEF, 0xCD, 0xAB, 0x89, 0x67, 0x45, 0x23, 0x01]),
      ).readAll();
      expect(
        (positive.single.value as ProtoFixed64).value,
        0x0123456789ABCDEF,
      );

      final List<ProtoField> negative = ProtoReader(
        _bytes(<int>[0x19, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x80]),
      ).readAll();
      expect(
        (negative.single.value as ProtoFixed64).value,
        -0x7FFFFFFFFFFFFFFF - 1,
      );
    });

    test('decodes length-delimited bytes including empty payload', () {
      final List<ProtoField> fields = ProtoReader(
        _bytes(<int>[0x22, 0x03, 1, 2, 3, 0x2A, 0x00]),
      ).readAll();
      expect(fields, hasLength(2));
      expect((fields[0].value as ProtoBytes).value, <int>[1, 2, 3]);
      expect((fields[0].value as ProtoBytes).value, isA<Uint8List>());
      expect((fields[1].value as ProtoBytes).value, isEmpty);
    });

    test('truncated or invalid values stop and keep earlier fields', () {
      // Valid field, then unknown wire type 3.
      final List<ProtoField> unknownWire = ProtoReader(
        _bytes(<int>[0x08, 0x01, 0x0B, 0x00, 0x08, 0x02]),
      ).readAll();
      expect(unknownWire, hasLength(1));
      expect((unknownWire.single.value as ProtoVarint).value, 1);

      // Field number 0 stops immediately.
      expect(
        ProtoReader(_bytes(<int>[0x00, 0x01, 0x08, 0x05])).readAll(),
        isEmpty,
      );

      // Long key truncated to Int32 becomes negative -> stop.
      expect(
        ProtoReader(_bytes(<int>[
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0xFF,
          0x01
        ])).readAll(),
        isEmpty,
      );

      // Truncated fixed32 is dropped.
      expect(
        ProtoReader(_bytes(<int>[0x15, 0x01, 0x02])).readAll(),
        isEmpty,
      );

      // Truncated length-delimited payload is dropped.
      expect(
        ProtoReader(_bytes(<int>[0x22, 0x03, 0x01, 0x02])).readAll(),
        isEmpty,
      );

      // Huge length varint is rejected.
      expect(
        ProtoReader(
          _bytes(<int>[
            0x22,
            0xFF,
            0xFF,
            0xFF,
            0xFF,
            0xFF,
            0xFF,
            0xFF,
            0xFF,
            0xFF,
            0x01
          ]),
        ).readAll(),
        isEmpty,
      );
    });

    test('respects pos and end bounds', () {
      final Uint8List input = _bytes(<int>[0x08, 0x01, 0x10, 0x02]);
      final List<ProtoField> tail = ProtoReader(input, pos: 2).readAll();
      expect(tail, hasLength(1));
      expect(tail.single.number, 2);
      expect((tail.single.value as ProtoVarint).value, 2);

      final List<ProtoField> clipped = ProtoReader(
        _bytes(<int>[0x08, 0x96, 0x01]),
        end: 2,
      ).readAll();
      expect(clipped, isEmpty);

      expect(ProtoReader(input, pos: 2, end: 2).readAll(), isEmpty);
    });
  });
}
