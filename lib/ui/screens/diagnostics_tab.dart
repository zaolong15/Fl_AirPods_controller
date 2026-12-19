import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/store/pods_state.dart';
import '../app_view_model.dart';
import '../theme/app_theme.dart';
import '../widgets/info_banner.dart';
import '../widgets/metric_tile.dart';
import '../widgets/section_card.dart';

/// Fourth dashboard tab: device/build info, Shizuku privilege channel,
/// Xiaomi HyperOS guidance and connection logs.
class DiagnosticsTab extends StatelessWidget {
  const DiagnosticsTab({super.key, required this.viewModel});

  final AppViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final AppViewModel vm = viewModel;
    final PodsUi ui = vm.ui;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildDeviceCard(context, vm),
        const SizedBox(height: 12),
        _buildShizukuCard(context, vm, ui),
        const SizedBox(height: 12),
        _buildHyperOsCard(context, vm),
        const SizedBox(height: 12),
        _buildLogsCard(context, vm, ui),
      ],
    );
  }

  Widget _buildDeviceCard(BuildContext context, AppViewModel vm) {
    final ThemeData theme = Theme.of(context);
    return SectionCard(
      title: '设备信息',
      icon: Icons.phone_android,
      child: Text(
        vm.deviceInfo.summary,
        style: theme.textTheme.bodyMedium,
      ),
    );
  }

  Widget _buildShizukuCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    final ThemeData theme = Theme.of(context);
    final String channel = '当前通道：${ui.transport.label}'
        '${ui.transportDegraded ? '（降级运行：Shizuku 已断开，会话仍在跑）' : ''}';
    return SectionCard(
      title: 'Shizuku 特权通道',
      icon: Icons.security,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '状态：${ui.shizuku}　L2CAP：${vm.l2capCapabilityLabel}',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          Text(channel, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 4),
          Text(
            '启动自检：${vm.selfCheck.summary}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          Text(
            '授权后可做三件事：以 shell 身份建立 L2CAP'
            '（越过 BLUETOOTH_PRIVILEGED 检查）、静默授予蓝牙权限、'
            '把本 App 加进 doze 白名单。',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton(
                onPressed: () {
                  vm.requestShizukuPermission();
                },
                child: const Text('授权'),
              ),
              OutlinedButton(
                onPressed: () {
                  vm.grantBluetoothViaShizuku();
                },
                child: const Text('授予蓝牙权限'),
              ),
              OutlinedButton(
                onPressed: () {
                  vm.resetShizukuCapability();
                },
                child: const Text('重置通道探测缓存'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHyperOsCard(BuildContext context, AppViewModel vm) {
    final ThemeData theme = Theme.of(context);
    final String version = (vm.hyperOsVersion ?? '').trim();
    final String systemLabel;
    if (vm.isHyperOs) {
      systemLabel =
          version.isEmpty ? 'Xiaomi HyperOS' : 'Xiaomi HyperOS $version';
    } else if (vm.isXiaomi) {
      systemLabel = 'Xiaomi（MIUI）';
    } else {
      systemLabel = '非小米设备';
    }
    final String batteryLabel = vm.ignoringBatteryOptimizations ? '已忽略' : '未忽略';
    return SectionCard(
      title: 'Xiaomi HyperOS 适配',
      icon: Icons.battery_charging_full,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: MetricTile(
                  label: '系统',
                  value: systemLabel,
                  icon: Icons.phone_android,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MetricTile(
                  label: '电池优化',
                  value: batteryLabel,
                  icon: Icons.battery_std,
                ),
              ),
            ],
          ),
          if (vm.isXiaomi || vm.isHyperOs) ...<Widget>[
            const SizedBox(height: 10),
            const InfoBanner(
              title: 'HyperOS 3 / 4 后台保活',
              message: '在「自启动管理」中允许本应用自启动，并将省电策略设为'
                  '「无限制」；若后台仍被清理，可同时忽略电池优化。',
            ),
          ] else ...<Widget>[
            const SizedBox(height: 8),
            Text(
              '当前设备不是小米 / Redmi，以下入口可能不可用。',
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              OutlinedButton(
                onPressed: vm.openAutostartSettings,
                child: const Text('打开自启动设置'),
              ),
              OutlinedButton(
                onPressed: vm.openBatterySettings,
                child: const Text('打开电池设置'),
              ),
              FilledButton.tonal(
                onPressed: () {
                  vm.requestIgnoreBatteryOptimizations();
                },
                child: const Text('忽略电池优化'),
              ),
              OutlinedButton(
                onPressed: vm.openAppDetailsSettings,
                child: const Text('应用详情设置'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLogsCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final List<String> tail =
        ui.logs.length > 80 ? ui.logs.sublist(ui.logs.length - 80) : ui.logs;
    final String logsText = tail.isEmpty ? '暂无日志' : tail.join('\n');
    return SectionCard(
      title: '连接日志',
      icon: Icons.receipt_long,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton(
                onPressed: () {
                  _copyReport(context, vm);
                },
                child: const Text('复制完整诊断报告'),
              ),
              OutlinedButton(
                onPressed: () async {
                  await vm.logProbeBluetooth();
                  if (!context.mounted) {
                    return;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('探测结果已写入连接日志')),
                  );
                },
                child: const Text('探测蓝牙接口'),
              ),
              OutlinedButton(
                onPressed: vm.openBluetoothSettings,
                child: const Text('打开系统蓝牙设置'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(AppTheme.controlRadius),
            ),
            child: Text(
              logsText,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _copyReport(BuildContext context, AppViewModel vm) async {
  final String report = await vm.buildDiagnosticReport();
  await Clipboard.setData(ClipboardData(text: report));
  if (!context.mounted) {
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('诊断报告已复制到剪贴板')),
  );
}
