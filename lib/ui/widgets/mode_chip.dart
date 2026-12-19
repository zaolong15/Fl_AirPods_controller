import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Selectable pill used for noise modes, long-press actions,
/// hearing-protection levels and effect presets.
///
/// Styled after FlClash's compact choice chips: the chosen option is a solid
/// primary pill with on-primary text; others sit on the neutral block fill with
/// no border.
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
    final AppColors colors = AppTheme.colorsOf(context);
    final bool interactive = enabled && onSelected != null;
    final Color foreground = interactive
        ? (selected ? scheme.onPrimary : scheme.onSurface)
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
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: foreground,
      ),
      selectedColor: scheme.primary,
      backgroundColor: colors.block,
      disabledColor: colors.block.withValues(alpha: 0.5),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      pressElevation: 0,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
  }
}
