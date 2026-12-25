import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_text.dart';
import '../setup/trouble_view.dart';
import '../ui/brightness_slider.dart';
import '../ui/buttons.dart';
import '../ui/light_text.dart';
import '../ui/listening_circle.dart';
import '../ui/phone_page.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';
import 'nursery_look.dart';
import 'nursery_marks.dart';
import 'nursery_status.dart';
import 'nursery_words.dart';

/// What the phone in the nursery shows once monitoring has started.
///
/// It shares a dark room with a sleeping baby, so where the screen has to stay
/// on it rests in very dim colours, hides its buttons, and brightens for a few
/// seconds when touched. An Android phone turns its screen off by itself, so
/// there anyone who can see this screen has just asked for it.
class NurseryScreen extends StatefulWidget {
  const NurseryScreen({
    super.key,
    required this.status,
    required this.onStop,
    required this.onLight,
    required this.onCameraOn,
    required this.onCameraSide,
    this.onPhones,
    this.onWifi,
    this.onOwnNetwork,
    this.now = DateTime.now,
  });

  final ValueListenable<NurseryStatus> status;
  final VoidCallback onStop;
  final ValueChanged<NurseryLight?> onLight;

  /// Null when only a new start brings the camera back.
  final VoidCallback? onCameraOn;
  final ValueChanged<CameraSide> onCameraSide;

  /// Opens the list of phones that may listen. Null leaves the button out.
  final VoidCallback? onPhones;

  /// Opens the system's Wi-Fi settings. Null leaves the button out.
  final Future<void> Function()? onWifi;

  /// Makes this phone's own network. Null on a phone that can't.
  final VoidCallback? onOwnNetwork;
  final DateTime Function() now;

  /// How long the screen stays bright after a touch.
  static const awakeFor = Duration(seconds: 8);

  @override
  State<NurseryScreen> createState() => _NurseryScreenState();
}

class _NurseryScreenState extends State<NurseryScreen> {
  late final Timer _clock;
  late final AppLifecycleListener _lifecycle;
  Timer? _rest;
  bool _choosingLight = false;

  @override
  void initState() {
    super.initState();
    // The state depends on how old the last contact is, so it has to be worked
    // out again even when nothing new arrives. That is when it matters most.
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    _lifecycle = AppLifecycleListener(onResume: _wake);
    _rest = Timer(NurseryScreen.awakeFor, _sleep);
  }

  @override
  void dispose() {
    _clock.cancel();
    _rest?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _wake() {
    setState(() {
      _rest?.cancel();
      _rest = Timer(NurseryScreen.awakeFor, _sleep);
    });
  }

  void _sleep() => setState(() {
    _rest = null;
    _choosingLight = false;
  });

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.status,
    builder: (context, status, _) {
      final now = widget.now();
      final awake =
          !status.keepScreenOn ||
          _rest != null ||
          // Someone using a screen reader can't find buttons that hide.
          MediaQuery.accessibleNavigationOf(context);
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _wake(),
        // A slow drag on the slider is a long touch.
        onPointerMove: (_) => _wake(),
        child: _Night(
          status: status,
          health: status.healthAt(now),
          awake: awake,
          choosingLight: _choosingLight,
          onChooseLight: () => setState(() => _choosingLight = !_choosingLight),
          drift: awake ? Offset.zero : _drift(now),
          onStop: widget.onStop,
          onLight: widget.onLight,
          onCameraOn: widget.onCameraOn,
          onCameraSide: widget.onCameraSide,
          onPhones: widget.onPhones,
          onWifi: widget.onWifi,
          onOwnNetwork: widget.onOwnNetwork,
        ),
      );
    },
  );

  /// Moves the words a little every minute, so a screen that shows the same
  /// thing all night does not burn it in.
  static Offset _drift(DateTime now) {
    final turn = (now.hour * 60 + now.minute) % 12 / 12 * 2 * math.pi;
    return Offset(math.cos(turn), math.sin(turn)) * 8;
  }
}

class _Night extends StatelessWidget {
  const _Night({
    required this.status,
    required this.health,
    required this.awake,
    required this.choosingLight,
    required this.onChooseLight,
    required this.drift,
    required this.onStop,
    required this.onLight,
    required this.onCameraOn,
    required this.onCameraSide,
    required this.onPhones,
    required this.onWifi,
    required this.onOwnNetwork,
  });

  final NurseryStatus status;
  final NurseryHealth health;
  final bool awake;
  final bool choosingLight;
  final VoidCallback onChooseLight;
  final Offset drift;
  final VoidCallback onStop;
  final ValueChanged<NurseryLight?> onLight;
  final VoidCallback? onCameraOn;
  final ValueChanged<CameraSide> onCameraSide;
  final VoidCallback? onPhones;
  final Future<void> Function()? onWifi;

  /// Makes this phone's own network. Null on a phone that can't.
  final VoidCallback? onOwnNetwork;

  @override
  Widget build(BuildContext context) {
    final look = NurseryLook.of(
      health: health,
      awake: awake,
      light: status.light,
    );
    final text = AppText.of(context);
    final words = NurseryWords.of(context);
    final theme = look.page;
    final unplugged = status.unplugged;

    return PhonePage(
      theme: theme,
      spacing: 12,
      children: [
        Expanded(
          child: Transform.translate(
            offset: drift,
            child: Center(
              child: _Status(
                title: words.title(health),
                detail: words.detail(status, health),
                health: health,
                look: look,
                large: !status.keepScreenOn,
              ),
            ),
          ),
        ),
        if (unplugged != null)
          _Notice(
            icon: Icons.power_outlined,
            title: text.nurseryPlugIn,
            detail: words.battery(unplugged),
            look: look,
          ),
        if (status.camera == NurseryCamera.stopped)
          _Notice(
            icon: Icons.videocam_off_outlined,
            title: text.nurseryCameraStopped,
            detail: onCameraOn == null
                ? '${words.cameraStopped(status, health)} '
                      '${text.nurseryCameraRestart}'
                : words.cameraStopped(status, health),
            look: look,
            action: awake && onCameraOn != null
                ? AppButton(
                    label: text.nurseryCameraOn,
                    look: ButtonLook.main,
                    height: 56,
                    onPressed: onCameraOn,
                  )
                : null,
          ),
        // While something is wrong, don't tell anyone they can walk away.
        if (health == NurseryHealth.listening ||
            status.device == NurseryDevice.iphone)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              words.leaving(status),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        // Keeps its space while hidden, so nothing jumps.
        Visibility.maintain(
          visible: awake,
          child: IgnorePointer(
            ignoring: !awake,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                if (onWifi case final open?
                    when status.offline && health == NurseryHealth.noContact)
                  AppButton(
                    icon: Icons.wifi_rounded,
                    label: text.troubleOpenWifi,
                    look: ButtonLook.main,
                    height: 56,
                    onPressed: () => orSaySo(context, open),
                  ),
                if (onOwnNetwork case final make?
                    when !status.ownNetwork &&
                        health == NurseryHealth.noContact)
                  AppButton(
                    icon: Icons.wifi_tethering_rounded,
                    label: text.withoutWifi,
                    look: status.offline
                        ? ButtonLook.outlined
                        : ButtonLook.main,
                    height: 56,
                    onPressed: make,
                  ),
                if (status.camera == NurseryCamera.on)
                  AppButton(
                    icon: Icons.cameraswitch_outlined,
                    label: switch (status.cameraSide) {
                      CameraSide.rear => text.nurseryUseFrontCamera,
                      CameraSide.front => text.nurseryUseRearCamera,
                    },
                    look: ButtonLook.outlined,
                    height: 56,
                    onPressed: () => onCameraSide(status.cameraSide.other),
                  ),
                if (status.cameraStuck)
                  Text(text.cameraSwitchFailed, textAlign: TextAlign.center),
                if (status.lightProblem case final problem?)
                  Text(
                    lightProblemText(text, problem),
                    textAlign: TextAlign.center,
                  ),
                if (status.lightSources.isNotEmpty)
                  AppButton(
                    icon: Icons.lightbulb_outline,
                    label: status.light == null
                        ? text.nurseryLight
                        : text.nurseryLightIsOn,
                    look: ButtonLook.outlined,
                    height: 56,
                    onPressed: onChooseLight,
                  ),
                if (choosingLight && status.lightSources.isNotEmpty)
                  _LightChoice(status: status, onLight: onLight),
                if (onPhones != null)
                  AppButton(
                    icon: Icons.people_outline_rounded,
                    label: text.nurseryPhones,
                    look: ButtonLook.outlined,
                    height: 56,
                    onPressed: onPhones,
                  ),
                HoldButton(
                  icon: Icons.stop_outlined,
                  label: text.nurseryHoldToStop,
                  onHeld: onStop,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LightChoice extends StatelessWidget {
  const _LightChoice({required this.status, required this.onLight});

  final NurseryStatus status;
  final ValueChanged<NurseryLight?> onLight;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final words = NurseryWords.of(context);
    final light = status.light;
    final choices = <(String, LightSource?)>[
      (text.nurseryLightOff, null),
      for (final source in status.lightSources)
        (words.lightSource(source), source),
    ];

    Widget choice(String label, LightSource? source) => Expanded(
      child: Semantics(
        selected: light?.source == source,
        child: AppButton(
          label: label,
          height: 56,
          look: light?.source == source ? ButtonLook.main : ButtonLook.outlined,
          onPressed: () =>
              onLight(source == null ? null : NurseryLight.gentle(source)),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Two rows once there are four, so longer words still fit.
        for (final row in [
          for (var i = 0; i < choices.length; i += 2)
            choices.sublist(i, math.min(i + 2, choices.length)),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              spacing: 8,
              children: [
                for (final (label, source) in row) choice(label, source),
              ],
            ),
          ),
        if (light != null && status.canDim)
          BrightnessSlider(
            value: light.brightness,
            onChanged: (value) => onLight(NurseryLight(light.source, value)),
          ),
      ],
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({
    required this.title,
    required this.detail,
    required this.health,
    required this.look,
    required this.large,
  });

  final String title;
  final String detail;
  final NurseryHealth health;
  final NurseryLook look;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final styles = look.page.textTheme;
    // A circle is a promise that the room is being heard, so a lost link has
    // none. Its words take the space instead.
    final mark = switch (health) {
      NurseryHealth.listening => BreathingDot(
        size: large ? 120 : 30,
        color: look.mark,
      ),
      NurseryHealth.checking =>
        large
            ? const CheckingRing(size: 120, child: SizedBox.shrink())
            : BrokenRing(size: 30, color: look.mark),
      NurseryHealth.noContact || NurseryHealth.microphoneStopped => null,
    };
    return Container(
      padding: look.lamp ? const EdgeInsets.all(24) : null,
      decoration: look.lamp
          ? BoxDecoration(
              color: AppColors.night,
              borderRadius: BorderRadius.circular(32),
            )
          : null,
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (mark != null) ...[mark, const SizedBox(height: 22)],
            WholeWords(
              child: Text(
                title,
                textAlign: TextAlign.center,
                style:
                    (mark == null
                            ? styles.displayLarge!.copyWith(
                                fontSize: 56,
                                letterSpacing: -1.7,
                              )
                            : styles.headlineSmall!)
                        .copyWith(color: look.title),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: styles.bodyLarge!.copyWith(
                color: look.lamp ? AppColors.nightText : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Something to fix that has not stopped the sound. Never yellow by itself.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.title,
    required this.detail,
    required this.look,
    this.action,
  });

  final IconData icon;
  final String title;
  final String detail;
  final NurseryLook look;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = look.notice ?? look.page;
    final ink = theme.colorScheme.onSurface;
    return Theme(
      data: theme,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: look.notice == null ? null : AppColors.nightText,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(
            color: look.notice == null
                ? theme.colorScheme.outline
                : AppColors.nightText,
            width: 2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              spacing: 12,
              children: [
                Icon(icon, size: 28, color: ink),
                Expanded(child: Text(title, style: theme.textTheme.titleLarge)),
              ],
            ),
            Text(detail, style: theme.textTheme.bodyMedium),
            if (action case final action?)
              Padding(padding: const EdgeInsets.only(top: 6), child: action),
          ],
        ),
      ),
    );
  }
}
