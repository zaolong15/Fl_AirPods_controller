import 'package:flutter/material.dart';

import '../widgets/section_card.dart';

/// Card-based dashboard shell for the four tabs: 控制 / 音效 / 头部 / 诊断.
///
/// Phase 2 only establishes the visual direction and navigation skeleton; the
/// functional pages are wired to the migrated core in modules M8-M13.
class DashboardShell extends StatefulWidget {
  const DashboardShell({super.key});

  @override
  State<DashboardShell> createState() => _DashboardShellState();
}

class _DashboardShellState extends State<DashboardShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
        title: const Text('PodsBridge'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Icon(Icons.graphic_eq_rounded, color: scheme.primary),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: <Widget>[_buildPage()],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: scheme.surface,
        indicatorColor: scheme.secondaryContainer,
        elevation: 0,
        height: 68,
        selectedIndex: _index,
        onDestinationSelected: (int value) {
          setState(() {
            _index = value;
          });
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

  Widget _buildPage() {
    switch (_index) {
      case 0:
        return const _ControlPlaceholder();
      case 1:
        return const _EffectsPlaceholder();
      case 2:
        return const _HeadPlaceholder();
      default:
        return const _DiagnosticsPlaceholder();
    }
  }
}

class _ControlPlaceholder extends StatelessWidget {
  const _ControlPlaceholder();

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionCard(
          title: '设备概览',
          child: Text(
            '尚未连接 · 等待连接与状态模块迁入（M8–M9、M13）',
            style: text.bodyMedium,
          ),
        ),
        const SizedBox(height: 12),
        const SectionCard(
          title: '快速状态',
          child: _PlaceholderRow(
            items: <_PlaceholderItem>[
              _PlaceholderItem(Icons.battery_5_bar_outlined, '电量', '--'),
              _PlaceholderItem(Icons.hearing_outlined, '降噪', '—'),
              _PlaceholderItem(Icons.bluetooth_outlined, '通道', '未连接'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const SectionCard(
          title: '自动化与设备',
          child: Text('佩戴暂停、对话压低、待命模式等设置将在模块迁移后接入。'),
        ),
      ],
    );
  }
}

class _EffectsPlaceholder extends StatelessWidget {
  const _EffectsPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionCard(
          title: '均衡器与音效',
          child: Text('系统音效与耳机端三段 EQ 将在 M5 / M13 接入。'),
        ),
        SizedBox(height: 12),
        SectionCard(
          title: '预设',
          child: Text('预设插值与频段自适应逻辑将从 legacy Effects 迁移。'),
        ),
      ],
    );
  }
}

class _HeadPlaceholder extends StatelessWidget {
  const _HeadPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionCard(
          title: '头部传感器',
          child: Text('朝向与加速度、字段校准将在 M1–M3 与 M13 接入。'),
        ),
        SizedBox(height: 12),
        SectionCard(
          title: '点头 / 摇头手势',
          child: Text('手势录入与识别将在 M4 接入。'),
        ),
      ],
    );
  }
}

class _DiagnosticsPlaceholder extends StatelessWidget {
  const _DiagnosticsPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SectionCard(
          title: '设备信息',
          child: Text('设备与系统信息将在平台通道迁入后显示。'),
        ),
        SizedBox(height: 12),
        SectionCard(
          title: '连接日志',
          child: Text('日志、Shizuku 状态与诊断报告将在 M8–M9 / M13 接入。'),
        ),
      ],
    );
  }
}

class _PlaceholderItem {
  const _PlaceholderItem(this.icon, this.label, this.value);

  final IconData icon;
  final String label;
  final String value;
}

class _PlaceholderRow extends StatelessWidget {
  const _PlaceholderRow({required this.items});

  final List<_PlaceholderItem> items;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Row(
      children: <Widget>[
        for (final _PlaceholderItem item in items)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(item.icon, size: 22, color: scheme.primary),
                const SizedBox(height: 8),
                Text(item.label, style: theme.textTheme.labelMedium),
                const SizedBox(height: 2),
                Text(
                  item.value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
