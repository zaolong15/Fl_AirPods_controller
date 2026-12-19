import 'package:flutter/material.dart';

import '../glass/liquid_glass.dart';

/// Selectable pill used for noise modes, long-press actions,
/// hearing-protection levels and effect presets.
///
/// A liquid glass pill: unselected chips are frosted neutral glass, the
/// selected chip is tinted with the seeded primary and swells / glows under a
/// press. The Material [ChoiceChip] inside stays transparent and owns the tap,
/// semantics and the `onSelected == null` disabled contract.
class ModeChip extends StatelessWidget {
  const ModeChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
    this.liveBackdrop = false,
    this.bare = false,
    this.compact = false,
    this.selectedTextColor,
  });

  static const double _height = 36;

  final String label;
  final bool selected;
  final VoidCallback? onSelected;
  final bool enabled;

  /// Whether the selected, enabled chip may refract the live backdrop. Only
  /// use this for the few chips that should pay for a backdrop pass (e.g. the
  /// noise-mode selector); other chips stay painted glass.
  final bool liveBackdrop;

  /// When true the chip paints no glass of its own; the parent
  /// [GlassSegmentedControl] draws the travelling lens behind it.
  final bool bare;

  /// Tighter label size/padding for four-station sliders on narrow phones.
  final bool compact;

  /// Optional foreground override for the selected label (e.g. primary on a
  /// neutral travelling lens).
  final Color? selectedTextColor;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool dark = theme.brightness == Brightness.dark;
    final bool interactive = enabled && onSelected != null;
    final Color foreground = interactive
        ? (selected
            ? (selectedTextColor ?? scheme.onPrimary)
            : scheme.onSurface)
        : scheme.onSurface.withValues(alpha: 0.38);
    final Widget choice = ChoiceChip(
      selected: selected,
      onSelected: interactive
          ? (bool _) {
              onSelected!();
            }
          : null,
      label: Text(label),
      showCheckmark: false,
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        fontSize: compact ? 11 : 13,
        fontWeight: FontWeight.w600,
        color: foreground,
      ),
      labelPadding: compact ? const EdgeInsets.symmetric(horizontal: 2) : null,
      selectedColor: Colors.transparent,
      backgroundColor: Colors.transparent,
      disabledColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      pressElevation: 0,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
    );
    // RawChip's Material defaults to Theme.canvasColor when its own color is
    // null, which would paint an opaque sheet over the glass. A local theme
    // with a transparent canvas keeps the Material surface see-through while
    // preserving the ChoiceChip widget contract (type, selection, semantics).
    final Widget chip = Theme(
      data: theme.copyWith(
        canvasColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        splashColor: Colors.transparent,
      ),
      child: choice,
    );

    if (bare) {
      return SizedBox(height: _height, child: chip);
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: selected ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (BuildContext context, double t, Widget? _) {
        final double frost = interactive ? (0.28 - 0.12 * t) : 0.42;
        final LiquidGlassStyle style = LiquidGlassStyle(
          material: LiquidGlassMaterial.clear,
          tint: scheme.primary,
          tintOpacity: (enabled ? 0.82 : 0.32) * t,
          frostOverride: frost,
          borderRadius: 999,
          refraction: interactive ? 0.92 : 0.55,
          rimIntensity: interactive ? 0.55 : 0.35,
          shadow: t > 0.02
              ? <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: (dark ? 0.30 : 0.10) * t,
                    ),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : const <BoxShadow>[],
        );
        return GlassPressRegion(
          enabled: interactive,
          builder: (
            BuildContext context,
            GlassPressValues values,
            Widget? _,
          ) {
            return LiquidGlass(
              designHeight: _height,
              style: style,
              press: values.press,
              glow: values.glow,
              lensOn: interactive ? 1 : 0.62,
              useBackdrop: liveBackdrop && selected && interactive,
              pressSwell: true,
              child: SizedBox(height: _height, child: chip),
            );
          },
        );
      },
    );
  }
}
