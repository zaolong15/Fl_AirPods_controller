import 'package:flutter/material.dart';

import '../../core/aap/aap_protocol.dart';

/// One battery row: label, rounded progress bar and `"NN%"` / `"--"` value.
///
/// Charging batteries append `" ⚡"` to the percentage, matching the legacy UI.
class BatteryBar extends StatelessWidget {
  const BatteryBar({
    super.key,
    required this.label,
    required this.battery,
    this.color,
  });

  final String label;
  final Battery? battery;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final Battery? b = battery;
    final double fraction = b == null ? 0.0 : b.level.clamp(0, 100) / 100.0;
    final String valueText = b == null
        ? '--'
        : '${b.level}%${b.charge == Charge.charging ? ' ⚡' : ''}';
    final Color activeColor = color ?? scheme.primary;
    return Row(
      children: <Widget>[
        SizedBox(
          width: 28,
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 8,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fraction,
                heightFactor: 1.0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: activeColor,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 56,
          child: Text(
            valueText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
