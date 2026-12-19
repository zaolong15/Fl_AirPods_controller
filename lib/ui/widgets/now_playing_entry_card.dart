import 'package:flutter/material.dart';

import '../../core/media/now_playing.dart';
import '../app_view_model.dart';
import '../theme/app_theme.dart';
import 'artwork_box.dart';

/// Compact "now playing" entry card at the top of the control tab.
///
/// Tapping anywhere on the card opens the full-screen player. Fallback strings
/// match the legacy entry: `"正在播放"`, and `"当前没有媒体"` /
/// `"需授予通知使用权"` depending on whether the notification listener is
/// connected.
class NowPlayingEntryCard extends StatelessWidget {
  const NowPlayingEntryCard({
    super.key,
    required this.viewModel,
    required this.onOpen,
  });

  final AppViewModel viewModel;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    final NowPlaying np = viewModel.nowPlaying;
    final bool listenerReady = viewModel.listenerReady;
    final String title = np.title.isNotEmpty ? np.title : '正在播放';
    final String subtitle = np.artist.isNotEmpty
        ? np.artist
        : (listenerReady ? '当前没有媒体' : '需授予通知使用权');
    return DecoratedBox(
      decoration: AppTheme.cardDecoration(context, radius: 24),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: <Widget>[
                ArtworkBox(bytes: np.artBytes, size: 54, radius: 16),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
                  decoration: BoxDecoration(
                    color: colors.block,
                    borderRadius: BorderRadius.circular(AppTheme.pillRadius),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        '打开',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: scheme.primary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
