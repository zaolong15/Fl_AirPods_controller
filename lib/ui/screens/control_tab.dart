import 'package:flutter/material.dart';

import '../../core/aap/aap_protocol.dart';
import '../../core/ble/ble_battery.dart';
import '../../core/store/pods_state.dart';
import '../app_view_model.dart';
import '../glass/glass_noise_control.dart';
import '../glass/liquid_glass.dart';
import '../theme/app_theme.dart';
import '../widgets/battery_bar.dart';
import '../widgets/info_banner.dart';
import '../widgets/labeled_slider.dart';
import '../widgets/mode_chip.dart';
import '../widgets/now_playing_entry_card.dart';
import '../widgets/section_card.dart';
import '../widgets/toggle_row.dart';
import 'personalization_screen.dart';

/// First dashboard tab: now-playing entry, device/battery overview, connection
/// pickers, noise control, hearing assist, touch, hearing protection,
/// automation and rename.
class ControlTab extends StatefulWidget {
  const ControlTab({
    super.key,
    required this.viewModel,
    required this.onOpenPlayer,
    this.onOpenPersonalization,
  });

  final AppViewModel viewModel;
  final VoidCallback onOpenPlayer;

  /// Opens the personalization screen. When omitted, the entry card pushes
  /// the route directly (keeps standalone widget tests simple).
  final VoidCallback? onOpenPersonalization;

  @override
  State<ControlTab> createState() => _ControlTabState();
}

class _ControlTabState extends State<ControlTab> {
  final TextEditingController _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppViewModel vm = widget.viewModel;
    final PodsUi ui = vm.ui;
    final List<Widget> left = <Widget>[
      NowPlayingEntryCard(viewModel: vm, onOpen: widget.onOpenPlayer),
      const SizedBox(height: 12),
      _buildPersonalizationCard(context, vm),
      const SizedBox(height: 12),
      _buildDeviceCard(context, vm, ui),
      if (!ui.connected && ui.ble != null) ...<Widget>[
        const SizedBox(height: 12),
        _buildBleCard(context, ui, ui.ble!),
      ],
      if (!ui.connected) ...<Widget>[
        const SizedBox(height: 12),
        _buildBondedCard(context, vm, ui),
      ],
      const SizedBox(height: 12),
      _buildNoiseCard(context, vm, ui),
      const SizedBox(height: 12),
    ];
    final List<Widget> right = <Widget>[
      _buildAssistCard(context, vm, ui),
      const SizedBox(height: 12),
      _buildTouchCard(context, vm, ui),
      const SizedBox(height: 12),
      _buildHearingProtectionCard(context, vm, ui),
      const SizedBox(height: 12),
      _buildAutomationCard(context, vm, ui),
      const SizedBox(height: 12),
      _buildRenameCard(context, vm, ui),
    ];
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxWidth >= 800) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: left,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: right,
                ),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[...left, ...right],
        );
      },
    );
  }

  Widget _buildDeviceCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    final Part leftPart = ui.swapLeftRight ? Part.right : Part.left;
    final Part rightPart = ui.swapLeftRight ? Part.left : Part.right;
    final Meta? meta = ui.meta;
    final String deviceName =
        ui.deviceName.isNotEmpty ? ui.deviceName : 'AirPods';
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(AppTheme.largeCardRadius),
        boxShadow: colors.cardShadow,
      ),
      child: Stack(
        children: <Widget>[
          Positioned(
            right: -54,
            top: -70,
            child: IgnorePointer(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: <Color>[
                      scheme.primary.withValues(alpha: 0.26),
                      scheme.primary.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          _HeroStatusLabel(ui: ui),
                          const SizedBox(height: 10),
                          Text(
                            deviceName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            ui.status,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    _HeroActionButton(viewModel: vm, ui: ui),
                  ],
                ),
                const SizedBox(height: 16),
                BatteryBar(label: '左', battery: ui.battery[leftPart]),
                const SizedBox(height: 8),
                BatteryBar(label: '右', battery: ui.battery[rightPart]),
                const SizedBox(height: 8),
                BatteryBar(label: '盒', battery: ui.battery[Part.case_]),
                if (meta != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    '${meta.name ?? ''} · ${meta.model ?? ''} · '
                    '固件 ${meta.firmware ?? ''}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  '佩戴：${_earName(ui.ear.$1)} / ${_earName(ui.ear.$2)}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    if (ui.connected || ui.connecting)
                      _GlassPillButton(
                        icon: Icons.link_off,
                        label: '断开',
                        onPressed: () {
                          vm.disconnectDevice();
                        },
                      ),
                    _GlassPillButton(
                      icon:
                          vm.ringerActive ? Icons.stop_circle : Icons.volume_up,
                      label: vm.ringerActive ? '停止响铃' : '响铃定位',
                      onPressed: () {
                        vm.toggleRinger();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBleCard(
    BuildContext context,
    PodsUi ui,
    BleReading ble,
  ) {
    final ThemeData theme = Theme.of(context);
    String fmt(int? value, bool charging) {
      final String level = value == null ? '--' : '$value%';
      return charging ? '$level ⚡' : level;
    }

    final String left = ui.swapLeftRight
        ? fmt(ble.right, ble.chargeR)
        : fmt(ble.left, ble.chargeL);
    final String right = ui.swapLeftRight
        ? fmt(ble.left, ble.chargeL)
        : fmt(ble.right, ble.chargeR);
    final String box = fmt(ble.caseBattery, ble.chargeCase);
    return SectionCard(
      title: '离线电量（BLE 广播，实验）',
      icon: Icons.bluetooth_searching,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('左 $left　右 $right　盒 $box', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 6),
          Text(
            '信号 ${ble.rssi} dBm。取的是附近信号最强的一副 AirPods，'
            '周围有别人的可能读到别人的。',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildBondedCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    final ThemeData theme = Theme.of(context);
    final List<BondedDeviceInfo> devices = vm.bondedDevices;
    return SectionCard(
      title: '选择已配对的设备',
      icon: Icons.devices_other,
      trailing: IconButton(
        onPressed: () {
          vm.refreshBondedDevices();
        },
        tooltip: '刷新已配对设备',
        icon: const Icon(Icons.refresh),
      ),
      child: devices.isEmpty
          ? Text(
              '没有已配对设备，或还没授予蓝牙权限。请先在系统设置里把 AirPods 配对。',
              style: theme.textTheme.bodySmall,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (int i = 0; i < devices.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                    decoration: BoxDecoration(
                      color: AppTheme.colorsOf(context).block,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppTheme.colorsOf(context).inset,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.headphones_rounded,
                            size: 19,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                devices[i].displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                devices[i].address,
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: ui.connecting
                              ? null
                              : () {
                                  vm.connectDevice(devices[i].address);
                                },
                          child: const Text('连接'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _buildPersonalizationCard(BuildContext context, AppViewModel vm) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.largeCardRadius),
        onTap: () {
          final VoidCallback? open = widget.onOpenPersonalization;
          if (open != null) {
            open();
            return;
          }
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (BuildContext _) => PersonalizationScreen(viewModel: vm),
            ),
          );
        },
        child: Ink(
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(AppTheme.largeCardRadius),
            boxShadow: colors.cardShadow,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
            child: Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.palette_outlined,
                    size: 21,
                    color: scheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        '个性化与外观',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '强调色 · 应用图标 · 主题 · 液态玻璃',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNoiseCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    return SectionCard(
      title: '噪声控制',
      icon: Icons.tune,
      trailing: ModeChip(
        label: '关闭',
        selected: ui.noise == NoiseMode.off,
        enabled: ui.connected,
        onSelected: () {
          vm.setNoise(NoiseMode.off);
        },
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Unified liquid-glass noise slider: 通透 → 自适应·低/高（连续强度）
          // → 降噪; pull down or long-press in adaptive mode to fine-tune.
          GlassNoiseControl(
            noise: ui.noise,
            adaptiveLevel: ui.adaptiveLevel,
            enabled: ui.connected,
            liveBackdrop: ui.connected,
            onModeSelected: vm.setNoise,
            onAdaptiveLevel: vm.setAdaptiveLevel,
          ),
          const SizedBox(height: 2),
          ToggleRow(
            title: '对话感知（AirPods 端）',
            value: ui.convAware == true,
            enabled: ui.connected,
            onChanged: (bool value) {
              vm.setConvAware(value);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAssistCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    final ThemeData theme = Theme.of(context);
    return SectionCard(
      title: '耳机调节 / 通透细调',
      icon: Icons.hearing,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '增音、音调、平衡通过 AAP 控制项 0x33 下发；'
            '「降低环境噪声」与「自我声音增音」走 ATT 通道，本版本尚未接入。',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          LabeledSlider(
            label: '增音',
            value: ui.assistAmp,
            enabled: ui.connected,
            onCommit: (int value) {
              vm.setAssist(value, ui.assistTone, ui.assistBalance);
            },
          ),
          LabeledSlider(
            label: '音调',
            value: ui.assistTone,
            enabled: ui.connected,
            onCommit: (int value) {
              vm.setAssist(ui.assistAmp, value, ui.assistBalance);
            },
          ),
          LabeledSlider(
            label: '平衡',
            value: ui.assistBalance,
            enabled: ui.connected,
            onCommit: (int value) {
              vm.setAssist(ui.assistAmp, ui.assistTone, value);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTouchCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    final ThemeData theme = Theme.of(context);
    return SectionCard(
      title: '触控',
      icon: Icons.touch_app,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('长按耳机柄的动作', style: theme.textTheme.bodySmall),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (int i = 0; i < AapCtl.CLICK_HOLD_LABELS.length; i++)
                ModeChip(
                  label: AapCtl.CLICK_HOLD_LABELS[i],
                  selected: ui.clickHold == i,
                  enabled: ui.connected,
                  onSelected: () {
                    vm.setClickHold(i);
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '取值顺序按 Apple 设置页推断，耳机回包后选中项会自动纠正。',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildHearingProtectionCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    final ThemeData theme = Theme.of(context);
    return SectionCard(
      title: '听力保护',
      icon: Icons.shield,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ToggleRow(
            title: '降低高音量 / 听力保护',
            value: ui.hearingProtect,
            enabled: ui.connected,
            onChanged: (bool value) {
              vm.setHearingProtect(value);
            },
          ),
          const SizedBox(height: 4),
          Text(
            '上限等级：${ui.ppeCap == 0 ? '未设置' : '档 ${ui.ppeCap}'}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final int level in const <int>[1, 2, 3])
                ModeChip(
                  label: '档 $level',
                  selected: ui.ppeCap == level,
                  enabled: ui.connected,
                  onSelected: () {
                    vm.setPpeCap(level);
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Pro 3 的 EN 352 保护把上限压到 82 dBA；这里下发的是耳机端等级，'
            '具体分贝由固件决定。',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildAutomationCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    return SectionCard(
      title: '自动化',
      icon: Icons.autorenew,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ToggleRow(
            title: '摘下耳机自动暂停 / 戴上恢复',
            value: ui.autoPause,
            onChanged: vm.setAutoPause,
          ),
          ToggleRow(
            title: '摘下任意一只就暂停',
            value: ui.pauseOnAnyRemoval,
            onChanged: vm.setPauseOnAnyRemoval,
          ),
          ToggleRow(
            title: '你说话时自动降低媒体音量',
            value: ui.caDuck,
            onChanged: vm.setCaDuck,
          ),
          ToggleRow(
            title: '交换左右电量显示（若与实际相反）',
            value: ui.swapLeftRight,
            onChanged: vm.setSwapLeftRight,
          ),
          ToggleRow(
            title: '待命模式：AirPods 连上手机后自动接管（常驻通知）',
            value: ui.standby,
            onChanged: (bool value) {
              vm.setStandby(value);
            },
          ),
          if (ui.standby && ui.deviceAddress.isEmpty) ...<Widget>[
            const SizedBox(height: 4),
            const InfoBanner(
              tone: InfoBannerTone.warning,
              message: '待命需要先手动连接成功一次，用来记住你的 AirPods。',
            ),
          ],
          ToggleRow(
            title: '连不上时用 BLE 广播读取电量（实验）',
            value: ui.bleFallback,
            onChanged: vm.setBleFallback,
          ),
          ToggleRow(
            title: '来电时点头接听 / 摇头拒接',
            value: ui.gestureCalls,
            onChanged: (bool value) {
              vm.setGestureCalls(value);
            },
          ),
          if (vm.isXiaomi || vm.isHyperOs) ...<Widget>[
            const SizedBox(height: 12),
            _buildXiaomiGuidance(context, vm),
          ],
        ],
      ),
    );
  }

  Widget _buildXiaomiGuidance(BuildContext context, AppViewModel vm) {
    final ThemeData theme = Theme.of(context);
    final String version = (vm.hyperOsVersion ?? '').trim();
    final String systemName = vm.isHyperOs
        ? (version.isEmpty ? 'Xiaomi HyperOS' : 'Xiaomi HyperOS $version')
        : '小米系统';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        InfoBanner(
          tone: InfoBannerTone.warning,
          title: '$systemName 适配建议',
          message: '小米系统请把本 App 设为「无限制」省电策略并允许自启动，'
              '否则待命模式会被系统杀掉。',
        ),
        if (vm.isHyperOs) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            'HyperOS 3 / 4 的后台限制更严格：请允许自启动，并把省电策略设为「无限制」。',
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
          ],
        ),
      ],
    );
  }

  Widget _buildRenameCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    final ThemeData theme = Theme.of(context);
    final bool canApply =
        ui.connected && _nameController.text.trim().isNotEmpty;
    return SectionCard(
      title: '重命名',
      icon: Icons.edit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            controller: _nameController,
            onChanged: (String _) {
              setState(() {});
            },
            onSubmitted: (String value) {
              if (ui.connected && value.trim().isNotEmpty) {
                vm.rename(value);
              }
            },
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(labelText: '新名称'),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: canApply
                  ? () {
                      vm.rename(_nameController.text);
                    }
                  : null,
              child: const Text('应用'),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '改名后需要在系统里取消配对再重新配对，名字才会在安卓端生效。',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _HeroStatusLabel extends StatelessWidget {
  const _HeroStatusLabel({required this.ui});

  final PodsUi ui;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    final Color dot;
    final Color background;
    final Color foreground;
    final String label;
    if (ui.connected) {
      dot = colors.success;
      background = colors.successContainer;
      foreground = colors.onSuccessContainer;
      label = '已连接';
    } else if (ui.connecting) {
      dot = colors.warning;
      background = colors.warningContainer;
      foreground = colors.onWarningContainer;
      label = '连接中…';
    } else {
      dot = scheme.outline;
      background = colors.block;
      foreground = scheme.onSurfaceVariant;
      label = '未连接';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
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

class _HeroActionButton extends StatelessWidget {
  const _HeroActionButton({required this.viewModel, required this.ui});

  final AppViewModel viewModel;
  final PodsUi ui;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool active = ui.connected || ui.connecting;
    final bool canReconnect = !active && ui.deviceAddress.isNotEmpty;
    final VoidCallback? onTap = active
        ? () {
            viewModel.disconnectDevice();
          }
        : (canReconnect
            ? () {
                viewModel.connectDevice(ui.deviceAddress);
              }
            : null);
    final String tooltip =
        active ? '断开' : (canReconnect ? '连接已记住的 AirPods' : '请在下方选择设备连接');
    final IconData icon =
        active ? Icons.link_off_rounded : Icons.bluetooth_searching_rounded;
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    final Color foreground = onTap == null
        ? scheme.onSurface.withValues(alpha: 0.38)
        : scheme.onPrimary;
    final LiquidGlassStyle style = onTap == null
        ? LiquidGlassStyle.frosted(
            borderRadius: 32,
            frost: 0.46,
            refraction: 0.42,
            rimIntensity: 0.36,
          )
        : LiquidGlassStyle.tinted(
            scheme.primary,
            borderRadius: 32,
            tintOpacity: 0.80,
            frost: 0.14,
            refraction: 1.18,
            rimIntensity: 0.68,
            shadow: <BoxShadow>[
              BoxShadow(
                color: scheme.primary.withValues(alpha: dark ? 0.34 : 0.28),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.30 : 0.12),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          );
    return LiquidGlassButton(
      designHeight: 64,
      enabled: onTap != null,
      onTap: onTap,
      tooltip: tooltip,
      semanticLabel: tooltip,
      style: style,
      child: SizedBox(
        width: 64,
        height: 64,
        child: Icon(icon, size: 28, color: foreground),
      ),
    );
  }
}

/// Pill action on the hero card drawn as a liquid glass button.
class _GlassPillButton extends StatelessWidget {
  const _GlassPillButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    final bool dark = theme.brightness == Brightness.dark;
    final bool enabled = onPressed != null;
    final LiquidGlassStyle style = LiquidGlassStyle(
      material: LiquidGlassMaterial.clear,
      tint: colors.card,
      tintOpacity: dark ? 0.32 : 0.48,
      frostOverride: enabled ? (dark ? 0.24 : 0.30) : 0.36,
      borderRadius: 999,
      refraction: enabled ? 0.92 : 0.4,
      rimIntensity: enabled ? 0.58 : 0.34,
      shadow: <BoxShadow>[
        BoxShadow(
          color: Colors.black.withValues(alpha: dark ? 0.28 : 0.10),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    );
    final Color foreground =
        enabled ? scheme.primary : scheme.onSurface.withValues(alpha: 0.38);
    return LiquidGlassButton(
      designHeight: 40,
      enabled: enabled,
      onTap: onPressed,
      style: style,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      useBackdrop: false,
      child: SizedBox(
        height: 40,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 18, color: foreground),
            const SizedBox(width: 6),
            Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _earName(Ear ear) {
  return switch (ear) {
    Ear.inEar => 'IN_EAR',
    Ear.out => 'OUT',
    Ear.inCase => 'IN_CASE',
    Ear.unknown => 'UNKNOWN',
  };
}
