import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Semantic tone for [InfoBanner].
enum InfoBannerTone { info, warning, error, success }

/// Tonal rounded banner for explanations, warnings and errors.
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.message,
    this.title,
    this.icon,
    this.tone = InfoBannerTone.info,
    this.action,
  });

  final String message;
  final String? title;
  final IconData? icon;
  final InfoBannerTone tone;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final (Color background, Color foreground) = switch (tone) {
      InfoBannerTone.info => (
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
        ),
      InfoBannerTone.warning => (
          scheme.tertiaryContainer,
          scheme.onTertiaryContainer,
        ),
      InfoBannerTone.error => (
          scheme.errorContainer,
          scheme.onErrorContainer,
        ),
      InfoBannerTone.success => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
        ),
    };
    final IconData resolvedIcon = icon ??
        switch (tone) {
          InfoBannerTone.info => Icons.info_outline,
          InfoBannerTone.warning => Icons.warning_amber,
          InfoBannerTone.error => Icons.error_outline,
          InfoBannerTone.success => Icons.check_circle_outline,
        };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppTheme.controlRadius + 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(resolvedIcon, size: 20, color: foreground),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (title != null) ...<Widget>[
                  Text(
                    title!,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: foreground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: foreground,
                    height: 1.45,
                  ),
                ),
                if (action != null) ...<Widget>[
                  const SizedBox(height: 8),
                  action!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
