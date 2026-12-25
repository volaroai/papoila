import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

enum ButtonLook {
  /// The main action of a screen, in the theme's strongest contrast.
  main,

  /// Any other action.
  plain,

  /// Used rarely, or worth pausing over.
  outlined,

  /// The brightest button on a night screen.
  bright,

  /// Switched on, such as white noise that is playing.
  on;

  ({Color fill, Color ink, Color? line}) _colors(
    ColorScheme scheme,
  ) => switch (this) {
    main => (fill: scheme.primary, ink: scheme.onPrimary, line: null),
    plain => (fill: scheme.surfaceContainer, ink: scheme.onSurface, line: null),
    outlined => (
      fill: Colors.transparent,
      ink: scheme.onSurface,
      line: scheme.outline,
    ),
    bright => (fill: AppColors.nightText, ink: AppColors.dayInk, line: null),
    on => (fill: AppColors.listening, ink: AppColors.dayInk, line: null),
  };
}

class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.look = ButtonLook.plain,
    this.height = 60,
    this.stacked = false,
  });

  final String label;
  final IconData? icon;

  /// Null shows the button as unavailable.
  final VoidCallback? onPressed;
  final ButtonLook look;

  /// Grows if the label needs more.
  final double height;

  /// Icon above the label, for the large buttons used half asleep.
  final bool stacked;

  @override
  Widget build(BuildContext context) => _ButtonFace(
    label: label,
    icon: icon,
    look: look,
    height: height,
    stacked: stacked,
    enabled: onPressed != null,
    wrap: (face) => InkWell(onTap: onPressed, child: face),
  );
}

/// A button that acts only after being held, so that a sleepy brush of the
/// thumb can't stop the night.
class HoldButton extends StatefulWidget {
  const HoldButton({
    super.key,
    required this.label,
    required this.onHeld,
    this.icon,
    this.look = ButtonLook.outlined,
    this.height = 56,
    this.hold = const Duration(milliseconds: 1200),
  });

  final String label;
  final IconData? icon;
  final VoidCallback onHeld;
  final ButtonLook look;
  final double height;
  final Duration hold;

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _held =
      AnimationController(
        vsync: this,
        duration: widget.hold,
        reverseDuration: const Duration(milliseconds: 200),
        // The wait is the point here, so it stays when animations are off.
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status != AnimationStatus.completed) return;
        HapticFeedback.mediumImpact();
        widget.onHeld();
        _held.reset();
      });

  void _release() {
    // Holding can change the screen, and the finger lifts after that.
    if (mounted) _held.reverse();
  }

  @override
  void dispose() {
    _held.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    onLongPress: widget.onHeld,
    excludeSemantics: true,
    child: Listener(
      onPointerDown: (_) => _held.forward(),
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: _ButtonFace(
        label: widget.label,
        icon: widget.icon,
        look: widget.look,
        height: widget.height,
        progress: _held,
      ),
    ),
  );
}

class _ButtonFace extends StatelessWidget {
  const _ButtonFace({
    required this.label,
    required this.icon,
    required this.look,
    required this.height,
    this.stacked = false,
    this.enabled = true,
    this.wrap,
    this.progress,
  });

  final String label;
  final IconData? icon;
  final ButtonLook look;
  final double height;
  final bool stacked;
  final bool enabled;
  final Widget Function(Widget face)? wrap;

  /// Fills the button from the left.
  final Animation<double>? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = look._colors(theme.colorScheme);
    final face = ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Flex(
          direction: stacked ? Axis.vertical : Axis.horizontal,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: stacked ? MainAxisSize.min : MainAxisSize.max,
          spacing: stacked ? 8 : 10,
          children: [
            if (icon case final icon?)
              Icon(icon, size: stacked ? 32 : 24, color: colors.ink),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge!.copyWith(
                  color: colors.ink,
                  fontSize: switch (height) {
                    < 60 => 17,
                    > 70 => 21,
                    _ => 19,
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Opacity(
      opacity: enabled ? 1 : .4,
      child: Material(
        color: colors.fill,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(height > 70 ? 30 : 20),
          side: switch (colors.line) {
            final line? => BorderSide(color: line, width: 2),
            null => BorderSide.none,
          },
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (progress case final progress?)
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: progress,
                  builder: (context, _) => FractionallySizedBox(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: progress.value,
                    child: ColoredBox(color: colors.ink.withValues(alpha: .25)),
                  ),
                ),
              ),
            wrap?.call(face) ?? face,
          ],
        ),
      ),
    );
  }
}
