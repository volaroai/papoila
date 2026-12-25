import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ui/buttons.dart';
import '../ui/theme.dart';
import 'services.dart';
import 'strings.dart';
import 'widgets.dart';

/// Rings the alarm on purpose. It asks "Did you hear it?" only once the phone
/// has confirmed that the alarm is sounding.
class TestAlarmScreen extends StatefulWidget {
  const TestAlarmScreen({
    super.key,
    required this.services,
    required this.onClosed,
  });

  final SetupServices services;

  /// True when the parent heard the alarm and said it is loud enough.
  final ValueChanged<bool> onClosed;

  @override
  State<TestAlarmScreen> createState() => _TestAlarmScreenState();
}

enum _Phase { starting, ringing, failed }

class _TestAlarmScreenState extends State<TestAlarmScreen> {
  _Phase _phase = _Phase.starting;
  bool _atMaximum = false;

  @override
  void initState() {
    super.initState();
    _ring();
  }

  @override
  void dispose() {
    // However the screen goes away, the noise goes with it.
    unawaited(widget.services.stopTestAlarm().catchError((_) {}));
    super.dispose();
  }

  Future<void> _ring() async {
    setState(() => _phase = _Phase.starting);
    try {
      await widget.services.startTestAlarm();
      if (mounted) {
        setState(() => _phase = _Phase.ringing);
      } else {
        // Left before it began, so the stop in dispose came too early.
        await widget.services.stopTestAlarm();
      }
    } catch (_) {
      if (mounted) setState(() => _phase = _Phase.failed);
    }
  }

  Future<void> _louder() async {
    try {
      final raised = await widget.services.raiseAlarmVolume();
      if (mounted) setState(() => _atMaximum = !raised);
    } catch (_) {
      if (mounted) setState(() => _atMaximum = true);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) widget.onClosed(false);
    },
    child: SetupPage(
      sample: widget.services.isSample,
      theme: lostContactTheme,
      children: [
        Text(
          context.strings.setupTestOnly,
          style: lostContactTheme.textTheme.titleLarge,
        ),
        Semantics(
          liveRegion: true,
          child: SetupTitle(switch (_phase) {
            _Phase.starting => context.strings.setupTestStarting,
            _Phase.ringing => context.strings.setupTestHeard,
            _Phase.failed => context.strings.setupTestFailed,
          }, huge: true),
        ),
        Text(
          _phase == _Phase.failed
              ? context.strings.setupTestFailedExplain
              : widget.services.isSample
              ? context.strings.setupTestExplainSample
              : context.strings.setupTestExplain,
          style: lostContactTheme.textTheme.titleMedium,
        ),
        const Spacer(),
        if (_phase != _Phase.failed)
          Text(
            _atMaximum
                ? context.strings.setupTestAtMaximum
                : context.strings.setupTestAdvice,
            style: lostContactTheme.textTheme.bodyLarge,
          ),
        ...switch (_phase) {
          _Phase.starting => const [],
          _Phase.ringing => [
            _button(
              context.strings.setupTestYes,
              icon: Icons.check_rounded,
              onPressed: () => widget.onClosed(true),
            ),
            _button(
              _atMaximum
                  ? context.strings.setupTestNotHeard
                  : context.strings.setupTestLouder,
              look: ButtonLook.outlined,
              onPressed: _atMaximum ? () => widget.onClosed(false) : _louder,
            ),
          ],
          _Phase.failed => [
            _button(context.strings.setupTryAgain, onPressed: _ring),
            _button(
              context.strings.setupBackToCheck,
              look: ButtonLook.outlined,
              onPressed: () => widget.onClosed(false),
            ),
          ],
        },
      ],
    ),
  );

  Widget _button(
    String label, {
    required VoidCallback onPressed,
    IconData? icon,
    ButtonLook look = ButtonLook.main,
  }) => AppButton(
    label: label,
    icon: icon,
    look: look,
    height: look == ButtonLook.main ? 88 : 60,
    onPressed: onPressed,
  );
}
