import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format/java_format.dart';
import '../../core/media/now_playing.dart';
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
/// The backdrop is the current cover art rendered as a liquid-glass wash: a
/// blurred, scaled copy of the artwork behind seed-tinted glass sheens and a
/// readability scrim (falling back to a seed gradient when there is no art).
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
  }

  @override
  void didUpdateWidget(covariant NowPlayingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.viewModel, oldWidget.viewModel)) {
      oldWidget.viewModel.removeListener(_onViewModelChanged);
      widget.viewModel.addListener(_onViewModelChanged);
      _syncTicker();
      unawaited(widget.viewModel.refreshMusicVolume());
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
                    final double minHeight = constraints.maxHeight > 36
                        ? constraints.maxHeight - 36
                        : 0.0;
                    return SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: minHeight,
                            maxWidth: 440,
                          ),
                          child: IntrinsicHeight(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                _buildTopBar(context, scheme, colors, clock),
                                const Spacer(),
                                Center(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(30),
                                      boxShadow: <BoxShadow>[
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: 0.45,
                                          ),
                                          blurRadius: 34,
                                          offset: const Offset(0, 16),
                                        ),
                                        BoxShadow(
                                          color: seed.withValues(alpha: 0.28),
                                          blurRadius: 44,
                                          spreadRadius: -6,
                                        ),
                                      ],
                                    ),
                                    child: ArtworkBox(
                                      bytes: np.artBytes,
                                      size: 176,
                                      radius: 30,
                                      onTap: !listenerReady
                                          ? () {
                                              vm.openNotificationListenerSettings();
                                            }
                                          : null,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 22),
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style:
                                      theme.textTheme.headlineSmall?.copyWith(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w400,
                                    color:
                                        colors.mediaOn.withValues(alpha: 0.74),
                                  ),
                                ),
                                const Spacer(),
                                _buildControls(
                                  context,
                                  scheme,
                                  colors,
                                  vm,
                                  np,
                                  progress,
                                ),
                                const SizedBox(height: 16),
                                _buildVolume(context, colors, vm),
                                const SizedBox(height: 8),
                              ],
                            ),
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
    ColorScheme scheme,
    AppColors colors,
    String clock,
  ) {
    final ThemeData theme = Theme.of(context);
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
        Expanded(
          child: Text(
            clock,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 19,
              fontWeight: FontWeight.w500,
              color: colors.mediaOn,
            ),
          ),
        ),
        Semantics(
          label: 'AirPods',
          child: LiquidGlass(
            designHeight: 44,
            style: _glassCircleStyle(
              context,
              size: 44,
              tint: colors.mediaGlass,
              tintOpacity: 0.42,
              frost: 0.22,
            ),
            useBackdrop: false,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(
                Icons.headphones_rounded,
                size: 22,
                color: colors.mediaOn,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildControls(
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
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            _CircleIconButton(
              icon: Icons.skip_previous_rounded,
              tooltip: '上一首',
              onPressed: enabled ? vm.mediaPrev : null,
              size: 60,
              iconSize: 26,
              background: colors.mediaGlass,
              foreground: colors.mediaOn,
              disabledBackground: colors.mediaGlass,
              disabledForeground: colors.mediaOn.withValues(alpha: 0.35),
              darkSurface: true,
            ),
            ProgressRing(
              progress: progress,
              size: 84,
              strokeWidth: 3.5,
              color: colors.mediaOn,
              trackColor: colors.mediaOn.withValues(alpha: 0.22),
              child: _CircleIconButton(
                icon:
                    np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                tooltip: np.playing ? '暂停' : '播放',
                onPressed: enabled ? vm.mediaToggle : null,
                size: 66,
                iconSize: 30,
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
              size: 60,
              iconSize: 26,
              background: colors.mediaGlass,
              foreground: colors.mediaOn,
              disabledBackground: colors.mediaGlass,
              disabledForeground: colors.mediaOn.withValues(alpha: 0.35),
              darkSurface: true,
            ),
          ],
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
      designHeight: 52,
      style: _glassCircleStyle(
        context,
        size: 52,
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
        height: 52,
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
                  colors.mediaBackdrop.withValues(alpha: 0.62),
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
