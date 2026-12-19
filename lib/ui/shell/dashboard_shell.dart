import 'package:flutter/material.dart';

import '../../core/store/pods_state.dart';
import '../app_view_model.dart';
import '../screens/control_tab.dart';
import '../screens/diagnostics_tab.dart';
import '../screens/effects_tab.dart';
import '../screens/head_tab.dart';
import '../screens/now_playing_screen.dart';
import '../widgets/info_banner.dart';
import '../widgets/section_card.dart';

/// Card-based dashboard shell for the four tabs: 控制 / 音效 / 头部 / 诊断.
///
/// The shell listens to [AppViewModel] via [ListenableBuilder], so any
/// `notifyListeners()` call updates the app bar status, permission banner,
/// error banner and the active page. Opening the now-playing entry swaps the
/// whole shell for [NowPlayingScreen] (hiding the bottom navigation); closing
/// it or pressing system back returns to the dashboard.
///
/// The optional [viewModel] keeps the shell buildable while the platform
/// implementation is being wired; hosts should pass their concrete
/// [AppViewModel]. When provided, [AppViewModel.initialize] is invoked once on
/// mount (implementations should make it idempotent).
class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key, this.viewModel});

  final AppViewModel? viewModel;

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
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
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 16,
        title: Text('PodsBridge', style: theme.textTheme.titleLarge),
        actions: <Widget>[
          _StatusPill(ui: ui),
          const SizedBox(width: 10),
          Tooltip(
            message: '主题色跟随专辑封面',
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: vm.themeSeed,
                shape: BoxShape.circle,
                border: Border.all(color: scheme.outlineVariant),
              ),
            ),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          key: PageStorageKey<String>('tab-$_index'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (vm.lastError != null) ...<Widget>[
                _ErrorBanner(
                  message: vm.lastError!,
                  onDismiss: vm.clearLastError,
                ),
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
              page,
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.secondaryContainer,
        elevation: 0,
        height: 68.0,
        selectedIndex: _index,
        onDestinationSelected: (int value) {
          if (value != _index) {
            setState(() {
              _index = value;
            });
          }
        },
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune),
            label: '控制',
          ),
          NavigationDestination(
            icon: Icon(Icons.equalizer_outlined),
            selectedIcon: Icon(Icons.equalizer),
            label: '音效',
          ),
          NavigationDestination(
            icon: Icon(Icons.sensors_outlined),
            selectedIcon: Icon(Icons.sensors),
            label: '头部',
          ),
          NavigationDestination(
            icon: Icon(Icons.monitor_heart_outlined),
            selectedIcon: Icon(Icons.monitor_heart),
            label: '诊断',
          ),
        ],
      ),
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
    final Color dotColor;
    final String label;
    if (ui.connected) {
      dotColor = scheme.primary;
      label = ui.noise?.label ?? '已连接';
    } else if (ui.connecting) {
      dotColor = scheme.tertiary;
      label = '连接中…';
    } else {
      dotColor = scheme.outline;
      label = '未连接';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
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
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return InfoBanner(
      tone: InfoBannerTone.error,
      title: '操作未完成',
      message: message,
      action: Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: onDismiss,
          style: TextButton.styleFrom(
            foregroundColor: scheme.onErrorContainer,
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
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        backgroundColor: scheme.surface,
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
            style: theme.textTheme.bodyMedium,
          ),
        ),
      ),
    );
  }
}
