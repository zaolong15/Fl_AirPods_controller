/// Coarse quality tier derived only from measured codec/bitrate fields.
enum AudioQualityTier { unknown, standard, high, lossless }

extension AudioQualityTierLabel on AudioQualityTier {
  String get label => switch (this) {
        AudioQualityTier.unknown => '音质未知',
        AudioQualityTier.standard => '标准音质',
        AudioQualityTier.high => '高品质',
        AudioQualityTier.lossless => '无损音质',
      };
}

/// Audio quality snapshot displayed on the Now Playing page.
///
/// Every field is optional. On Android the native host reads the active output
/// route from `AudioManager` and codec parameters from A2DP codec status
/// (`BluetoothCodecConfig`); `MediaMetadata` exposes no bitrate/sample-rate
/// fields and a regular app cannot measure real-time bitrate or LE Audio
/// details, so those stay null and the UI shows "音质未检测" with [reason]
/// instead of guessing. The extra optional fields keep the model ready for
/// future measured sources.
class AudioQualityInfo {
  const AudioQualityInfo({
    this.ok = false,
    this.codec,
    this.sampleRateHz,
    this.bitsPerSample,
    this.bitrateKbps,
    this.channelCount,
    this.outputType,
    this.outputName,
    this.source,
    this.reason,
  });

  static const AudioQualityInfo unknown = AudioQualityInfo();

  /// Whether the native query succeeded (individual fields may still be null).
  final bool ok;

  /// Normalised codec label such as `AAC`, `SBC`, `LDAC`, `aptX`, `LC3`.
  final String? codec;
  final int? sampleRateHz;
  final int? bitsPerSample;
  final int? bitrateKbps;
  final int? channelCount;

  /// Hint about the active output route (`bluetooth_a2dp`, `bluetooth_le`,
  /// `wired`, `usb`, `speaker`, `unknown`).
  final String? outputType;
  final String? outputName;

  /// Where the values came from (`bluetooth_codec`, `media_metadata`, `mixed`).
  final String? source;

  /// Human-readable explanation when data is missing or only partial.
  final String? reason;

  bool get hasAnyDetails =>
      _nonBlank(codec) ||
      (sampleRateHz != null && sampleRateHz! > 0) ||
      (bitsPerSample != null && bitsPerSample! > 0) ||
      (bitrateKbps != null && bitrateKbps! > 0) ||
      (channelCount != null && channelCount! > 0) ||
      _nonBlank(outputName) ||
      _nonBlank(outputType);

  bool get hasCodecOrBitrate =>
      _nonBlank(codec) || (bitrateKbps != null && bitrateKbps! > 0);

  AudioQualityTier get tier {
    final String c = (codec ?? '').trim().toUpperCase();
    if (c.isNotEmpty) {
      if (c.contains('ALAC') ||
          c.contains('FLAC') ||
          c.contains('WAV') ||
          c.contains('PCM') ||
          c.contains('AIFF') ||
          c.contains('DSD') ||
          c.contains('APE') ||
          c.contains('LOSSLESS') ||
          c.contains('TRUEHD') ||
          c.contains('DTS')) {
        return AudioQualityTier.lossless;
      }
      if (c.contains('SBC')) {
        return AudioQualityTier.standard;
      }
      if (c.contains('LDAC') ||
          c.contains('LHDC') ||
          c.contains('AAC') ||
          c.contains('APTX') ||
          c.contains('LC3') ||
          c.contains('OPUS') ||
          c.contains('VORBIS') ||
          c.contains('MP3')) {
        return AudioQualityTier.high;
      }
    }
    final int? kbps = bitrateKbps;
    if (kbps != null && kbps > 0) {
      if (kbps >= 600) return AudioQualityTier.high;
      if (kbps >= 192) return AudioQualityTier.high;
      return AudioQualityTier.standard;
    }
    if ((bitsPerSample ?? 0) >= 24 || (sampleRateHz ?? 0) >= 96000) {
      return AudioQualityTier.high;
    }
    return AudioQualityTier.unknown;
  }

  /// Compact primary line, e.g. `AAC · 256 kbps` or `音质未检测`.
  String get headline {
    final List<String> parts = <String>[
      if (_nonBlank(codec)) codec!.trim(),
      if (bitrateKbps != null && bitrateKbps! > 0)
        formatBitrateKbps(bitrateKbps!),
    ];
    if (parts.isEmpty) return '音质未检测';
    return parts.join(' · ');
  }

  /// Secondary line with sample rate / bit depth / channels, optional.
  String? get subtitle {
    final List<String> parts = <String>[
      if (sampleRateHz != null && sampleRateHz! > 0)
        formatSampleRateHz(sampleRateHz!),
      if (bitsPerSample != null && bitsPerSample! > 0) '${bitsPerSample!} bit',
      if (channelCount != null && channelCount! > 0)
        formatChannels(channelCount!),
    ];
    if (parts.isEmpty) return null;
    return parts.join(' · ');
  }

  String? get outputLabel {
    final List<String> parts = <String>[
      if (_nonBlank(outputName)) outputName!.trim(),
      if (_nonBlank(outputType)) formatOutputType(outputType!),
    ];
    if (parts.isEmpty) return null;
    return parts.toSet().join(' · ');
  }

  String? get sourceLabel {
    final String? s = source?.trim();
    if (s == null || s.isEmpty) return null;
    return switch (s) {
      'bluetooth_codec' => '蓝牙编码',
      'media_metadata' => '媒体元数据',
      'mixed' => '蓝牙编码 + 媒体元数据',
      'none' => null,
      _ => s,
    };
  }

  AudioQualityInfo copyWith({
    bool? ok,
    String? codec,
    bool clearCodec = false,
    int? sampleRateHz,
    int? bitsPerSample,
    int? bitrateKbps,
    int? channelCount,
    String? outputType,
    bool clearOutputType = false,
    String? outputName,
    bool clearOutputName = false,
    String? source,
    bool clearSource = false,
    String? reason,
    bool clearReason = false,
  }) {
    return AudioQualityInfo(
      ok: ok ?? this.ok,
      codec: clearCodec ? null : (codec ?? this.codec),
      sampleRateHz: sampleRateHz ?? this.sampleRateHz,
      bitsPerSample: bitsPerSample ?? this.bitsPerSample,
      bitrateKbps: bitrateKbps ?? this.bitrateKbps,
      channelCount: channelCount ?? this.channelCount,
      outputType: clearOutputType ? null : (outputType ?? this.outputType),
      outputName: clearOutputName ? null : (outputName ?? this.outputName),
      source: clearSource ? null : (source ?? this.source),
      reason: clearReason ? null : (reason ?? this.reason),
    );
  }

  @override
  String toString() => 'AudioQualityInfo(ok=$ok, codec=$codec, '
      'sampleRateHz=$sampleRateHz, bitsPerSample=$bitsPerSample, '
      'bitrateKbps=$bitrateKbps, channels=$channelCount, '
      'output=$outputType/$outputName, source=$source, reason=$reason)';

  static bool _nonBlank(String? value) =>
      value != null && value.trim().isNotEmpty;
}

String formatSampleRateHz(int hz) {
  if (hz <= 0) return '—';
  if (hz % 1000 == 0) return '${hz ~/ 1000} kHz';
  return '${(hz / 1000).toStringAsFixed(1)} kHz';
}

String formatBitrateKbps(int kbps) {
  if (kbps <= 0) return '—';
  if (kbps >= 1000) {
    final double mbps = kbps / 1000;
    final String text = mbps == mbps.roundToDouble()
        ? mbps.toStringAsFixed(0)
        : mbps.toStringAsFixed(1);
    return '$text Mbps';
  }
  return '$kbps kbps';
}

String formatChannels(int channels) {
  if (channels == 1) return '单声道';
  if (channels == 2) return '立体声';
  if (channels > 2) return '$channels 声道';
  return '—';
}

String formatOutputType(String type) {
  return switch (type.trim().toLowerCase()) {
    'bluetooth_a2dp' || 'bluetooth' => '蓝牙 A2DP',
    'bluetooth_sco' => '蓝牙通话（SCO）',
    'bluetooth_le' || 'ble' => '蓝牙 LE Audio',
    'wired' || 'wired_headset' || 'wired_headphones' => '有线耳机',
    'usb' || 'usb_headset' => 'USB 音频',
    'speaker' || 'builtin_speaker' => '扬声器',
    'unknown' || '' => '未知输出',
    _ => type,
  };
}
