import 'dart:async';

import 'package:flutter/material.dart';

import '../app_view_model.dart';
import '../glass/glass_shader.dart';
import '../theme/app_theme.dart';
import '../widgets/labeled_slider.dart';
import '../widgets/mode_chip.dart';
import '../widgets/section_card.dart';
import '../widgets/toggle_row.dart';

/// One selectable accent colour preset.
typedef AccentPreset = ({String label, int argb});

/// Built-in Android launcher icon variants (ids must match the aliases in
/// `AndroidManifest.xml` / `AppIconController.kt`).
typedef AppIconOption = ({
  String id,
  String label,
  IconData icon,
  List<int> colors,
});

const List<AccentPreset> kAccentPresets = <AccentPreset>[
  (label: '海蓝', argb: 0xFF2B6EA6),
  (label: '靛紫', argb: 0xFF6B5BD2),
  (label: '玫红', argb: 0xFFC2477A),
  (label: '暖橙', argb: 0xFFC56A2C),
  (label: '松绿', argb: 0xFF2E7D5B),
  (label: '青碧', argb: 0xFF1F7A8C),
  (label: '琥珀', argb: 0xFFA67C1A),
  (label: '石墨', argb: 0xFF4B5563),
];

const List<AppIconOption> kAppIconOptions = <AppIconOption>[
  (
    id: 'default',
    label: '经典',
    icon: Icons.headphones_rounded,
    colors: <int>[0xFFB4532A, 0xFFE4A27E],
  ),
  (
    id: 'glass',
    label: '液态玻璃',
    icon: Icons.water_drop_rounded,
    colors: <int>[0xFF2B6EA6, 0xFF9CC9F5],
  ),
  (
    id: 'wave',
    label: '降噪波形',
    icon: Icons.graphic_eq_rounded,
    colors: <int>[0xFF1F7A8C, 0xFF86D6E0],
  ),
  (
    id: 'pods',
    label: '充电盒',
    icon: Icons.headset_mic_rounded,
    colors: <int>[0xFF6B5BD2, 0xFFB8AFF5],
  ),
];

/// Personalisation screen: manual accent colour, launcher icon, appearance
/// mode, reduce motion and glass diagnostics, persisted through the view model.
class PersonalizationScreen extends StatefulWidget {
  const PersonalizationScreen({super.key, required this.viewModel});

  final AppViewModel viewModel;

  @override
  State<PersonalizationScreen> createState() => _PersonalizationScreenState();
}

class _PersonalizationScreenState extends State<PersonalizationScreen> {
  late final TextEditingController _hexController;

  @override
  void initState() {
    super.initState();
    _hexController = TextEditingController(
      text: _formatHex(widget.viewModel.accentArgb),
    );
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  static String _formatHex(int? argb) {
    if (argb == null) return '';
    final int rgb = argb & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static int? _parseHex(String raw) {
    String text = raw.trim();
    if (text.startsWith('#')) text = text.substring(1);
    if (text.length == 6) text = 'FF$text';
    if (!RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(text)) return null;
    return int.parse(text, radix: 16);
  }

  void _applyHex() {
    final int? value = _parseHex(_hexController.text);
    if (value == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入 6 位十六进制颜色，例如 #2B6EA6')),
      );
      return;
    }
    unawaited(widget.viewModel.setAccentArgb(value));
    _hexController.text = _formatHex(value);
    _hexController.selection = TextSelection.collapsed(
      offset: _hexController.text.length,
    );
    FocusScope.of(context).unfocus();
  }

  Future<void> _selectIcon(String id) async {
    final bool ok = await widget.viewModel.setAppIconVariant(id);
    if (!mounted) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok ? '已切换应用图标，部分启动器可能需要重启桌面后生效' : '切换应用图标失败，请稍后重试',
        ),
      ),
    );
  }

  Future<void> _resetAll() async {
    unawaited(widget.viewModel.setAccentArgb(null));
    unawaited(widget.viewModel.setThemeMode(ThemeMode.system));
    unawaited(widget.viewModel.setReduceMotion(false));
    unawaited(widget.viewModel.setGlassRefractionPercent(100));
    unawaited(widget.viewModel.setLiveGlassBackdrop(true));
    _hexController.clear();
    final bool iconOk = await widget.viewModel.setAppIconVariant('default');
    if (!mounted || iconOk) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      const SnackBar(content: Text('已恢复其他个性化设置，但切换应用图标失败，请稍后重试')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppViewModel vm = widget.viewModel;
    final AppColors colors = AppTheme.colorsOf(context);
    return Scaffold(
      backgroundColor: colors.page,
      appBar: AppBar(
        backgroundColor: colors.page,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        title: const Text('个性化与外观'),
      ),
      body: ListenableBuilder(
        listenable: vm,
        builder: (BuildContext context, Widget? _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _buildAccentCard(context, vm),
                    const SizedBox(height: 12),
                    _buildIconCard(context, vm),
                    const SizedBox(height: 12),
                    _buildAppearanceCard(context, vm),
                    const SizedBox(height: 12),
                    _buildGlassCard(context, vm),
                    const SizedBox(height: 16),
                    Center(
                      child: OutlinedButton.icon(
                        onPressed: _resetAll,
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: const Text('恢复默认个性化'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildAccentCard(BuildContext context, AppViewModel vm) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    final int? accent = vm.accentArgb;
    final Color effective = vm.themeSeed;
    final bool customAccent = accent != null &&
        !kAccentPresets.any((AccentPreset p) => p.argb == accent);
    return SectionCard(
      title: '强调色',
      icon: Icons.palette_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '默认跟随正在播放的专辑封面取色；也可以手动固定一个强调色。',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: effective,
                  shape: BoxShape.circle,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: effective.withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  accent == null
                      ? '当前：跟随专辑封面'
                      : '当前：手动强调色 ${_formatHex(accent)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: <Widget>[
              _ColorSwatch(
                label: '跟随封面',
                selected: accent == null,
                onTap: () {
                  _hexController.clear();
                  unawaited(vm.setAccentArgb(null));
                },
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              for (final AccentPreset preset in kAccentPresets)
                _ColorSwatch(
                  label: preset.label,
                  color: Color(preset.argb),
                  selected: accent == preset.argb,
                  onTap: () {
                    _hexController.text = _formatHex(preset.argb);
                    unawaited(vm.setAccentArgb(preset.argb));
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _hexController,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (String _) => _applyHex(),
                  decoration: InputDecoration(
                    labelText: '自定义颜色（#RRGGBB）',
                    hintText: '#2B6EA6',
                    prefixIcon: const Icon(Icons.colorize_rounded, size: 18),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _applyHex,
                child: const Text('应用'),
              ),
            ],
          ),
          if (customAccent) ...<Widget>[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '已使用自定义颜色 ${_formatHex(accent)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.success,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildIconCard(BuildContext context, AppViewModel vm) {
    final ThemeData theme = Theme.of(context);
    return SectionCard(
      title: '应用图标',
      icon: Icons.apps_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '选择桌面图标样式（内置 4 套自适应图标，切换后部分启动器需要重启桌面或等待刷新）。',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double width =
                  (constraints.maxWidth - 10) / 2; // two columns
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  for (final AppIconOption option in kAppIconOptions)
                    SizedBox(
                      width: width < 140 ? constraints.maxWidth : width,
                      child: _AppIconTile(
                        option: option,
                        selected: vm.appIconVariant == option.id,
                        onTap: () => _selectIcon(option.id),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAppearanceCard(BuildContext context, AppViewModel vm) {
    final ThemeData theme = Theme.of(context);
    return SectionCard(
      title: '外观与动效',
      icon: Icons.brightness_6_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('主题模式', style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              ModeChip(
                label: '跟随系统',
                selected: vm.themeMode == ThemeMode.system,
                onSelected: () {
                  unawaited(vm.setThemeMode(ThemeMode.system));
                },
              ),
              ModeChip(
                label: '浅色',
                selected: vm.themeMode == ThemeMode.light,
                onSelected: () {
                  unawaited(vm.setThemeMode(ThemeMode.light));
                },
              ),
              ModeChip(
                label: '深色',
                selected: vm.themeMode == ThemeMode.dark,
                onSelected: () {
                  unawaited(vm.setThemeMode(ThemeMode.dark));
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          ToggleRow(
            title: '减少动画',
            subtitle: '关闭液态玻璃按压与滑动弹簧动画（系统开启减弱动效时同样生效）',
            value: vm.reduceMotion,
            onChanged: (bool on) {
              unawaited(vm.setReduceMotion(on));
            },
          ),
        ],
      ),
    );
  }

  Widget _buildGlassCard(BuildContext context, AppViewModel vm) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String status;
    if (!GlassShaders.filterSupported) {
      status = '当前渲染器不支持实时折射，使用绘制玻璃回退（非 Impeller）。';
    } else if (GlassShaders.ready) {
      status = '实时折射着色器已就绪（Impeller BackdropFilter + GLSL）。';
    } else {
      status = '实时折射着色器正在加载或加载失败，当前使用绘制玻璃回退。';
    }
    return SectionCard(
      title: '液态玻璃',
      icon: Icons.water_drop_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '底部导航栏和噪声模式切换支持按住拖动 / 轻扫滑动玻璃透镜；'
            '滑块按住时展开为折射透镜。',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.colorsOf(context).block,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  GlassShaders.ready
                      ? Icons.check_circle_rounded
                      : Icons.info_outline_rounded,
                  size: 18,
                  color: GlassShaders.ready ? scheme.primary : scheme.outline,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    status,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ToggleRow(
            title: '实时背景折射',
            subtitle: '关闭后所有液态玻璃使用绘制回退（省电 / 低端设备 / 不需要实时折射时）',
            value: vm.liveGlassBackdrop,
            onChanged: (bool on) {
              unawaited(vm.setLiveGlassBackdrop(on));
            },
          ),
          const SizedBox(height: 6),
          LabeledSlider(
            label: '折射强度',
            value: vm.glassRefractionPercent,
            min: 0,
            max: 150,
            enabled: true,
            onCommit: (int value) {
              unawaited(vm.setGlassRefractionPercent(value));
            },
            displayText: (int value) => '折射强度：$value%（仅 Impeller 实时折射生效）',
          ),
        ],
      ),
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
    this.child,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    final bool darkSwatch = color != null && color!.computeLuminance() < 0.45;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color ?? colors.block,
              border: Border.all(
                color: selected ? scheme.primary : colors.divider,
                width: selected ? 3 : 1,
              ),
              boxShadow: selected
                  ? <BoxShadow>[
                      BoxShadow(
                        color: scheme.primary.withValues(alpha: 0.28),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : const <BoxShadow>[],
            ),
            child: selected
                ? Icon(
                    Icons.check_rounded,
                    size: 20,
                    color: darkSwatch ? Colors.white : const Color(0xFF1A1C1F),
                  )
                : child,
          ),
        ),
      ),
    );
  }
}

class _AppIconTile extends StatelessWidget {
  const _AppIconTile({
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final AppIconOption option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    return Tooltip(
      message: option.label,
      child: Semantics(
        button: true,
        selected: selected,
        label: '应用图标：${option.label}',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppTheme.controlRadius + 4),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: selected
                    ? scheme.primary.withValues(alpha: 0.10)
                    : colors.block,
                borderRadius: BorderRadius.circular(
                  AppTheme.controlRadius + 4,
                ),
                border: Border.all(
                  color: selected ? scheme.primary : Colors.transparent,
                  width: 1.6,
                ),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[
                          Color(option.colors.first),
                          Color(option.colors.last),
                        ],
                      ),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: Color(option.colors.first).withValues(
                            alpha: 0.25,
                          ),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Icon(option.icon, color: Colors.white, size: 25),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      option.label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                  ),
                  if (selected)
                    Icon(Icons.check_circle_rounded, color: scheme.primary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
