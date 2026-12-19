import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/store/pods_state.dart';
import '../app_view_model.dart';
import '../glass/glass_physics.dart';
import '../glass/liquid_glass.dart';
import '../screens/control_tab.dart';
import '../screens/diagnostics_tab.dart';
import '../screens/effects_tab.dart';
import '../screens/head_tab.dart';
import '../screens/now_playing_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/info_banner.dart';
import '../widgets/section_card.dart';

/// Card-based dashboard shell for the four tabs: 控制 / 音效 / 头部 / 诊断.
///
/// Visual language follows FlClash: Material You seeded accents on near-neutral
/// tone-stepped surfaces, a floating pill dock on phones and a rounded side
/// rail on wide windows. The shell listens to [AppViewModel] via
/// [ListenableBuilder], so any `notifyListeners()` call updates the app bar
/// status, permission banner, error banner and the active page. Opening the
/// now-playing entry swaps the whole shell for [NowPlayingScreen] (hiding the
/// navigation); closing it or pressing system back returns to the dashboard.
class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key, this.viewModel});

  final AppViewModel? viewModel;

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  static const double _wideBreakpoint = 900;

  int _index = 0;
  bool _playerOpen = false;
  bool _switching = false;
  Timer? _switchTimer;

  @override
  void initState() {
    super.initState();
    widget.viewModel?.initialize();
  }

  @override
  void didUpdateWidget(covariant DashboardShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.viewModel, oldWidget.viewModel)) {
      _playerOpen = false;
      widget.viewModel?.initialize();
    }
  }

  @override
  void dispose() {
    _switchTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppViewModel? vm = widget.viewModel;
    if (vm == null) {
      return const _UnwiredShell();
    }
    return ListenableBuilder(
      listenable: vm,
      builder: (BuildContext context, Widget? _) {
        if (_playerOpen) {
          return NowPlayingScreen(
            viewModel: vm,
            onClose: () {
              setState(() {
                _playerOpen = false;
              });
            },
          );
        }
        return _buildDashboard(context, vm);
      },
    );
  }

  Widget _buildDashboard(BuildContext context, AppViewModel vm) {
    final PodsUi ui = vm.ui;
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    final bool wide = MediaQuery.sizeOf(context).width >= _wideBreakpoint;
    final Widget page = switch (_index) {
      0 => ControlTab(
          viewModel: vm,
          onOpenPlayer: () {
            setState(() {
              _playerOpen = true;
            });
          },
        ),
      1 => EffectsTab(viewModel: vm),
      2 => HeadTab(viewModel: vm),
      _ => DiagnosticsTab(viewModel: vm),
    };
    // Slide-only transition: an opacity/fade layer would wrap the page in a
    // save layer, changing the pass origin for the backdrop refraction shader.
    final Widget animatedPage = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (Widget child, Animation<double> animation) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.015),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        );
      },
      child: KeyedSubtree(key: ValueKey<int>(_index), child: page),
    );
    final List<Widget> content = <Widget>[
      if (vm.lastError != null) ...<Widget>[
        _ErrorBanner(message: vm.lastError!, onDismiss: vm.clearLastError),
        const SizedBox(height: 12),
      ],
      if (!vm.hasBluetoothPermission) ...<Widget>[
        _PermissionCard(
          onGrant: () {
            vm.requestBluetoothPermissions();
          },
        ),
        const SizedBox(height: 12),
      ],
      LiquidGlassScope(enabled: !_switching, child: animatedPage),
    ];

    final bool dark = theme.brightness == Brightness.dark;
    final double systemBottom = MediaQuery.paddingOf(context).bottom;
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: IgnorePointer(
            child: _AmbientBackdrop(
              scheme: scheme,
              colors: colors,
              dark: dark,
            ),
          ),
        ),
        Scaffold(
          backgroundColor: Colors.transparent,
          extendBody: !wide,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            centerTitle: false,
            titleSpacing: 18,
            title: Text('PodsBridge', style: theme.textTheme.titleLarge),
            actions: <Widget>[
              _StatusPill(ui: ui),
              const SizedBox(width: 10),
              Tooltip(
                message: '主题色跟随专辑封面',
                child: Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.block,
                    shape: BoxShape.circle,
                  ),
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: vm.themeSeed,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
            ],
          ),
          body: SafeArea(
            top: false,
            bottom: false,
            child: wide
                ? Row(
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 0, 12),
                        child: LiquidGlass(
                          designHeight: 64,
                          style: LiquidGlassStyle(
                            material: LiquidGlassMaterial.clear,
                            tint: colors.card,
                            tintOpacity: theme.brightness == Brightness.dark
                                ? 0.44
                                : 0.56,
                            frostOverride: theme.brightness == Brightness.dark
                                ? 0.34
                                : 0.42,
                            borderRadius: 28,
                            refraction: 0.72,
                            rimIntensity: 0.52,
                            shadow: colors.cardShadow,
                          ),
                          child: SizedBox(
                            width: 86,
                            child: _SideRail(
                              selectedIndex: _index,
                              onSelect: _selectTab,
                              scheme: scheme,
                              colors: colors,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          key: PageStorageKey<String>('tab-$_index'),
                          padding:
                              EdgeInsets.fromLTRB(20, 8, 20, 28 + systemBottom),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 860),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: content,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : SingleChildScrollView(
                    key: PageStorageKey<String>('tab-$_index'),
                    padding: EdgeInsets.fromLTRB(16, 8, 16, 112 + systemBottom),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: content,
                        ),
                      ),
                    ),
                  ),
          ),
          bottomNavigationBar: wide
              ? null
              : _FloatingDock(
                  selectedIndex: _index,
                  onSelect: _selectTab,
                  scheme: scheme,
                  colors: colors,
                ),
        ),
      ],
    );
  }

  void _selectTab(int value) {
    if (value != _index) {
      _switchTimer?.cancel();
      setState(() {
        _index = value;
        _switching = true;
      });
      _switchTimer = Timer(const Duration(milliseconds: 240), () {
        if (mounted) {
          setState(() {
            _switching = false;
          });
        }
      });
    }
  }
}

/// Soft seeded ambient light behind the page so clear glass surfaces have
/// colour to bend (kept subtle to preserve the near-neutral FlClash tones).
class _AmbientBackdrop extends StatelessWidget {
  const _AmbientBackdrop({
    required this.scheme,
    required this.colors,
    required this.dark,
  });

  final ColorScheme scheme;
  final AppColors colors;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: colors.page),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Positioned(
            top: -150,
            right: -110,
            child: _AmbientOrb(
              size: 380,
              color: scheme.primary.withValues(alpha: dark ? 0.22 : 0.16),
            ),
          ),
          Positioned(
            bottom: -170,
            left: -130,
            child: _AmbientOrb(
              size: 400,
              color: scheme.secondaryContainer.withValues(
                alpha: dark ? 0.30 : 0.52,
              ),
            ),
          ),
          Positioned(
            top: 230,
            left: -170,
            child: _AmbientOrb(
              size: 320,
              color: scheme.tertiary.withValues(alpha: dark ? 0.14 : 0.10),
            ),
          ),
        ],
      ),
    );
  }
}

class _AmbientOrb extends StatelessWidget {
  const _AmbientOrb({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: <Color>[color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

const List<NavigationDestination> _destinations = <NavigationDestination>[
  NavigationDestination(
    icon: Icon(Icons.tune_outlined),
    selectedIcon: Icon(Icons.tune_rounded),
    label: '控制',
  ),
  NavigationDestination(
    icon: Icon(Icons.equalizer_outlined),
    selectedIcon: Icon(Icons.equalizer_rounded),
    label: '音效',
  ),
  NavigationDestination(
    icon: Icon(Icons.sensors_outlined),
    selectedIcon: Icon(Icons.sensors_rounded),
    label: '头部',
  ),
  NavigationDestination(
    icon: Icon(Icons.monitor_heart_outlined),
    selectedIcon: Icon(Icons.monitor_heart_rounded),
    label: '诊断',
  ),
];

class _FloatingDock extends StatefulWidget {
  const _FloatingDock({
    required this.selectedIndex,
    required this.onSelect,
    required this.scheme,
    required this.colors,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final ColorScheme scheme;
  final AppColors colors;

  @override
  State<_FloatingDock> createState() => _FloatingDockState();
}

class _FloatingDockState extends State<_FloatingDock>
    with SingleTickerProviderStateMixin {
  static const double _height = 64;
  static const double _lensHeight = 52;

  late final Ticker _ticker;
  final GlassSpring _slide = GlassSpring();
  Duration _lastElapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _slide.reset(widget.selectedIndex.toDouble());
  }

  @override
  void didUpdateWidget(covariant _FloatingDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex) {
      _startTicker();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _startTicker() {
    if (_ticker.isActive) return;
    _lastElapsed = Duration.zero;
    _ticker.start();
  }

  void _onTick(Duration elapsed) {
    final double rawDt = (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    final double dt =
        rawDt <= 0 ? 1 / 60 : rawDt.clamp(1 / 240, 1 / 30).toDouble();
    final bool moving;
    final double target = widget.selectedIndex.toDouble();
    if (mounted && MediaQuery.disableAnimationsOf(context)) {
      _slide.reset(target);
      moving = false;
    } else {
      moving = _slide.step(
        target,
        GlassSprings.slideOmega,
        GlassSprings.slideZeta,
        dt,
      );
    }
    if (mounted) setState(() {});
    if (!moving) _ticker.stop();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = widget.scheme;
    final AppColors colors = widget.colors;
    final bool dark = theme.brightness == Brightness.dark;
    final LiquidGlassStyle panelStyle = LiquidGlassStyle(
      material: LiquidGlassMaterial.clear,
      tint: colors.card,
      tintOpacity: dark ? 0.34 : 0.46,
      frostOverride: dark ? 0.30 : 0.38,
      borderRadius: 32,
      refraction: 0.95,
      rimIntensity: 0.56,
      shadow: colors.floatShadow,
    );
    final LiquidGlassStyle lensStyle = LiquidGlassStyle(
      material: LiquidGlassMaterial.clear,
      tint: dark ? const Color(0xFF4A4C52) : Colors.white,
      tintOpacity: dark ? 0.50 : 0.58,
      frostOverride: dark ? 0.18 : 0.20,
      borderRadius: _lensHeight / 2,
      refraction: 1.15,
      rimIntensity: 0.66,
      shadow: <BoxShadow>[
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.38 : 0.15),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ],
    );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: SizedBox(
        height: _height,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double tabWidth = constraints.maxWidth / _destinations.length;
            final double baseLensWidth = (tabWidth - 12).clamp(44.0, 110.0);
            final double position = _slide.x.clamp(
              0.0,
              (_destinations.length - 1).toDouble(),
            );
            // Reference GlassTabs: the lens swells while it travels and
            // settles to its resting pill shape on arrival.
            final double travel = (position - widget.selectedIndex.toDouble())
                .abs()
                .clamp(0.0, 1.0);
            final double lensWidth = baseLensWidth * (1 + 0.10 * travel);
            final double lensHeight = _lensHeight * (1 + 0.14 * travel);
            final double lensLeft =
                position * tabWidth + (tabWidth - lensWidth) / 2;
            final double lensTop = (_height - lensHeight) / 2;
            return Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Positioned.fill(
                  child: LiquidGlass(
                    designHeight: _height,
                    style: panelStyle,
                    child: const SizedBox.expand(),
                  ),
                ),
                Positioned(
                  left: lensLeft,
                  top: lensTop,
                  width: lensWidth,
                  height: lensHeight,
                  child: IgnorePointer(
                    child: LiquidGlass(
                      designHeight: lensHeight,
                      style: lensStyle,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: NavigationBarTheme(
                    data: NavigationBarThemeData(
                      backgroundColor: Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                      elevation: 0,
                      indicatorColor: Colors.transparent,
                      labelTextStyle:
                          WidgetStateProperty.resolveWith<TextStyle?>((
                        Set<WidgetState> states,
                      ) {
                        final bool selected = states.contains(
                          WidgetState.selected,
                        );
                        return theme.textTheme.labelMedium?.copyWith(
                          color: selected
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        );
                      }),
                      iconTheme:
                          WidgetStateProperty.resolveWith<IconThemeData?>((
                        Set<WidgetState> states,
                      ) {
                        final bool selected = states.contains(
                          WidgetState.selected,
                        );
                        return IconThemeData(
                          size: 22,
                          color: selected
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        );
                      }),
                    ),
                    child: NavigationBar(
                      backgroundColor: Colors.transparent,
                      indicatorColor: Colors.transparent,
                      elevation: 0,
                      height: _height,
                      selectedIndex: widget.selectedIndex,
                      onDestinationSelected: widget.onSelect,
                      destinations: _destinations,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SideRail extends StatelessWidget {
  const _SideRail({
    required this.selectedIndex,
    required this.onSelect,
    required this.scheme,
    required this.colors,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final ColorScheme scheme;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    const List<(IconData, IconData, String)> items =
        <(IconData, IconData, String)>[
      (Icons.tune_outlined, Icons.tune_rounded, '控制'),
      (Icons.equalizer_outlined, Icons.equalizer_rounded, '音效'),
      (Icons.sensors_outlined, Icons.sensors_rounded, '头部'),
      (Icons.monitor_heart_outlined, Icons.monitor_heart_rounded, '诊断'),
    ];
    return NavigationRail(
      backgroundColor: Colors.transparent,
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelect,
      labelType: NavigationRailLabelType.all,
      indicatorColor: scheme.primary.withValues(alpha: 0.14),
      indicatorShape: const StadiumBorder(),
      selectedIconTheme: IconThemeData(color: scheme.primary, size: 22),
      unselectedIconTheme: IconThemeData(
        color: scheme.onSurfaceVariant,
        size: 22,
      ),
      selectedLabelTextStyle: theme.textTheme.labelMedium?.copyWith(
        color: scheme.primary,
        fontWeight: FontWeight.w700,
      ),
      unselectedLabelTextStyle: theme.textTheme.labelMedium?.copyWith(
        color: scheme.onSurfaceVariant,
        fontWeight: FontWeight.w500,
      ),
      destinations: <NavigationRailDestination>[
        for (final (IconData icon, IconData selectedIcon, String label)
            in items)
          NavigationRailDestination(
            icon: Icon(icon),
            selectedIcon: Icon(selectedIcon),
            label: Text(label),
          ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.ui});

  final PodsUi ui;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    final Color dotColor;
    final Color background;
    final Color foreground;
    final String label;
    if (ui.connected) {
      dotColor = colors.success;
      background = colors.successContainer;
      foreground = colors.onSuccessContainer;
      label = ui.noise?.label ?? '已连接';
    } else if (ui.connecting) {
      dotColor = colors.warning;
      background = colors.warningContainer;
      foreground = colors.onWarningContainer;
      label = '连接中…';
    } else {
      dotColor = scheme.outline;
      background = colors.block;
      foreground = scheme.onSurfaceVariant;
      label = '未连接';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppTheme.pillRadius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({required this.onGrant});

  final VoidCallback onGrant;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return SectionCard(
      title: '需要授权',
      icon: Icons.bluetooth_searching,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '需要「附近的设备」权限才能连接 AirPods',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: onGrant,
              icon: const Icon(Icons.shield_outlined, size: 18),
              label: const Text('授予权限'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = AppTheme.colorsOf(context);
    return InfoBanner(
      tone: InfoBannerTone.error,
      title: '操作未完成',
      message: message,
      action: Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: onDismiss,
          style: TextButton.styleFrom(
            foregroundColor: colors.onErrorContainer,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('知道了'),
        ),
      ),
    );
  }
}

class _UnwiredShell extends StatelessWidget {
  const _UnwiredShell();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    return Scaffold(
      backgroundColor: colors.page,
      appBar: AppBar(
        backgroundColor: colors.page,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        title: Text('PodsBridge', style: theme.textTheme.titleLarge),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'UI 已就绪，等待接入 AppViewModel。',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
