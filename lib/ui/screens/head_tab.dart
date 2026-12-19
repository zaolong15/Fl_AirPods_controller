import 'package:flutter/material.dart';

import '../../core/aap/head_codec.dart';
import '../../core/format/java_format.dart';
import '../../core/gestures/gestures.dart';
import '../../core/store/pods_state.dart';
import '../app_view_model.dart';
import '../widgets/section_card.dart';
import '../widgets/toggle_row.dart';

/// Third dashboard tab: head-tracking sensor data, heart-rate toggle and nod /
/// shake gesture learning.
class HeadTab extends StatelessWidget {
  const HeadTab({super.key, required this.viewModel});

  final AppViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final AppViewModel vm = viewModel;
    final PodsUi ui = vm.ui;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildSensorCard(context, vm, ui),
        const SizedBox(height: 12),
        _buildHeartCard(context, vm, ui),
        const SizedBox(height: 12),
        _buildGesturesCard(context, vm, ui),
      ],
    );
  }

  Widget _buildSensorCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    final ThemeData theme = Theme.of(context);
    final HeadSample? head = ui.head;
    final String? receivedAt = ui.headUpdatedAtMs == null
        ? null
        : JavaFormat.clockHms(
            DateTime.fromMillisecondsSinceEpoch(ui.headUpdatedAtMs!),
          );
    final String trackingStatus;
    if (!ui.connected) {
      trackingStatus = '请先连接 AirPods。';
    } else if (!ui.headTracking) {
      trackingStatus = '跟踪未启动，点击「开始」请求传感器数据。';
    } else if (head == null) {
      trackingStatus = '已发送启动请求，尚未收到数据；若一直如此，请检查耳机型号/固件及 AAP 控制连接。';
    } else {
      trackingStatus = '已收到传感器数据 · 最近更新 ${receivedAt ?? '--'}';
    }
    final String valuesText = head == null
        ? '朝向与加速度：等待数据'
        : '朝向 1/2/3：${_fixedHead(head.o1)} / ${_fixedHead(head.o2)} / '
            '${_fixedHead(head.o3)}\n'
            '加速度 水平/垂直：${_fixedHead(head.ax)} / ${_fixedHead(head.ay)}';
    return SectionCard(
      title: '头部传感器跟踪',
      icon: Icons.sensors,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '此页显示 AirPods 回传的原始朝向与加速度，并用于手势识别；'
            '它不会开启 Android 系统空间音频。',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton(
                onPressed: ui.connected && !ui.headTracking
                    ? () {
                        vm.setHeadTracking(true);
                      }
                    : null,
                child: const Text('开始'),
              ),
              OutlinedButton(
                onPressed: ui.connected && ui.headTracking
                    ? () {
                        vm.setHeadTracking(false);
                      }
                    : null,
                child: const Text('停止'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(trackingStatus, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 6),
          Text(valuesText, style: theme.textTheme.bodyMedium),
          if (ui.headRaw.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              '最近一帧 0x0017：${_takeChars(ui.headRaw, 160)}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: () {
                  vm.calibrateHeadMap();
                },
                child: const Text('校准字段映射'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHeartCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    final ThemeData theme = Theme.of(context);
    return SectionCard(
      title: '心率（Pro 3）',
      icon: Icons.favorite_border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          ToggleRow(
            title: '开启心率传感',
            value: ui.hrm,
            enabled: ui.connected,
            onChanged: (bool value) {
              vm.setHrm(value);
            },
          ),
          const SizedBox(height: 4),
          Text(
            '开关通过 AAP 控制项 0x30 下发。心率数据流的 opcode 尚未确认，'
            '开启后只会把未知帧写进诊断日志。',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildGesturesCard(
    BuildContext context,
    AppViewModel vm,
    PodsUi ui,
  ) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final GestureProfile? nod = vm.nod;
    final GestureProfile? shake = vm.shake;
    final String? learning = vm.learning;
    final String nodText = nod == null ? '未录入' : '已录入（轴 ${nod.axis + 1}）';
    final String shakeText = shake == null ? '未录入' : '已录入（轴 ${shake.axis + 1}）';
    return SectionCard(
      title: '点头 / 摇头手势（实验）',
      icon: Icons.gesture,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '朝向数值的轴向和单位没有公开定义，所以需要先各示范一次：'
            '点「录入」后，在 3 秒内大幅度重复做动作。',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 6),
          Text(
            '点头：$nodText　摇头：$shakeText',
            style: theme.textTheme.bodyMedium,
          ),
          if (learning != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              '录入${learning == 'nod' ? '点头' : '摇头'}中，请重复动作…',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              FilledButton(
                onPressed: ui.connected && learning == null
                    ? () {
                        vm.startGestureLearn('nod');
                      }
                    : null,
                child: const Text('录入点头'),
              ),
              FilledButton(
                onPressed: ui.connected && learning == null
                    ? () {
                        vm.startGestureLearn('shake');
                      }
                    : null,
                child: const Text('录入摇头'),
              ),
              OutlinedButton(
                onPressed: () {
                  vm.clearGestures();
                },
                child: const Text('清除录入'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ToggleRow(
            title: '来电时点头接听 / 摇头拒接',
            value: ui.gestureCalls,
            onChanged: (bool value) {
              vm.setGestureCalls(value);
            },
          ),
          const SizedBox(height: 4),
          Text(
            '授权电话权限后，如手势没反应，请断开再连接一次。'
            '来电响铃时才会自动开启头部跟踪。',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

String _fixedHead(int value) {
  return JavaFormat.fixed(JavaFormat.toFloat32(value / 1000.0), 2);
}

String _takeChars(String value, int maxChars) {
  if (value.length <= maxChars) {
    return value;
  }
  return value.substring(0, maxChars);
}
