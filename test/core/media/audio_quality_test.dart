import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/media/audio_quality.dart';

void main() {
  test('formats sample rate, bitrate, channels and output route', () {
    expect(formatSampleRateHz(44100), '44.1 kHz');
    expect(formatSampleRateHz(48000), '48 kHz');
    expect(formatSampleRateHz(96000), '96 kHz');
    expect(formatSampleRateHz(0), '—');
    expect(formatBitrateKbps(256), '256 kbps');
    expect(formatBitrateKbps(1000), '1 Mbps');
    expect(formatBitrateKbps(1500), '1.5 Mbps');
    expect(formatBitrateKbps(0), '—');
    expect(formatChannels(1), '单声道');
    expect(formatChannels(2), '立体声');
    expect(formatChannels(6), '6 声道');
    expect(formatOutputType('bluetooth_a2dp'), '蓝牙 A2DP');
    expect(formatOutputType('wired_headset'), '有线耳机');
    expect(formatOutputType('speaker'), '扬声器');
  });

  test('derives tier, headline and subtitle from measured fields only', () {
    const AudioQualityInfo aac = AudioQualityInfo(
      ok: true,
      codec: 'AAC',
      sampleRateHz: 44100,
      bitsPerSample: 16,
      bitrateKbps: 256,
      channelCount: 2,
      outputType: 'bluetooth_a2dp',
      outputName: 'AirPods Pro',
      source: 'bluetooth_codec',
    );
    expect(aac.tier, AudioQualityTier.high);
    expect(aac.tier.label, '高品质');
    expect(aac.headline, 'AAC · 256 kbps');
    expect(aac.subtitle, '44.1 kHz · 16 bit · 立体声');
    expect(aac.outputLabel, 'AirPods Pro · 蓝牙 A2DP');
    expect(aac.sourceLabel, '蓝牙编码');

    const AudioQualityInfo sbc = AudioQualityInfo(
      ok: true,
      codec: 'SBC',
      bitrateKbps: 328,
    );
    expect(sbc.tier, AudioQualityTier.standard);
    expect(sbc.headline, 'SBC · 328 kbps');

    const AudioQualityInfo alac = AudioQualityInfo(
      ok: true,
      codec: 'ALAC',
      sampleRateHz: 48000,
      bitsPerSample: 24,
    );
    expect(alac.tier, AudioQualityTier.lossless);
    expect(alac.headline, 'ALAC');
    expect(alac.subtitle, '48 kHz · 24 bit');

    const AudioQualityInfo empty = AudioQualityInfo.unknown;
    expect(empty.hasAnyDetails, isFalse);
    expect(empty.tier, AudioQualityTier.unknown);
    expect(empty.headline, '音质未检测');
    expect(empty.subtitle, isNull);
    expect(empty.outputLabel, isNull);
    expect(empty.sourceLabel, isNull);

    const AudioQualityInfo outputOnly = AudioQualityInfo(
      ok: true,
      outputType: 'speaker',
    );
    expect(outputOnly.hasAnyDetails, isTrue);
    expect(outputOnly.tier, AudioQualityTier.unknown);
    expect(outputOnly.headline, '音质未检测');
    expect(outputOnly.outputLabel, '扬声器');
  });
}
