import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/format/java_format.dart';
import '../../core/media/now_playing.dart';
import '../app_view_model.dart';
import '../glass/liquid_glass.dart';
import '../theme/app_theme.dart';
import '../widgets/artwork_box.dart';
import '../widgets/progress_ring.dart';

/// Full-screen "now playing" page.
///
/// The dashboard shell swaps this page in place of the tab scaffold, so the
/// bottom navigation disappears while it is open. Closing invokes [onClose]
/// (and the system back gesture does as well via [PopScope]).
///
/// Colors come from the active Material 3 seed theme rather than the legacy
/// hard-coded blue glass palette (Q4 redesign). The clock is refreshed every
/// 500 ms while playback is active, and once on every paused/playing change.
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

  @override
  void initState() {
    super.initState();
    widget.viewModel.addListener(_onViewModelChanged);
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant NowPlayingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.viewModel, oldWidget.viewModel)) {
      oldWidget.viewModel.removeListener(_onViewModelChanged);
      widget.viewModel.addListener(_onViewModelChanged);
      _syncTicker();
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
    final AppColors colors = AppTheme.colorsOf(context);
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
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) {
          widget.onClose();
        }
      },
      child: Scaffold(
        backgroundColor: colors.page,
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                Color.alphaBlend(
                  scheme.primary.withValues(alpha: 0.16),
                  colors.page,
                ),
                colors.page,
                colors.page,
              ],
              stops: const <double>[0.0, 0.46, 1.0],
            ),
          ),
          child: SafeArea(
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
                            _buildTopBar(context, scheme, clock),
                            const Spacer(),
                            Center(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(30),
                                  boxShadow: colors.cardShadow,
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
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontSize: 24,
                                fontWeight: FontWeight.w600,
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
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const Spacer(),
                            _buildControls(context, scheme, vm, np, progress),
                            const SizedBox(height: 10),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    ColorScheme scheme,
    String clock,
  ) {
    final ThemeData theme = Theme.of(context);
    final AppColors colors = AppTheme.colorsOf(context);
    return Row(
      children: <Widget>[
        _CircleIconButton(
          icon: Icons.close_rounded,
          tooltip: '关闭',
          onPressed: widget.onClose,
          size: 44,
          iconSize: 20,
          background: colors.block,
          foreground: scheme.onSurface,
          disabledBackground: colors.block,
          disabledForeground: scheme.onSurface.withValues(alpha: 0.35),
        ),
        Expanded(
          child: Text(
            clock,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 19,
              fontWeight: FontWeight.w500,
              color: scheme.onSurface,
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
              tint: colors.block,
              tintOpacity: 0.48,
              frost: 0.28,
            ),
            useBackdrop: false,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(
                Icons.headphones_rounded,
                size: 22,
                color: scheme.onSurface,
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
    AppViewModel vm,
    NowPlaying np,
    double progress,
  ) {
    final bool enabled = np.hasMedia;
    final AppColors colors = AppTheme.colorsOf(context);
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
              background: colors.block,
              foreground: scheme.onSurface,
              disabledBackground: colors.block.withValues(alpha: 0.5),
              disabledForeground: scheme.onSurface.withValues(alpha: 0.35),
            ),
            ProgressRing(
              progress: progress,
              size: 84,
              strokeWidth: 3.5,
              color: scheme.primary,
              trackColor: colors.inset,
              child: _CircleIconButton(
                icon:
                    np.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                tooltip: np.playing ? '暂停' : '播放',
                onPressed: enabled ? vm.mediaToggle : null,
                size: 66,
                iconSize: 30,
                background: scheme.primary,
                foreground: scheme.onPrimary,
                disabledBackground: colors.block,
                disabledForeground: scheme.onSurface.withValues(alpha: 0.35),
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
              background: colors.block,
              foreground: scheme.onSurface,
              disabledBackground: colors.block.withValues(alpha: 0.5),
              disabledForeground: scheme.onSurface.withValues(alpha: 0.35),
            ),
          ],
        ),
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
        tintOpacity: dark ? 0.28 : 0.38,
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
        tintOpacity: dark ? 0.34 : 0.48,
        frostOverride: dark ? 0.24 : 0.28,
        borderRadius: size / 2,
        refraction: 1.0,
        rimIntensity: 0.6,
        shadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.30 : 0.12),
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
