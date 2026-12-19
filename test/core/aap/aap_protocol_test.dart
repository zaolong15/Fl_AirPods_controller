import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/core/aap/head_codec.dart';
import 'package:podsbridge/core/aap/proto_reader.dart';
import 'package:podsbridge/core/storage/key_value_store.dart';

Uint8List _bytes(List<int> values) => Uint8List.fromList(values);

Aap _aap([KeyValueStore? store]) =>
    Aap(HeadCodec(store ?? InMemoryKeyValueStore()));

void main() {
  group('constants', () {
    test('exposes exact protocol frames and metadata', () {
      expect(Aap.PSM, 0x1001);
      expect(
        Aap.hex(Aap.HANDSHAKE),
        '00 00 04 00 01 00 02 00 00 00 00 00 00 00 00 00',
      );
      expect(
        Aap.hex(Aap.ENABLE_FEATURES),
        '04 00 04 00 4D 00 FF 00 00 00 00 00 00 00',
      );
      expect(
        Aap.hex(Aap.REQUEST_NOTIFICATIONS),
        '04 00 04 00 0F 00 FF FF FF FF',
      );
      expect(
        Aap.hex(Aap.START_HEAD_TRACKING),
        '04 00 04 00 17 00 00 00 10 00 10 00 08 A1 02 42 0B 08 0E 10 02 1A 05 '
        '01 40 9C 00 00',
      );
      expect(
        Aap.hex(Aap.STOP_HEAD_TRACKING),
        '04 00 04 00 17 00 00 00 10 00 11 00 08 7E 10 02 42 0B 08 4E 10 02 1A 05 '
        '01 00 00 00 00',
      );
      expect(
        <Object?>[
          for (final NoiseMode mode in NoiseMode.values)
            <Object?>[mode.code, mode.label],
        ],
        <Object?>[
          <Object?>[1, '关闭'],
          <Object?>[2, '降噪'],
          <Object?>[3, '通透'],
          <Object?>[4, '自适应'],
        ],
      );
      expect(NoiseMode.from(1), NoiseMode.off);
      expect(NoiseMode.from(4), NoiseMode.adaptive);
      expect(NoiseMode.from(0), isNull);
      expect(NoiseMode.from(5), isNull);
      expect(Transport.none.label, '未连接');
      expect(Transport.shizuku.label, 'Shizuku');
      expect(Transport.reflection.label, '反射');
      expect(Transport.ble.label, 'BLE');
    });

    test('AapCtl ids and labels match legacy', () {
      expect(AapCtl.NOISE, 0x0D);
      expect(AapCtl.RENAME, 0x1A);
      expect(AapCtl.CONV_AWARE, 0x28);
      expect(AapCtl.ADAPTIVE, 0x2E);
      expect(AapCtl.CLICK_HOLD, 0x16);
      expect(AapCtl.STEM_CONFIG, 0x39);
      expect(AapCtl.HEARING_ASSIST, 0x33);
      expect(AapCtl.PPE_TOGGLE, 0x37);
      expect(AapCtl.PPE_CAP, 0x38);
      expect(AapCtl.HRM, 0x30);
      expect(AapCtl.CLICK_HOLD_LABELS, <String>['噪声控制', 'Siri']);
    });
  });

  group('command builders', () {
    test('noise, conversation awareness and adaptive level', () {
      expect(
        Aap.hex(Aap.setNoiseMode(NoiseMode.anc)),
        '04 00 04 00 09 00 0D 02 00 00 00',
      );
      expect(
        Aap.hex(Aap.setConversationAwareness(true)),
        '04 00 04 00 09 00 28 01 00 00 00',
      );
      expect(
        Aap.hex(Aap.setConversationAwareness(false)),
        '04 00 04 00 09 00 28 02 00 00 00',
      );
      expect(
        Aap.hex(Aap.setAdaptiveLevel(-5)),
        '04 00 04 00 09 00 2E 00 00 00 00',
      );
      expect(
        Aap.hex(Aap.setAdaptiveLevel(150)),
        '04 00 04 00 09 00 2E 64 00 00 00',
      );
      expect(
        Aap.hex(Aap.setAdaptiveLevel(50)),
        '04 00 04 00 09 00 2E 32 00 00 00',
      );
    });

    test('rename truncates UTF-8 at 200 bytes without boundary repair', () {
      expect(
        Aap.hex(Aap.rename('AirPods')),
        '04 00 04 00 1A 00 01 07 00 41 69 72 50 6F 64 73',
      );
      expect(Aap.hex(Aap.rename('')), '04 00 04 00 1A 00 01 00 00');

      final Uint8List split = Aap.rename('${'a' * 199}中');
      expect(split.length, 9 + 200);
      expect(split[7], 200);
      expect(split.sublist(9).last, 0xE4);

      final Uint8List accented = Aap.rename('é' * 150);
      expect(accented.length, 9 + 200);
      expect(accented[7], 0xC8);
      expect(accented.sublist(9), hasLength(200));
    });

    test('AapCtl pkt, onOff and customEq truncate and clamp', () {
      expect(
        Aap.hex(AapCtl.pkt(0x33, <int>[1, 2, 3, 4, 5])),
        '04 00 04 00 09 00 33 01 02 03 04',
      );
      expect(
        Aap.hex(AapCtl.pkt(0x33, <int>[-1, 255, 256, 511])),
        '04 00 04 00 09 00 33 FF FF 00 FF',
      );
      expect(
        Aap.hex(AapCtl.pkt(0x33)),
        '04 00 04 00 09 00 33 00 00 00 00',
      );
      expect(
        Aap.hex(AapCtl.onOff(0x37, false)),
        '04 00 04 00 09 00 37 02 00 00 00',
      );
      expect(
        Aap.hex(AapCtl.customEq(true, -5, 150, 255)),
        '04 00 04 00 63 00 05 00 01 02 00 64 64',
      );
      expect(
        Aap.hex(AapCtl.customEq(false, 100, 0, 50)),
        '04 00 04 00 63 00 05 00 01 01 64 00 32',
      );
    });
  });

  group('hex and unhex', () {
    test('hex formats unsigned uppercase bytes', () {
      expect(Aap.hex(_bytes(<int>[])), '');
      expect(
        Aap.hex(_bytes(<int>[0, 1, 0x0A, 0x7F, 0x80, 0xFF])),
        '00 01 0A 7F 80 FF',
      );
    });

    test('unhex accepts lenient signed Int32 hex tokens', () {
      expect(Aap.unhex(''), isEmpty);
      expect(Aap.unhex('  \t\n '), isEmpty);
      expect(Aap.unhex('04\t00\n04\r00'), <int>[4, 0, 4, 0]);
      expect(Aap.unhex('ff FF'), <int>[255, 255]);
      expect(Aap.unhex('100'), <int>[0]);
      expect(Aap.unhex('-1'), <int>[255]);
      expect(Aap.unhex('+1A'), <int>[26]);
      expect(Aap.unhex('-0'), <int>[0]);
      expect(Aap.unhex('GG 01 0x1A --1'), <int>[1]);
      expect(Aap.unhex('7FFFFFFF -80000000'), <int>[255, 0]);
      expect(Aap.unhex('80000000 -80000001'), isEmpty);
      expect(Aap.unhex('FFFFFFFF'), isEmpty);
      expect(Aap.unhex('2147483647'), isEmpty);
    });
  });

  group('parse', () {
    test('short frames and malformed headers', () {
      final Aap aap = _aap();
      expect(aap.parse(_bytes(<int>[])), isNull);
      expect(aap.parse(_bytes(<int>[4, 0, 4, 0, 9])), isNull);
      expect(
        aap.parse(_bytes(<int>[5, 0, 4, 0, 9, 0, 13, 2, 0, 0, 0])),
        const Other(-1, '05 00 04 00 09 00 0D 02 00 00 00'),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 0x99, 0])),
        const Other(0x99, '04 00 04 00 99 00'),
      );
      final List<int> longUnknown = <int>[
        4,
        0,
        4,
        0,
        0x99,
        0,
        for (int i = 0; i < 40; i++) i,
      ];
      final AapEvent? event = aap.parse(_bytes(longUnknown));
      expect(event, isA<Other>());
      expect((event! as Other).opcode, 0x99);
      expect((event as Other).hex.split(' '), hasLength(32));

      final List<int> longBad = <int>[
        1,
        2,
        3,
        for (int i = 0; i < 40; i++) i,
      ];
      final Other bad = aap.parse(_bytes(longBad))! as Other;
      expect(bad.opcode, -1);
      expect(bad.hex.split(' '), hasLength(43));
    });

    test('battery parses order, clamps, tolerates duplicates and truncation',
        () {
      final Aap aap = _aap();
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 4, 0, 0])),
        const Batt(<Part, Battery>{}),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 4, 0, 0, 1, 2, 3, 4, 5])),
        const Batt(<Part, Battery>{}),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 4, 0])),
        isNull,
      );
      expect(
        aap.parse(_bytes(<int>[
          4,
          0,
          4,
          0,
          4,
          0,
          3,
          4,
          0,
          80,
          2,
          0,
          2,
          1,
          55,
          1,
          0,
          8,
          2,
          100,
          4,
          0,
        ])),
        const Batt(<Part, Battery>{
          Part.left: Battery(80, Charge.discharging),
          Part.right: Battery(55, Charge.charging),
          Part.case_: Battery(100, Charge.disconnected),
        }),
      );
      final Batt merged = aap.parse(_bytes(<int>[
        4,
        0,
        4,
        0,
        4,
        0,
        2,
        4,
        2,
        10,
        1,
        0,
        4,
        3,
        20,
        4,
        0,
      ]))! as Batt;
      expect(merged.parts.keys.toList(), <Part>[Part.left]);
      expect(merged.parts[Part.left], const Battery(20, Charge.disconnected));

      expect(
        aap.parse(_bytes(<int>[
          4,
          0,
          4,
          0,
          4,
          0,
          2,
          1,
          1,
          50,
          1,
          0,
          4,
          2,
          60,
          2,
          0,
        ])),
        const Batt(<Part, Battery>{
          Part.left: Battery(60, Charge.discharging),
        }),
      );
      expect(
        aap.parse(_bytes(<int>[
          4,
          0,
          4,
          0,
          4,
          0,
          2,
          4,
          0,
          250,
          2,
          0,
          2,
          0,
          101,
          1,
          0,
        ])),
        const Batt(<Part, Battery>{
          Part.left: Battery(100, Charge.discharging),
          Part.right: Battery(100, Charge.charging),
        }),
      );
      expect(
        aap.parse(_bytes(<int>[
          4,
          0,
          4,
          0,
          4,
          0,
          1,
          8,
          9,
          33,
          9,
          0,
        ])),
        const Batt(<Part, Battery>{
          Part.case_: Battery(33, Charge.unknown),
        }),
      );
      expect(
        aap.parse(_bytes(<int>[
          4,
          0,
          4,
          0,
          4,
          0,
          2,
          4,
          0,
          80,
          2,
          0,
          2,
          1,
        ])),
        const Batt(<Part, Battery>{
          Part.left: Battery(80, Charge.discharging),
        }),
      );
    });

    test('ear detection', () {
      final Aap aap = _aap();
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 6, 0, 0, 1])),
        const EarDet(Ear.inEar, Ear.out),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 6, 0, 2, 9])),
        const EarDet(Ear.inCase, Ear.unknown),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 6, 0, 0])),
        isNull,
      );
    });

    test('control replies', () {
      final Aap aap = _aap();
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 9, 0, 13, 2, 0, 0, 0])),
        const Noise(NoiseMode.anc, 2),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 9, 0, 13, 0, 0, 0, 0])),
        const Noise(null, 0),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 9, 0, 40, 1])),
        const CaEnabled(true),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 9, 0, 40, 0])),
        const CaEnabled(false),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 9, 0, 46, 200])),
        const AdaptiveLvl(100),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 9, 0, 22, 1, 9, 8, 0])),
        const Ctl(22, <int>[1]),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 9, 0, 51, 7])),
        const Ctl(51, <int>[7, 0, 0, 0]),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 9, 0, 51, 10, 20, 30, 0])),
        const Ctl(51, <int>[10, 20, 30, 0]),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 9, 0, 57, 1, 2, 3, 4])),
        const Other(9, '04 00 04 00 09 00 39 01 02 03 04'),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 9, 0, 13])),
        isNull,
      );
    });

    test('conversation awareness level and custom equalizer', () {
      final Aap aap = _aap();
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 75, 0, 0, 0, 0, 200])),
        const CaLevel(200),
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 75, 0, 0, 0, 0])),
        isNull,
      );
      expect(
        aap.parse(_bytes(<int>[
          4,
          0,
          4,
          0,
          99,
          0,
          5,
          0,
          1,
          2,
          10,
          20,
          30,
          99,
          99,
        ])),
        const CustomEq(true, 10, 20, 30),
      );
      expect(
        aap.parse(_bytes(<int>[
          4,
          0,
          4,
          0,
          99,
          0,
          5,
          0,
          1,
          255,
          101,
          250,
          99,
        ])),
        const CustomEq(false, 100, 100, 99),
      );
      expect(
        aap
            .parse(_bytes(<int>[4, 0, 4, 0, 99, 0, 5, 0, 1, 2, 10, 20, 30]))
            .runtimeType,
        CustomEq,
      );
      expect(
        aap.parse(_bytes(<int>[4, 0, 4, 0, 99, 0, 5, 0, 1, 2, 10, 20])),
        isNull,
      );
    });

    test('metadata heuristic and malformed UTF-8 replacement', () {
      final Aap aap = _aap();
      final Metadata standard = aap.parse(_bytes(<int>[
        4,
        0,
        4,
        0,
        29,
        0,
        65,
        105,
        114,
        80,
        111,
        100,
        115,
        32,
        80,
        114,
        111,
        0,
        65,
        50,
        48,
        56,
        52,
        0,
        65,
        112,
        112,
        108,
        101,
        0,
        72,
        50,
        88,
        89,
        90,
        0,
        55,
        65,
        51,
        48,
        53,
        0,
      ]))! as Metadata;
      expect(
        standard.meta,
        const Meta(
          name: 'AirPods Pro',
          model: 'A2084',
          manufacturer: 'Apple',
          serial: 'H2XYZ',
          firmware: '7A305',
        ),
      );

      final Metadata shortFirst = aap.parse(_bytes(<int>[
        4,
        0,
        4,
        0,
        29,
        0,
        97,
        98,
        99,
        0,
        100,
        101,
        102,
        103,
        0,
      ]))! as Metadata;
      expect(
        shortFirst.meta,
        const Meta(name: 'defg'),
      );

      final Metadata emptyParts = aap.parse(_bytes(<int>[
        4,
        0,
        4,
        0,
        29,
        0,
        78,
        97,
        109,
        101,
        0,
        0,
        0,
        0,
        0,
      ]))! as Metadata;
      expect(
        emptyParts.meta,
        const Meta(
            name: 'Name',
            model: '',
            manufacturer: '',
            serial: '',
            firmware: ''),
      );

      final Metadata invalid = aap.parse(_bytes(<int>[
        4,
        0,
        4,
        0,
        29,
        0,
        78,
        97,
        109,
        101,
        0,
        65,
        255,
        254,
        66,
        0,
        77,
        111,
        100,
        101,
        108,
        0,
      ]))! as Metadata;
      expect(invalid.meta.name, 'Name');
      expect(invalid.meta.model, 'A\uFFFD\uFFFDB');
      expect(invalid.meta.manufacturer, 'Model');
      expect(invalid.meta.serial, isNull);
      expect(invalid.meta.firmware, isNull);

      final Metadata truncated = aap.parse(_bytes(<int>[
        4,
        0,
        4,
        0,
        29,
        0,
        78,
        97,
        109,
        101,
        0,
        65,
        228,
        184,
        0,
        77,
        111,
        100,
        101,
        108,
        0,
      ]))! as Metadata;
      expect(truncated.meta.model, 'A\uFFFD');

      expect(
        aap.parse(_bytes(<int>[
          4,
          0,
          4,
          0,
          29,
          0,
          97,
          98,
          99,
          100,
          101,
          102,
          103,
          104,
        ])),
        isNull,
      );
    });

    test('head tracking decode, stored map and HeadRaw fallbacks', () {
      final List<int> frame = <int>[
        4,
        0,
        4,
        0,
        23,
        0,
        8,
        232,
        7,
        16,
        176,
        240,
        255,
        255,
        255,
        255,
        255,
        255,
        255,
        1,
        29,
        0,
        0,
        72,
        65,
        32,
        3,
        40,
        252,
        255,
        255,
        255,
        255,
        255,
        255,
        255,
        255,
        1,
      ];
      final Head head = _aap().parse(_bytes(frame))! as Head;
      expect(
        head.sample,
        const HeadSample(
          o1: 1000000,
          o2: -2000000,
          o3: 12500,
          ax: 3000,
          ay: -4000,
        ),
      );
      expect(head.raw, '1=1000 2=-2000 3=1095237632 4=3 5=-4');

      final Head withMap = _aap(
        InMemoryKeyValueStore(<String, Object>{'head_map': '1,2,3,4,5'}),
      ).parse(_bytes(frame))! as Head;
      expect(withMap.sample, head.sample);

      expect(
        _aap().parse(_bytes(<int>[4, 0, 4, 0, 23, 0])),
        const HeadRaw('04 00 04 00 17 00'),
      );
      expect(
        _aap().parse(_bytes(<int>[
          4,
          0,
          4,
          0,
          23,
          0,
          8,
          1,
          16,
          2,
          26,
          1,
          9,
          34,
          1,
          9,
        ])),
        const HeadRaw('04 00 04 00 17 00 08 01 10 02 1A 01 09 22 01 09'),
      );

      final List<ProtoField>? fields = Aap.parseHeadFields(
        '04 00 04 00 17 00 08 0A 10 EC FF FF FF FF FF FF FF FF 01 '
        '1D 00 00 C0 3F 20 07',
      );
      expect(fields, isNotNull);
      expect(fields!, hasLength(4));
      expect((fields[0].value as ProtoVarint).value, 10);
      expect((fields[1].value as ProtoVarint).value, -20);
      expect((fields[2].value as ProtoFixed32).value, 1069547520);
      expect((fields[3].value as ProtoVarint).value, 7);

      expect(Aap.parseHeadFields('04 00 04 00 17 00 08 01 10 02'), isNull);
      expect(Aap.parseHeadFields('04 00'), isNull);
      expect(Aap.parseHeadFields('GG HH'), isNull);
      expect(
        Aap.parseHeadFields(
          '04 00 04 00 17 00 100 08 01 10 02 18 03 00 00 00 00 00 00 00 00 00',
        ),
        isNull,
      );
    });
  });

  group('parseAll', () {
    test('splits concatenated frames and preserves heuristic quirks', () {
      final Aap aap = _aap();
      expect(aap.parseAll(_bytes(<int>[])), isEmpty);
      expect(aap.parseAll(_bytes(<int>[4, 0, 4, 0, 9])), isEmpty);

      final List<AapEvent> two = aap.parseAll(_bytes(<int>[
        4,
        0,
        4,
        0,
        9,
        0,
        13,
        2,
        0,
        0,
        0,
        4,
        0,
        4,
        0,
        4,
        0,
        0,
      ]));
      expect(
        two,
        const <AapEvent>[
          Noise(NoiseMode.anc, 2),
          Batt(<Part, Battery>{}),
        ],
      );

      expect(
        aap.parseAll(_bytes(<int>[
          1,
          2,
          3,
          4,
          5,
          6,
          7,
          4,
          0,
          4,
          0,
          9,
          0,
          13,
          2,
          0,
          0,
          0,
        ])),
        const <AapEvent>[
          Other(-1, '01 02 03 04 05 06 07'),
          Noise(NoiseMode.anc, 2),
        ],
      );

      expect(
        aap.parseAll(_bytes(<int>[
          4,
          0,
          4,
          0,
          153,
          0,
          1,
          2,
          4,
          0,
          4,
          0,
          9,
          0,
          13,
          2,
          0,
          0,
          0,
          9,
          9,
        ])),
        const <AapEvent>[
          Other(153, '04 00 04 00 99 00 01 02'),
          Noise(NoiseMode.anc, 2),
        ],
      );

      expect(
        aap.parseAll(_bytes(<int>[
          4,
          0,
          4,
          0,
          9,
          0,
          13,
          2,
          0,
          0,
          0,
          1,
          2,
          3,
          4,
          5,
          6,
        ])),
        const <AapEvent>[Noise(NoiseMode.anc, 2)],
      );
    });

    test('drops null frames and passes head_map prefs to head decode', () {
      final Aap aap = _aap();
      expect(
        aap.parseAll(_bytes(<int>[
          4,
          0,
          4,
          0,
          9,
          0,
          13,
          2,
          0,
          0,
          0,
          4,
          0,
          4,
          0,
          6,
          0,
          0,
          4,
          0,
          4,
          0,
          9,
          0,
          40,
          1,
          0,
          0,
          0,
        ])),
        const <AapEvent>[
          Noise(NoiseMode.anc, 2),
          CaEnabled(true),
        ],
      );

      final Aap withMap = _aap(
        InMemoryKeyValueStore(<String, Object>{'head_map': '1,2,3,4,5'}),
      );
      final List<AapEvent> events = withMap.parseAll(_bytes(<int>[
        4,
        0,
        4,
        0,
        9,
        0,
        13,
        2,
        0,
        0,
        0,
        4,
        0,
        4,
        0,
        23,
        0,
        8,
        232,
        7,
        16,
        176,
        240,
        255,
        255,
        255,
        255,
        255,
        255,
        255,
        1,
        29,
        0,
        0,
        72,
        65,
        32,
        3,
        40,
        252,
        255,
        255,
        255,
        255,
        255,
        255,
        255,
        255,
        1,
      ]));
      expect(events, hasLength(2));
      expect(events[0], const Noise(NoiseMode.anc, 2));
      expect(events[1], isA<Head>());
      expect(
        (events[1] as Head).sample,
        const HeadSample(
          o1: 1000000,
          o2: -2000000,
          o3: 12500,
          ax: 3000,
          ay: -4000,
        ),
      );
    });
  });

  test('UTF-8 encoding helper matches Kotlin byte semantics', () {
    expect(utf8.encode('中文名字'), <int>[
      0xE4,
      0xB8,
      0xAD,
      0xE6,
      0x96,
      0x87,
      0xE5,
      0x90,
      0x8D,
      0xE5,
      0xAD,
      0x97
    ]);
  });
}
