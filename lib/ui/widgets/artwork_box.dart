import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Rounded album artwork thumbnail with a neutral tonal placeholder fallback.
class ArtworkBox extends StatelessWidget {
  const ArtworkBox({
    super.key,
    required this.bytes,
    this.size = 52,
    this.radius = 14,
    this.placeholderIcon = Icons.music_note_rounded,
    this.semanticLabel = '专辑封面',
    this.onTap,
  });

  final Uint8List? bytes;
  final double size;
  final double radius;
  final IconData placeholderIcon;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final AppColors colors = AppTheme.colorsOf(context);
    final Widget placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.inset,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(
        placeholderIcon,
        size: size * 0.42,
        color: scheme.onSurfaceVariant,
      ),
    );
    final Uint8List? art = bytes;
    Widget base = art == null || art.isEmpty
        ? placeholder
        : Image.memory(
            art,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (
              BuildContext context,
              Object error,
              StackTrace? stackTrace,
            ) =>
                placeholder,
          );
    if (onTap != null) {
      base = Stack(
        fit: StackFit.expand,
        children: <Widget>[
          base,
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(radius),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      );
    }
    final Widget box = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(width: size, height: size, child: base),
    );
    return Semantics(
      label: semanticLabel,
      image: onTap == null,
      button: onTap != null,
      child: box,
    );
  }
}
