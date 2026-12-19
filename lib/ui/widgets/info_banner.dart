import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Semantic tone for [InfoBanner].
enum InfoBannerTone { info, warning, error, success }

/// Tonal rounded banner for explanations, warnings and errors.
///
/// Uses FlClash's status washes: fixed green/orange/red containers that stay
/// independent from the seeded accent, with no border.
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
    final AppColors colors = AppTheme.colorsOf(context);
    final (Color background, Color foreground) = switch (tone) {
      InfoBannerTone.info => (colors.block, scheme.onSurface),
      InfoBannerTone.warning => (
          colors.warningContainer,
          colors.onWarningContainer,
        ),
      InfoBannerTone.error => (colors.errorContainer, colors.onErrorContainer),
      InfoBannerTone.success => (
          colors.successContainer,
          colors.onSuccessContainer,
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
        borderRadius: BorderRadius.circular(AppTheme.blockRadius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            resolvedIcon,
            size: 20,
            color: tone == InfoBannerTone.info ? scheme.primary : foreground,
          ),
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
