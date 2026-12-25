import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_text.dart';
import '../ui/buttons.dart';
import '../ui/format.dart';
import '../ui/listening_state.dart';
import 'parent_parts.dart';
import 'parent_status.dart';
import 'parent_views.dart';

enum _Warning { unplugged, camera }

/// The parent's phone through the night. Shows whichever view fits [status].
///
/// The screen keeps its own clock. If [status] stops changing because the
/// monitoring behind it has frozen, contact counts as lost all the same.
class ParentScreen extends StatefulWidget {
  const ParentScreen({
    super.key,
    required this.status,
    required this.controls,
    required this.picture,
    this.onPhones,
  });

  final ValueListenable<ParentStatus> status;
  final ParentControls controls;

  /// The live video, filling the space it is given.
  final Widget picture;

  /// Opens the list of phones that may listen. Null leaves the button out.
  final VoidCallback? onPhones;

  @override
  State<ParentScreen> createState() => _ParentScreenState();
}

class _ParentScreenState extends State<ParentScreen> {
  late ParentStatus _status;
  late DateTime _receivedAt;
  late Stopwatch _sinceReceived;
  Timer? _tick;
  bool _looking = false;
  late final AppLifecycleListener _lifecycle;

  /// When each warning may show again.
  final _dismissedUntil = <_Warning, DateTime>{};

  @override
  void initState() {
    super.initState();
    widget.status.addListener(_receive);
    _receive();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
    // Nobody sees the picture with the app closed or the screen locked, so the
    // nursery phone needn't send it. Only the picture stops: the sound and the
    // alarms don't depend on it. Pulling down the notifications hides nothing.
    _lifecycle = AppLifecycleListener(
      onHide: () => _pausePicture(true),
      onShow: () => _pausePicture(false),
    );
  }

  @override
  void didUpdateWidget(ParentScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status == widget.status) return;
    oldWidget.status.removeListener(_receive);
    widget.status.addListener(_receive);
    _receive();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _lifecycle.dispose();
    widget.status.removeListener(_receive);
    if (_looking) widget.controls.watch(false);
    super.dispose();
  }

  void _receive() {
    _receivedAt = clock.now();
    _sinceReceived = clock.stopwatch()..start();
    _refresh();
  }

  void _refresh() {
    // The stopwatch stands still while the phone sleeps, and the wall clock can
    // be set back. The longer of the two never flatters the connection.
    final age = Duration(
      microseconds: math.max(
        _sinceReceived.elapsedMicroseconds,
        clock.now().difference(_receivedAt).inMicroseconds,
      ),
    );
    setState(() => _status = widget.status.value.olderBy(age));
    final heard =
        _status.state == ListeningState.listening ||
        _status.state == ListeningState.loud;
    if (_looking && !heard) _look(false);
    // A problem that was fixed and comes back deserves a new warning.
    if (_status.charging != false) _dismissedUntil.remove(_Warning.unplugged);
    if (_status.cameraRunning) _dismissedUntil.remove(_Warning.camera);
  }

  void _look(bool on) {
    setState(() => _looking = on);
    widget.controls.watch(on);
  }

  /// Stays in the look view, so the picture is back when the app is.
  void _pausePicture(bool paused) {
    if (_looking) widget.controls.watch(!paused);
  }

  void _dismiss(_Warning warning, Duration time) =>
      setState(() => _dismissedUntil[warning] = _status.at.add(time));

  bool _due(_Warning warning) =>
      _dismissedUntil[warning]?.isBefore(_status.at) ?? true;

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final controls = widget.controls;
    void look() => _look(true);
    return switch (status.state) {
      ListeningState.notListening => LostView(
        status: status,
        controls: controls,
      ),
      ListeningState.checking => CheckingView(
        status: status,
        controls: controls,
      ),
      _ when _looking => LookView(
        status: status,
        controls: controls,
        picture: widget.picture,
        onClose: () => _look(false),
      ),
      ListeningState.loud => LoudView(
        status: status,
        controls: controls,
        onLook: look,
      ),
      ListeningState.listening
          when status.charging == false && _due(_Warning.unplugged) =>
        _unplugged(context, status),
      ListeningState.listening
          when status.cameraWanted &&
              !status.cameraRunning &&
              _due(_Warning.camera) =>
        _cameraStopped(context, status),
      ListeningState.listening => QuietView(
        status: status,
        controls: controls,
        onLook: look,
        onPhones: widget.onPhones,
      ),
    };
  }

  Widget _unplugged(BuildContext context, ParentStatus status) {
    final text = AppText.of(context);
    final left = status.batteryLeft;
    // Come back well before the battery is gone.
    final remindIn = left != null && left < const Duration(hours: 1)
        ? const Duration(minutes: 10)
        : const Duration(minutes: 30);
    return WarningView(
      status: status,
      icon: Icons.power_outlined,
      circleDetail: roomSound(text, status),
      title: text.parentUnpluggedTitle,
      message: [
        if (status.unpluggedAt case final time?)
          text.parentUnpluggedAt(formatTime(context, time))
        else if (status.battery case final percent?)
          text.parentUnpluggedPercent(percent),
        left == null
            ? text.parentUnpluggedRunsOut
            : text.parentUnpluggedLeft(formatDuration(text, left)),
      ].join(' '),
      dismissLabel: text.parentUnpluggedDismiss(formatDuration(text, remindIn)),
      onDismiss: () => _dismiss(_Warning.unplugged, remindIn),
      secondary: HoldButton(
        label: text.parentStop,
        icon: Icons.stop_rounded,
        onHeld: widget.controls.stop,
      ),
    );
  }

  Widget _cameraStopped(BuildContext context, ParentStatus status) {
    final text = AppText.of(context);
    return WarningView(
      status: status,
      icon: Icons.videocam_off_outlined,
      circleDetail: status.cryingSince == null
          ? text.parentSoundOnly
          : text.parentSoundsLikeCrying,
      title: text.parentCameraTitle,
      message: text.parentCameraText,
      dismissLabel: text.parentCameraDismiss,
      // Until the camera comes back and stops again.
      onDismiss: () => _dismiss(_Warning.camera, const Duration(days: 365)),
      secondary: status.can(ParentAbility.talk)
          ? TalkButton(
              onTalk: widget.controls.talk,
              look: ButtonLook.outlined,
              height: 56,
            )
          : HoldButton(
              label: text.parentStop,
              icon: Icons.stop_rounded,
              onHeld: widget.controls.stop,
            ),
    );
  }
}
