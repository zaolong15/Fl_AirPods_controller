import 'package:flutter/material.dart';

import 'app_slider.dart';

/// Integer-valued slider for earbud parameters.
///
/// While dragging, only the local value changes; [onCommit] fires once on
/// drag end, matching the legacy "send once on release" behavior. The local
/// value is reset whenever the external [value] changes. The displayed number
/// truncates towards zero (`toInt()`), as the legacy UI did.
class LabeledSlider extends StatefulWidget {
  const LabeledSlider({
    super.key,
    required this.label,
    required this.value,
    required this.onCommit,
    this.min = 0,
    this.max = 100,
    this.divisions,
    this.enabled = true,
    this.displayText,
  });

  final String label;
  final int value;
  final ValueChanged<int> onCommit;
  final double min;
  final double max;
  final int? divisions;
  final bool enabled;

  /// Optional full text override for the label line; receives the truncated
  /// current value. Defaults to `"$label：$value"`.
  final String Function(int value)? displayText;

  @override
  State<LabeledSlider> createState() => _LabeledSliderState();
}

class _LabeledSliderState extends State<LabeledSlider> {
  double _current = 0;

  double _clamp(double value) => value.clamp(widget.min, widget.max).toDouble();

  @override
  void initState() {
    super.initState();
    _current = _clamp(widget.value.toDouble());
  }

  @override
  void didUpdateWidget(covariant LabeledSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value ||
        widget.min != oldWidget.min ||
        widget.max != oldWidget.max) {
      _current = _clamp(widget.value.toDouble());
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final int shown = _current.toInt();
    final String text =
        widget.displayText?.call(shown) ?? '${widget.label}：$shown';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          text,
          style: theme.textTheme.bodySmall?.copyWith(
            color: widget.enabled
                ? scheme.onSurfaceVariant
                : scheme.onSurface.withValues(alpha: 0.38),
          ),
        ),
        AppSlider(
          value: _current,
          min: widget.min,
          max: widget.max,
          divisions: widget.divisions,
          enabled: widget.enabled,
          onChanged: (double value) {
            setState(() {
              _current = value;
            });
          },
          onChangeEnd: (double value) {
            widget.onCommit(value.toInt());
          },
        ),
      ],
    );
  }
}
