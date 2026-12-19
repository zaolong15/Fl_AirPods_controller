import 'package:flutter/material.dart';

import '../../core/audio/effects.dart';
import '../../core/format/java_format.dart';
import '../../core/store/pods_state.dart';
import '../app_view_model.dart';
import '../widgets/app_slider.dart';
import '../widgets/labeled_slider.dart';
import '../widgets/mode_chip.dart';
import '../widgets/section_card.dart';
import '../widgets/toggle_row.dart';

/// Second dashboard tab: system audio effects, earbud-side EQ and the
/// read-only Android spatializer status.
class EffectsTab extends StatelessWidget {
  const EffectsTab({super.key, required this.viewModel});

  final AppViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final AppViewModel vm = viewModel;
    final FxUi fx = vm.fx;
    final PodsUi ui = vm.ui;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildSystemEffectsCard(context, vm, fx),
        const SizedBox(height: 12),
        _buildEarbudEqCard(context, vm, ui),
        const SizedBox(height: 12),
        _buildSpatialCard(context, vm),
      ],
    );
  }

  Widget _buildSystemEffectsCard(
    BuildContext context,
    AppViewModel vm,
    FxUi fx,
  ) {
    final ThemeData theme = Theme.of(context);
    final String globalLabel = _globalSessionLabel(fx.globalAttached);
    return SectionCard(
      title: '均衡器 / 音效',
      icon: Icons.graphic_eq,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ToggleRow(
            title: '启用',
            value: fx.enabled,
            onChanged: vm.setFxEnabled,
          ),
          const SizedBox(height: 4),
          Text(
            '已挂载的播放器音频会话：${fx.sessions}　全局会话：$globalLabel',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          Text(
            '只对会广播音频会话的播放器生效（Spotify、YouTube Music、'
            '多数本地播放器）。若系统自带的小米音效 / 杜比处于开启状态，'
            '可能与之冲突。',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final String preset in vm.presetNames)
                ModeChip(
                  label: preset,
                  selected: fx.preset == preset,
                  onSelected: () {
                    vm.setFxPreset(preset);
                  },
                ),
            ],
          ),
          for (int i = 0; i < fx.freqsHz.length; i++)
            _buildBandRow(context, vm, fx, i),
          const SizedBox(height: 10),
          Text(
            '低音增强：${fx.bass ~/ 10}%',
            style: theme.textTheme.bodySmall,
          ),
          AppSlider(
            value: fx.bass.toDouble().clamp(0, 1000).toDouble(),
            min: 0,
            max: 1000,
            onChanged: (double value) {
              vm.setFxBass(value.toInt());
            },
          ),
          const SizedBox(height: 6),
          Text(
            '虚拟环绕：${fx.virt ~/ 10}%',
            style: theme.textTheme.bodySmall,
          ),
          AppSlider(
            value: fx.virt.toDouble().clamp(0, 1000).toDouble(),
            min: 0,
            max: 1000,
            onChanged: (double value) {
              vm.setFxVirt(value.toInt());
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBandRow(
    BuildContext context,
    AppViewModel vm,
    FxUi fx,
    int index,
  ) {
    final ThemeData theme = Theme.of(context);
    final int hz = fx.freqsHz[index];
    final int value = index < fx.bands.length ? fx.bands[index] : 0;
    final double minMb = fx.minMb.toDouble();
    final double maxMb =
        fx.maxMb > fx.minMb ? fx.maxMb.toDouble() : minMb + 1.0;
    final String frequencyLabel = hz >= 1000
        ? '${JavaFormat.fixed(JavaFormat.toFloat32(hz / 1000.0), 1)} kHz'
        : '$hz Hz';
    final String gainLabel =
        '${JavaFormat.signedFixed(JavaFormat.toFloat32(value / 100.0), 1)} dB';
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '$frequencyLabel：$gainLabel',
            style: theme.textTheme.bodySmall,
          ),
          AppSlider(
            value: value.toDouble().clamp(minMb, maxMb).toDouble(),
            min: minMb,
            max: maxMb,
            onChanged: (double newValue) {
              vm.setFxBand(index, newValue.toInt());
            },
          ),
        ],
      ),
    );
  }

  Widget _buildEarbudEqCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    final ThemeData theme = Theme.of(context);
    return SectionCard(
      title: '耳机端均衡器',
      icon: Icons.equalizer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ToggleRow(
            title: '启用（写入耳机，对所有播放器生效）',
            value: ui.eqOn,
            onChanged: (bool value) {
              vm.setEq(value, ui.eqLow, ui.eqMid, ui.eqHigh);
            },
          ),
          const SizedBox(height: 4),
          LabeledSlider(
            label: '低频',
            value: ui.eqLow,
            enabled: ui.connected,
            onCommit: (int value) {
              vm.setEq(ui.eqOn, value, ui.eqMid, ui.eqHigh);
            },
          ),
          LabeledSlider(
            label: '中频',
            value: ui.eqMid,
            enabled: ui.connected,
            onCommit: (int value) {
              vm.setEq(ui.eqOn, ui.eqLow, value, ui.eqHigh);
            },
          ),
          LabeledSlider(
            label: '高频',
            value: ui.eqHigh,
            enabled: ui.connected,
            onCommit: (int value) {
              vm.setEq(ui.eqOn, ui.eqLow, ui.eqMid, value);
            },
          ),
          const SizedBox(height: 4),
          Text(
            '与上方系统级 EQ 是两套：这里改的是耳机内部 EQ（opcode 0x63），'
            '对所有播放器生效。',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildSpatialCard(BuildContext context, AppViewModel vm) {
    final ThemeData theme = Theme.of(context);
    return SectionCard(
      title: '系统空间音频状态（只读）',
      icon: Icons.audiotrack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(vm.spatializerInfo, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 6),
          Text(
            'Android 的空间音频由系统控制，普通 App 无法替你打开或喂入 '
            'AirPods 的头部追踪数据。可以去系统设置里查看。',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: vm.openSoundSettings,
              icon: const Icon(Icons.settings, size: 18),
              label: const Text('打开系统声音设置'),
            ),
          ),
        ],
      ),
    );
  }
}

String _globalSessionLabel(bool? attached) {
  if (attached == true) {
    return '可用';
  }
  if (attached == false) {
    return '被系统拒绝';
  }
  return '未尝试';
}
