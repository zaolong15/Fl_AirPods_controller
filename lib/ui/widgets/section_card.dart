import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Rounded tonal card used across the dashboard pages.
///
/// Follows the FlClash surface rules: cards step apart from the page by fill
/// tone and a soft shadow rather than a structural border. [trailing] is
/// rendered at the right side of the header row; [action] is an optional
/// footer aligned to the right below [child].
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    this.icon,
    this.trailing,
    this.action,
    this.padding = const EdgeInsets.all(18),
    this.child,
  });

  final String title;
  final IconData? icon;
  final Widget? trailing;
  final Widget? action;
  final EdgeInsetsGeometry padding;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    return DecoratedBox(
      decoration: AppTheme.cardDecoration(context),
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                if (icon != null) ...<Widget>[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.inset,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      icon,
                      size: 19,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (trailing != null) ...<Widget>[
                  const SizedBox(width: 8),
                  trailing!,
                ],
              ],
            ),
            if (child != null) ...<Widget>[
              const SizedBox(height: 12),
              child!,
            ],
            if (action != null) ...<Widget>[
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerRight, child: action!),
            ],
          ],
        ),
      ),
    );
  }
}
