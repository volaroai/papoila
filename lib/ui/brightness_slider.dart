import 'package:material_ui/material_ui.dart';

import '../l10n/app_text.dart';

/// How bright a light is, from 0 to 1.
///
/// Follows the finger, and reports only where it stops: a real light can't keep
/// up with every step on the way.
class BrightnessSlider extends StatefulWidget {
  const BrightnessSlider({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<BrightnessSlider> createState() => _BrightnessSliderState();
}

class _BrightnessSliderState extends State<BrightnessSlider> {
  double? _dragged;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    return Row(
      children: [
        ExcludeSemantics(child: Icon(Icons.brightness_low, color: ink)),
        Expanded(
          child: Semantics(
            label: AppText.of(context).nurseryBrightness,
            child: Slider(
              value: _dragged ?? widget.value.clamp(0, 1),
              activeColor: ink,
              inactiveColor: ink.withValues(alpha: .3),
              onChanged: (value) => setState(() => _dragged = value),
              onChangeEnd: (value) {
                setState(() => _dragged = null);
                widget.onChanged(value);
              },
            ),
          ),
        ),
        ExcludeSemantics(child: Icon(Icons.brightness_high, color: ink)),
      ],
    );
  }
}
