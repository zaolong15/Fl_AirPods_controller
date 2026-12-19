import 'package:flutter/material.dart';

import '../../core/store/pods_state.dart';
import '../app_view_model.dart';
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
    final Widget animatedPage = AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (Widget child, Animation<double> animation) {
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.015),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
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
      animatedPage,
    ];

    return Scaffold(
      backgroundColor: colors.page,
      appBar: AppBar(
        backgroundColor: colors.page,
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
        child: wide
            ? Row(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 0, 12),
                    child: DecoratedBox(
                      decoration: AppTheme.cardDecoration(
                        context,
                        radius: 28,
                        floating: true,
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
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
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
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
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
    );
  }

  void _selectTab(int value) {
    if (value != _index) {
      setState(() {
        _index = value;
      });
    }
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

class _FloatingDock extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool dark = theme.brightness == Brightness.dark;
    final Color fill = dark ? colors.block : colors.card;
    final Color indicator = dark ? colors.inset : colors.block;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(32),
          boxShadow: colors.floatShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: NavigationBarTheme(
            data: NavigationBarThemeData(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              indicatorColor: indicator,
              labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>(
                (Set<WidgetState> states) {
                  final bool selected = states.contains(WidgetState.selected);
                  return theme.textTheme.labelMedium?.copyWith(
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  );
                },
              ),
              iconTheme: WidgetStateProperty.resolveWith<IconThemeData?>(
                (Set<WidgetState> states) {
                  final bool selected = states.contains(WidgetState.selected);
                  return IconThemeData(
                    size: 22,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  );
                },
              ),
            ),
            child: NavigationBar(
              backgroundColor: Colors.transparent,
              indicatorColor: indicator,
              elevation: 0,
              height: 64,
              selectedIndex: selectedIndex,
              onDestinationSelected: onSelect,
              destinations: _destinations,
            ),
          ),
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
      indicatorColor: colors.inset,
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
