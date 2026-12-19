import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format/java_format.dart';
import '../../core/media/audio_quality.dart';
import '../../core/media/now_playing.dart';
import '../../core/store/pods_state.dart';
import '../app_view_model.dart';
import '../glass/liquid_glass.dart';
import '../theme/app_theme.dart';
import '../widgets/app_slider.dart';
import '../widgets/artwork_box.dart';
import '../widgets/progress_ring.dart';

/// Full-screen "now playing" page.
///
/// The dashboard shell swaps this page in place of the tab scaffold, so the
/// bottom navigation disappears while it is open. Closing invokes [onClose]
/// (and the system back gesture does as well via [PopScope]).
///
/// Presentation: an asymmetric "soundstage + glass deck" layout over the
/// current cover art rendered as a blurred liquid-glass wash (falling back to
/// a seed gradient when there is no art). A read-only waveform progress rail,
/// a compact transport deck, the glass volume slider and an audio-quality card
/// (codec / sample rate / bit depth / bitrate / output route) replace the old
/// centered template. The layout switches to two columns on wide screens.
///
/// The clock is refreshed every 500 ms while playback is active, and once on
/// every paused/playing change.
class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({
    super.key,
    required this.viewModel,
    required this.onClose,
  });

  final AppViewModel viewModel;
  final VoidCallback onClose;

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  static const double _wideBreakpoint = 760;

  DateTime _now = DateTime.now();
  Timer? _ticker;
  double? _dragVolume;
  Uint8List? _backdropArt;
  Color? _backdropSeed;
  Widget? _backdropWidget;

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_onViewModelChanged);
    _syncTicker();
    unawaited(widget.viewModel.refreshMusicVolume());
    unawaited(widget.viewModel.refreshAudioQuality());
  }

  @override
  void didUpdateWidget(covariant NowPlayingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.viewModel, oldWidget.viewModel)) {
      oldWidget.viewModel.removeListener(_onViewModelChanged);
      widget.viewModel.addListener(_onViewModelChanged);
      _syncTicker();
      unawaited(widget.viewModel.refreshMusicVolume());
      unawaited(widget.viewModel.refreshAudioQuality());
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _ticker = null;
    widget.viewModel.removeListener(_onViewModelChanged);
    super.dispose();
  }

  void _onViewModelChanged() {
    if (!mounted) {
      return;
    }
    if (widget.viewModel.nowPlaying.playing) {
      _startTicker();
    } else {
      _stopTicker();
    }
    setState(() {
      _now = DateTime.now();
    });
  }

  void _syncTicker() {
    _now = DateTime.now();
    if (widget.viewModel.nowPlaying.playing) {
      _startTicker();
    } else {
      _stopTicker();
    }
  }

  void _startTicker() {
    if (_ticker != null) {
      return;
    }
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (Timer timer) {
      if (!mounted) {
        return;
      }
      setState(() {
        _now = DateTime.now();
      });
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  Widget build(BuildContext context) {
    final AppViewModel vm = widget.viewModel;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final NowPlaying np = vm.nowPlaying;
    final bool listenerReady = vm.listenerReady;
    final String title = np.title.isNotEmpty ? np.title : '未在播放';
    final String artist = np.artist.isNotEmpty
        ? np.artist
        : (listenerReady ? '当前没有媒体' : '点封面去授予通知使用权');
    final double progress = np.durationMs > 0
        ? (np.positionAt(_now.millisecondsSinceEpoch).toDouble() /
                np.durationMs)
            .clamp(0.0, 1.0)
            .toDouble()
        : 0.0;
    final String clock = JavaFormat.clockHm(_now);
    final AppColors colors = AppTheme.colorsOf(context);
    final Color seed =
        np.seedArgb != null ? Color(np.seedArgb!) : scheme.primary;
    final AudioQualityInfo quality = vm.audioQuality;
    if (!identical(np.artBytes, _backdropArt) ||
        seed != _backdropSeed ||
        _backdropWidget == null) {
      _backdropArt = np.artBytes;
      _backdropSeed = seed;
      _backdropWidget = _NowPlayingBackdrop(
        artBytes: np.artBytes,
        seedColor: seed,
      );
    }
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) {
          widget.onClose();
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: colors.mediaBackdrop,
          body: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              _backdropWidget!,
              SafeArea(
                child: LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    final bool wide = constraints.maxWidth >= _wideBreakpoint;
                    if (wide) {
                      final double contentWidth = math.min(
                        constraints.maxWidth - 56,
                        920.0,
                      );
                      final double leftWidth =
                          math.max(200.0, (contentWidth - 28) * 5 / 9);
                      final double artSize = (leftWidth - 48).clamp(
                        180.0,
                        320.0,
                      );
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(28, 16, 28, 24),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 920),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                _buildTopBar(
                                  context,
                                  theme,
                                  colors,
                                  vm,
                                  clock,
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: <Widget>[
                                    Expanded(
                                      flex: 5,
                                      child: _buildArtworkStage(
                                        context,
                                        vm,
                                        np,
                                        colors,
                                        seed,
                                        listenerReady,
                                        artSize,
                                        quality,
                                      ),
                                    ),
                                    const SizedBox(width: 28),
                                    Expanded(
                                      flex: 4,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: <Widget>[
                                          _buildTrackInfo(
                                            context,
                                            theme,
                                            colors,
                                            vm,
                                            np,
                                            title,
                                            artist,
                                          ),
                                          const SizedBox(height: 12),
                                          _buildProgressRail(
                                            context,
                                            colors,
                                            seed,
                                            np,
                                            progress,
                                          ),
                                          const SizedBox(height: 12),
                                          _buildTransportDeck(
                                            context,
                                            scheme,
                                            colors,
                                            vm,
                                            np,
                                            progress,
                                          ),
                                          const SizedBox(height: 12),
                                          _buildVolume(context, colors, vm),
                                          const SizedBox(height: 12),
                                          _buildQualityCard(
                                            context,
                                            theme,
                                            colors,
                                            seed,
                                            vm,
                                            quality,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }
                    final double artSize =
                        math.min(constraints.maxWidth - 96, 236.0).clamp(
                              160.0,
                              236.0,
                            );
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              _buildTopBar(context, theme, colors, vm, clock),
                              const SizedBox(height: 10),
                              _buildArtworkStage(
                                context,
                                vm,
                                np,
                                colors,
                                seed,
                                listenerReady,
                                artSize,
                                quality,
                              ),
                              const SizedBox(height: 16),
                              _buildTrackInfo(
                                context,
                                theme,
                                colors,
                                vm,
                                np,
                                title,
                                artist,
                              ),
                              const SizedBox(height: 10),
                              _buildProgressRail(
                                context,
                                colors,
                                seed,
                                np,
                                progress,
                              ),
                              const SizedBox(height: 10),
                              _buildTransportDeck(
                                context,
                                scheme,
                                colors,
                                vm,
                                np,
                                progress,
                              ),
                              const SizedBox(height: 12),
                              _buildVolume(context, colors, vm),
                              const SizedBox(height: 12),
                              _buildQualityCard(
                                context,
                                theme,
                                colors,
                                seed,
                                vm,
                                quality,
                              ),
                              const SizedBox(height: 8),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    ThemeData theme,
    AppColors colors,
    AppViewModel vm,
    String clock,
  ) {
    final PodsUi pods = vm.ui;
    final String deviceName =
        pods.deviceName.isNotEmpty ? pods.deviceName : 'AirPods';
    final String deviceStatus;
    if (pods.connected) {
      final String noise = pods.noise?.label ?? '已连接';
      deviceStatus = '$deviceName · $noise';
    } else if (pods.connecting) {
      deviceStatus = '连接中…';
    } else {
      deviceStatus = '未连接 AirPods';
    }
    return Row(
      children: <Widget>[
        _CircleIconButton(
          icon: Icons.close_rounded,
          tooltip: '关闭',
          onPressed: widget.onClose,
          size: 44,
          iconSize: 20,
          background: colors.mediaGlass,
          foreground: colors.mediaOn,
          disabledBackground: colors.mediaGlass,
          disabledForeground: colors.mediaOn.withValues(alpha: 0.35),
          darkSurface: true,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Center(
            child: Semantics(
              label: 'AirPods',
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: colors.mediaGlass.withValues(alpha: 0.46),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: colors.mediaOn.withValues(alpha: 0.10),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.headphones_rounded,
                      size: 16,
                      color: colors.mediaOn.withValues(alpha: 0.86),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        deviceStatus,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.mediaOn.withValues(alpha: 0.88),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          decoration: BoxDecoration(
            color: colors.mediaGlass.withValues(alpha: 0.36),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            clock,
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.mediaOn,
              fontWeight: FontWeight.w600,
              fontFeatures: const <ui.FontFeature>[
                ui.FontFeature.tabularFigures(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildArtworkStage(
    BuildContext context,
    AppViewModel vm,
    NowPlaying np,
    AppColors colors,
    Color seed,
    bool listenerReady,
    double artSize,
    AudioQualityInfo quality,
  ) {
    final double stageWidth = artSize + 36;
    final double stageHeight = artSize + 16;
    final String badgeLabel =
        quality.hasAnyDetails ? quality.tier.label : '音质未检测';
    return SizedBox(
      height: stageHeight,
      child: Center(
        child: SizedBox(
          width: stageWidth,
          height: stageHeight,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Transform.rotate(
                angle: -0.075,
                child: Container(
                  width: artSize * 0.88,
                  height: artSize * 0.88,
                  decoration: BoxDecoration(
                    color: seed.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(34),
                    border: Border.all(
                      color: colors.mediaOn.withValues(alpha: 0.12),
                    ),
                  ),
                ),
              ),
              Transform.rotate(
                angle: -0.035,
                child: Container(
                  width: artSize * 0.94,
                  height: artSize * 0.94,
                  decoration: BoxDecoration(
                    color: colors.mediaGlass.withValues(alpha: 0.62),
                    borderRadius: BorderRadius.circular(34),
                    border: Border.all(
                      color: colors.mediaOn.withValues(alpha: 0.10),
                    ),
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(32),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.48),
                      blurRadius: 38,
                      offset: const Offset(0, 18),
                    ),
                    BoxShadow(
                      color: seed.withValues(alpha: 0.34),
                      blurRadius: 54,
                      spreadRadius: -8,
                    ),
                  ],
                ),
                child: ArtworkBox(
                  bytes: np.artBytes,
                  size: artSize,
                  radius: 32,
                  onTap: !listenerReady
                      ? () {
                          vm.openNotificationListenerSettings();
                        }
                      : null,
                ),
              ),
              Positioned(
                left: 2,
                bottom: 0,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: colors.mediaGlass.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: colors.mediaOn.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.graphic_eq_rounded,
                          size: 14,
                          color: colors.mediaOn.withValues(alpha: 0.86),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          badgeLabel,
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: colors.mediaOn,
                                    fontWeight: FontWeight.w700,
                                  ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTrackInfo(
    BuildContext context,
    ThemeData theme,
    AppColors colors,
    AppViewModel vm,
    NowPlaying np,
    String title,
    String artist,
  ) {
    final PodsUi pods = vm.ui;
    final String? sourceLabel = _sourceLabel(np.source);
    final String deviceLabel;
    if (pods.connected) {
      final String name =
          pods.deviceName.isNotEmpty ? pods.deviceName : 'AirPods';
      deviceLabel = pods.noise == null ? name : '$name · ${pods.noise!.label}';
    } else {
      deviceLabel = '未连接 AirPods';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            height: 1.15,
            color: colors.mediaOn,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(
            fontSize: 15.5,
            fontWeight: FontWeight.w400,
            color: colors.mediaOn.withValues(alpha: 0.72),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: <Widget>[
            if (sourceLabel != null)
              _MetaChip(
                icon: Icons.music_note_rounded,
                label: sourceLabel,
                color: colors.mediaOn,
                background: colors.mediaGlass.withValues(alpha: 0.52),
              ),
            _MetaChip(
              icon: pods.connected
                  ? Icons.headphones_rounded
                  : Icons.link_off_rounded,
              label: deviceLabel,
              color: colors.mediaOn,
              background: colors.mediaGlass.withValues(alpha: 0.52),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildProgressRail(
    BuildContext context,
    AppColors colors,
    Color seed,
    NowPlaying np,
    double progress,
  ) {
    final ThemeData theme = Theme.of(context);
    final int elapsedMs = np.durationMs > 0
        ? np
            .positionAt(_now.millisecondsSinceEpoch)
            .clamp(0, np.durationMs)
            .toInt()
        : np
            .positionAt(_now.millisecondsSinceEpoch)
            .clamp(0, 99 * 60 * 1000 + 59 * 1000)
            .toInt();
    final String elapsed = _formatDuration(elapsedMs);
    final String total =
        np.durationMs > 0 ? _formatDuration(np.durationMs) : '--:--';
    final TextStyle timeStyle = theme.textTheme.labelSmall?.copyWith(
          color: colors.mediaOn.withValues(alpha: 0.72),
          fontWeight: FontWeight.w600,
          fontFeatures: const <ui.FontFeature>[ui.FontFeature.tabularFigures()],
        ) ??
        const TextStyle();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(
          height: 28,
          child: CustomPaint(
            painter: _WaveformProgressPainter(
              progress: progress,
              activeColor: colors.mediaOn,
              inactiveColor: colors.mediaOn.withValues(alpha: 0.22),
              seedText: '${np.title}|${np.artist}|${seed.toARGB32()}',
            ),
          ),
        ),
        const SizedBox(height: 5),
        Row(
          children: <Widget>[
            Text(elapsed, style: timeStyle),
            const Spacer(),
            Text(total, style: timeStyle),
          ],
        ),
      ],
    );
  }

  Widget _buildTransportDeck(
    BuildContext context,
    ColorScheme scheme,
    AppColors colors,
    AppViewModel vm,
    NowPlaying np,
    double progress,
  ) {
    final bool enabled = np.hasMedia;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: colors.mediaGlass.withValues(alpha: 0.32),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: colors.mediaOn.withValues(alpha: 0.10),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: <Widget>[
              _CircleIconButton(
                icon: Icons.skip_previous_rounded,
                tooltip: '上一首',
                onPressed: enabled ? vm.mediaPrev : null,
                size: 54,
                iconSize: 24,
                background: colors.mediaGlass,
                foreground: colors.mediaOn,
                disabledBackground: colors.mediaGlass,
                disabledForeground: colors.mediaOn.withValues(alpha: 0.35),
                darkSurface: true,
              ),
              ProgressRing(
                progress: progress,
                size: 82,
                strokeWidth: 3,
                color: colors.mediaOn,
                trackColor: colors.mediaOn.withValues(alpha: 0.20),
                child: _CircleIconButton(
                  icon: np.playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  tooltip: np.playing ? '暂停' : '播放',
                  onPressed: enabled ? vm.mediaToggle : null,
                  size: 64,
                  iconSize: 28,
                  background: scheme.primary,
                  foreground: scheme.onPrimary,
                  disabledBackground: colors.mediaGlass,
                  disabledForeground: colors.mediaOn.withValues(alpha: 0.35),
                  tinted: true,
                  liveBackdrop: true,
                ),
              ),
              _CircleIconButton(
                icon: Icons.skip_next_rounded,
                tooltip: '下一首',
                onPressed: enabled ? vm.mediaNext : null,
                size: 54,
                iconSize: 24,
                background: colors.mediaGlass,
                foreground: colors.mediaOn,
                disabledBackground: colors.mediaGlass,
                disabledForeground: colors.mediaOn.withValues(alpha: 0.35),
                darkSurface: true,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVolume(
    BuildContext context,
    AppColors colors,
    AppViewModel vm,
  ) {
    final int minVolume = vm.musicVolumeMin;
    final int maxVolume = vm.musicVolumeMax < 1 ? 1 : vm.musicVolumeMax;
    final bool volumeEnabled = !vm.musicVolumeFixed && maxVolume > minVolume;
    final double shown = (_dragVolume ?? vm.musicVolume.toDouble())
        .clamp(minVolume.toDouble(), maxVolume.toDouble())
        .toDouble();
    final bool muted = shown.round() <= minVolume;
    final double divisions = (maxVolume - minVolume).toDouble();
    return LiquidGlass(
      designHeight: 50,
      style: _glassCircleStyle(
        context,
        size: 50,
        tint: colors.mediaGlass,
        tintOpacity: 0.42,
        frost: 0.16,
        refraction: 0.85,
        rimIntensity: 0.58,
        shadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.30),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      // Painted glass: the slider lens inside already owns a live backdrop
      // filter while dragging; nesting filters would add extra pass flips.
      useBackdrop: false,
      child: SizedBox(
        height: 50,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: <Widget>[
              Icon(
                muted || !volumeEnabled
                    ? Icons.volume_off_rounded
                    : Icons.volume_down_rounded,
                color: colors.mediaOn.withValues(alpha: 0.78),
                size: 20,
                semanticLabel: '媒体音量',
              ),
              Expanded(
                child: Semantics(
                  label: '媒体音量',
                  child: AppSlider(
                    value: shown,
                    min: minVolume.toDouble(),
                    max: maxVolume.toDouble(),
                    divisions: divisions > 0 ? divisions.round() : null,
                    enabled: volumeEnabled,
                    onChanged: (double value) {
                      final int next = value.round();
                      setState(() {
                        _dragVolume = value;
                      });
                      if (next != vm.musicVolume) {
                        vm.setMusicVolume(next);
                      }
                    },
                    onChangeEnd: (double value) {
                      final int next = value.round();
                      setState(() {
                        _dragVolume = null;
                      });
                      if (next != vm.musicVolume) {
                        vm.setMusicVolume(next);
                      }
                    },
                  ),
                ),
              ),
              Icon(
                Icons.volume_up_rounded,
                color: colors.mediaOn.withValues(alpha: 0.78),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQualityCard(
    BuildContext context,
    ThemeData theme,
    AppColors colors,
    Color seed,
    AppViewModel vm,
    AudioQualityInfo quality,
  ) {
    final bool hasDetails = quality.hasAnyDetails;
    final String? subtitle = quality.subtitle;
    final String? outputLabel = quality.outputLabel;
    final String? sourceLabel = quality.sourceLabel;
    final String reason = (quality.reason ?? '').trim();
    final Color onMedia = colors.mediaOn;
    final bool showReason =
        reason.isNotEmpty && (!hasDetails || !quality.hasCodecOrBitrate);
    return LiquidGlass(
      designHeight: 118,
      style: LiquidGlassStyle(
        material: LiquidGlassMaterial.clear,
        tint: colors.mediaGlass,
        tintOpacity: 0.40,
        frostOverride: 0.16,
        borderRadius: 26,
        refraction: 0.72,
        rimIntensity: 0.5,
        shadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      useBackdrop: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.graphic_eq_rounded,
                  size: 18,
                  color: onMedia.withValues(alpha: 0.86),
                ),
                const SizedBox(width: 7),
                Text(
                  '音频音质',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: onMedia,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: seed.withValues(alpha: 0.30),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: onMedia.withValues(alpha: 0.16),
                    ),
                  ),
                  child: Text(
                    quality.tier.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: onMedia,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () {
                    unawaited(vm.refreshAudioQuality());
                  },
                  tooltip: '刷新音质信息',
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  color: onMedia.withValues(alpha: 0.76),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const SizedBox(height: 2),
                  Text(
                    quality.headline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: onMedia,
                    ),
                  ),
                  if (subtitle != null) ...<Widget>[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: onMedia.withValues(alpha: 0.72),
                        fontFeatures: const <ui.FontFeature>[
                          ui.FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ],
                  if (outputLabel != null) ...<Widget>[
                    const SizedBox(height: 6),
                    Row(
                      children: <Widget>[
                        Icon(
                          Icons.headphones_rounded,
                          size: 14,
                          color: onMedia.withValues(alpha: 0.62),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            '输出：$outputLabel'
                            '${sourceLabel != null ? ' · $sourceLabel' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11.5,
                              color: onMedia.withValues(alpha: 0.68),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (showReason) ...<Widget>[
                    const SizedBox(height: 5),
                    Text(
                      reason,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: onMedia.withValues(alpha: 0.62),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatDuration(int ms) {
    final int totalSeconds = (ms < 0 ? 0 : ms) ~/ 1000;
    final int minutes = totalSeconds ~/ 60;
    final int seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  static String? _sourceLabel(String source) {
    final String raw = source.trim();
    if (raw.isEmpty) return null;
    const Map<String, String> known = <String, String>{
      'com.tencent.qqmusic': 'QQ 音乐',
      'com.netease.cloudmusic': '网易云音乐',
      'com.google.android.apps.youtube.music': 'YouTube Music',
      'com.apple.android.music': 'Apple Music',
      'com.spotify.music': 'Spotify',
      'com.kugou.android': '酷狗音乐',
      'com.ximalaya.ting.android': '喜马拉雅',
      'com.miui.player': '小米音乐',
      'com.ss.android.ugc.aweme': '抖音',
      'tv.danmaku.bili': '哔哩哔哩',
    };
    return known[raw] ?? raw;
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.10)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 13, color: color.withValues(alpha: 0.74)),
          const SizedBox(width: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 170),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color.withValues(alpha: 0.84),
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Read-only deterministic waveform progress rail (not a Slider).
class _WaveformProgressPainter extends CustomPainter {
  const _WaveformProgressPainter({
    required this.progress,
    required this.activeColor,
    required this.inactiveColor,
    required this.seedText,
  });

  final double progress;
  final Color activeColor;
  final Color inactiveColor;
  final String seedText;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    const int count = 40;
    const double gap = 3;
    final double barWidth =
        math.max(2.0, (size.width - gap * (count - 1)) / count);
    int hash = 17;
    for (final int unit in seedText.codeUnits) {
      hash = (hash * 31 + unit) & 0x7FFFFFFF;
    }
    final Paint paint = Paint();
    for (int i = 0; i < count; i++) {
      hash = (hash * 1103515245 + 12345) & 0x7FFFFFFF;
      final double norm = 0.24 + (hash % 1000) / 1000.0 * 0.76;
      final double barHeight = math.max(3.0, size.height * norm);
      final double left = i * (barWidth + gap);
      final Rect rect = Rect.fromLTWH(
        left,
        (size.height - barHeight) / 2,
        barWidth,
        barHeight,
      );
      final bool played = (i + 0.5) / count <= progress;
      paint.color = played ? activeColor : inactiveColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(barWidth / 2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformProgressPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor ||
        oldDelegate.seedText != seedText;
  }
}

/// Blurred album artwork + liquid-glass seed washes behind the player.
class _NowPlayingBackdrop extends StatelessWidget {
  const _NowPlayingBackdrop({required this.artBytes, required this.seedColor});

  final Uint8List? artBytes;
  final Color seedColor;

  static final ui.ImageFilter _artBlur = ui.ImageFilter.blur(
    sigmaX: 38,
    sigmaY: 38,
    tileMode: ui.TileMode.clamp,
  );

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    final bool hasArt = artBytes != null && artBytes!.isNotEmpty;
    final Widget cover = hasArt
        ? Image.memory(
            artBytes!,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            filterQuality: FilterQuality.low,
            errorBuilder: (
              BuildContext context,
              Object error,
              StackTrace? stackTrace,
            ) =>
                const SizedBox.expand(),
          )
        : const SizedBox.expand();
    final Widget background;
    if (hasArt) {
      background = RepaintBoundary(
        child: ImageFiltered(
          imageFilter: _artBlur,
          child: Transform.scale(
            scale: 1.22,
            child: SizedBox.expand(child: cover),
          ),
        ),
      );
    } else {
      background = const SizedBox.expand();
    }
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          // Seed-coloured liquid-glass base / no-art fallback.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color.lerp(seedColor, colors.mediaBackdrop, 0.34)!,
                  seedColor,
                  colors.mediaBackdrop,
                ],
                stops: const <double>[0.0, 0.46, 1.0],
              ),
            ),
          ),
          if (hasArt) background,
          // Readability scrim + seed tint over the blurred artwork.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Color.alphaBlend(
                    seedColor.withValues(alpha: 0.24),
                    colors.mediaBackdrop.withValues(alpha: 0.16),
                  ),
                  colors.mediaBackdrop.withValues(alpha: 0.18),
                  colors.mediaBackdrop.withValues(alpha: 0.66),
                ],
                stops: const <double>[0.0, 0.42, 1.0],
              ),
            ),
          ),
          // Soft top-left glass sheen.
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.65, -0.85),
                radius: 1.15,
                colors: <Color>[
                  colors.mediaOn.withValues(alpha: 0.16),
                  colors.mediaOn.withValues(alpha: 0.0),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

LiquidGlassStyle _glassCircleStyle(
  BuildContext context, {
  required double size,
  required Color tint,
  required double tintOpacity,
  required double frost,
  double refraction = 1,
  double rimIntensity = 0.6,
  List<BoxShadow> shadow = const <BoxShadow>[],
}) {
  return LiquidGlassStyle(
    material: LiquidGlassMaterial.clear,
    tint: tint,
    tintOpacity: tintOpacity,
    frostOverride: frost,
    borderRadius: size / 2,
    refraction: refraction,
    rimIntensity: rimIntensity,
    shadow: shadow,
  );
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.size,
    required this.iconSize,
    required this.background,
    required this.foreground,
    required this.disabledBackground,
    required this.disabledForeground,
    this.tinted = false,
    this.liveBackdrop = false,
    this.darkSurface = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final Color background;
  final Color foreground;
  final Color disabledBackground;
  final Color disabledForeground;
  final bool tinted;
  final bool liveBackdrop;
  final bool darkSurface;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool dark = theme.brightness == Brightness.dark;
    final bool enabled = onPressed != null;
    final Color tintColor = enabled ? background : disabledBackground;
    final LiquidGlassStyle style;
    if (!enabled) {
      style = _glassCircleStyle(
        context,
        size: size,
        tint: tintColor,
        tintOpacity: darkSurface ? 0.34 : (dark ? 0.28 : 0.38),
        frost: 0.42,
        refraction: 0.42,
        rimIntensity: 0.34,
      );
    } else if (tinted) {
      style = LiquidGlassStyle.tinted(
        background,
        borderRadius: size / 2,
        tintOpacity: 0.80,
        frost: 0.14,
        refraction: 1.12,
        rimIntensity: 0.68,
        shadow: <BoxShadow>[
          BoxShadow(
            color: scheme.primary.withValues(alpha: dark ? 0.34 : 0.28),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : 0.14),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      );
    } else {
      style = LiquidGlassStyle(
        material: LiquidGlassMaterial.clear,
        tint: background,
        tintOpacity: darkSurface ? 0.42 : (dark ? 0.34 : 0.48),
        frostOverride: darkSurface ? 0.20 : (dark ? 0.24 : 0.28),
        borderRadius: size / 2,
        refraction: 1.0,
        rimIntensity: darkSurface ? 0.64 : 0.6,
        shadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : 0.14),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      );
    }
    return GlassPressRegion(
      enabled: enabled,
      builder: (BuildContext context, GlassPressValues values, Widget? _) {
        return LiquidGlass(
          designHeight: size,
          style: style,
          press: values.press,
          glow: values.glow,
          lensOn: enabled ? 1 : 0.58,
          forceFallback: !enabled,
          useBackdrop: liveBackdrop,
          pressSwell: true,
          child: SizedBox(
            width: size,
            height: size,
            child: IconButton(
              onPressed: onPressed,
              tooltip: tooltip,
              icon: Icon(icon),
              iconSize: iconSize,
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                shape: const CircleBorder(),
                fixedSize: Size.square(size),
                minimumSize: Size.square(size),
                backgroundColor: Colors.transparent,
                disabledBackgroundColor: Colors.transparent,
                foregroundColor: foreground,
                disabledForegroundColor: disabledForeground,
              ),
            ),
          ),
        );
      },
    );
  }
}
