import 'package:flutter/material.dart';

import '../glass/glass_switch.dart';
import '../theme/app_theme.dart';

/// Switch row with a whole-row tap target and a liquid glass switch.
///
/// The layout and semantics mirror the previous [SwitchListTile] contract:
/// tapping anywhere on the row toggles the value, the title/subtitle stay
/// left-aligned, and an optional [secondary] icon sits at the leading edge.
class ToggleRow extends StatelessWidget {
  const ToggleRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.enabled = true,
    this.secondary,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? subtitle;
  final bool enabled;
  final Widget? secondary;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: title,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.controlRadius),
          onTap: enabled
              ? () {
                  onChanged(!value);
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: <Widget>[
                if (secondary != null) ...<Widget>[
                  secondary!,
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: enabled
                              ? scheme.onSurface
                              : scheme.onSurface.withValues(alpha: 0.38),
                        ),
                      ),
                      if (subtitle != null)
                        Text(subtitle!, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                GlassSwitch(value: value, enabled: enabled),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
