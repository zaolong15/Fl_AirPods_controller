import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A Material slider with FlClash-style rounded, low-contrast styling.
/// Disabling is expressed by passing no callbacks; [enabled] controls both
/// [Slider.onChanged] and [Slider.onChangeEnd].
class AppSlider extends StatelessWidget {
  const AppSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 100,
    this.divisions,
    this.onChangeEnd,
    this.enabled = true,
  });

  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double>? onChangeEnd;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    final double safeValue = value.clamp(min, max).toDouble();
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 5,
        activeTrackColor: scheme.primary,
        inactiveTrackColor: colors.inset,
        disabledActiveTrackColor: scheme.onSurface.withValues(alpha: 0.18),
        disabledInactiveTrackColor: scheme.onSurface.withValues(alpha: 0.08),
        thumbColor: scheme.primary,
        disabledThumbColor: scheme.onSurface.withValues(alpha: 0.3),
        overlayColor: scheme.primary.withValues(alpha: 0.14),
        trackShape: const RoundedRectSliderTrackShape(),
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 9,
          disabledThumbRadius: 8,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
      ),
      child: Slider(
        value: safeValue,
        min: min,
        max: max,
        divisions: divisions,
        onChanged: enabled ? onChanged : null,
        onChangeEnd: enabled ? onChangeEnd : null,
      ),
    );
  }
}
