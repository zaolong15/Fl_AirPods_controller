import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Selectable option chip used for noise modes, long-press actions,
/// hearing-protection levels and effect presets.
class ModeChip extends StatelessWidget {
  const ModeChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
  });

  final String label;
  final bool selected;
  final VoidCallback? onSelected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool interactive = enabled && onSelected != null;
    final Color foreground = interactive
        ? (selected ? scheme.onPrimaryContainer : scheme.onSurface)
        : scheme.onSurface.withValues(alpha: 0.38);
    return ChoiceChip(
      selected: selected,
      onSelected: interactive
          ? (bool _) {
              onSelected!();
            }
          : null,
      label: Text(label),
      showCheckmark: false,
      labelStyle: theme.textTheme.labelLarge?.copyWith(color: foreground),
      selectedColor: scheme.primaryContainer,
      backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
      side: BorderSide(
        color: selected && interactive
            ? scheme.primary.withValues(alpha: 0.55)
            : scheme.outlineVariant.withValues(alpha: 0.7),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.controlRadius),
      ),
    );
  }
}
