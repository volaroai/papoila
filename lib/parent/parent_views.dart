import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/app_text.dart';
import '../ui/brightness_slider.dart';
import '../ui/buttons.dart';
import '../ui/format.dart';
import '../ui/light_text.dart';
import '../ui/listening_circle.dart';
import '../ui/phone_page.dart';
import '../ui/theme.dart';
import 'parent_parts.dart';
import 'parent_status.dart';

/// All is well: the full circle, with rings that move with the room.
class QuietView extends StatelessWidget {
  const QuietView({
    super.key,
    required this.status,
    required this.controls,
    required this.onLook,
    this.onPhones,
  });

  final ParentStatus status;
  final ParentControls controls;
  final VoidCallback onLook;
  final VoidCallback? onPhones;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final type = nightTheme.textTheme;
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.4);
    final narrow = MediaQuery.sizeOf(context).width / textScale < 250;
    return PhonePage(
      theme: nightTheme,
      children: [
        RoomHeader(status: status),
        Expanded(
          child: Center(
            child: ListeningCircle(
              size: circleSize(context, 264),
              level: status.level,
              child: Column(
                spacing: 4,
                children: [
                  StateHeadline(
                    text.stateListening,
                    style: type.displaySmall!.copyWith(color: AppColors.dayInk),
                  ),
                  Text(
                    roomSound(text, status),
                    textAlign: TextAlign.center,
                    style: type.titleMedium!.copyWith(color: AppColors.dayInk),
                  ),
                  Text(
                    text.parentHeardAgo(
                      math.max(1, status.sinceContact!.inSeconds),
                    ),
                    style: type.bodyMedium!.copyWith(color: AppColors.dayInk),
                  ),
                ],
              ),
            ),
          ),
        ),
        NightFacts(status: status),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            CryButton(status: status, controls: controls),
            ButtonPair(
              AppButton(
                label: status.cameraRunning
                    ? text.parentLook
                    : text.parentCameraOff,
                icon: status.cameraRunning
                    ? Icons.visibility_outlined
                    : Icons.videocam_off_outlined,
                height: 98,
                stacked: true,
                onPressed: status.cameraRunning ? onLook : null,
              ),
              status.can(ParentAbility.talk)
                  ? TalkButton(onTalk: controls.talk)
                  : null,
            ),
            ButtonPair(
              !status.can(ParentAbility.whiteNoise)
                  ? null
                  : AppButton(
                      label: text.parentWhiteNoise,
                      icon: Icons.graphic_eq_rounded,
                      look: status.whiteNoise
                          ? ButtonLook.on
                          : ButtonLook.outlined,
                      height: 56,
                      onPressed: () =>
                          controls.setWhiteNoise(!status.whiteNoise),
                    ),
              onPhones == null ? _StopButton(controls) : null,
            ),
            if (onPhones != null)
              ButtonPair(
                AppButton(
                  label: text.parentPhones(status.listeningPhones),
                  icon: Icons.people_outline_rounded,
                  look: ButtonLook.outlined,
                  height: 56,
                  onPressed: onPhones,
                ),
                narrow ? null : _StopButton(controls),
              ),
            if (onPhones != null && narrow) _StopButton(controls),
          ],
        ),
      ],
    );
  }
}

class _StopButton extends StatelessWidget {
  const _StopButton(this.controls);

  final ParentControls controls;

  @override
  Widget build(BuildContext context) => HoldButton(
    label: AppText.of(context).parentStop,
    icon: Icons.stop_rounded,
    onHeld: controls.stop,
  );
}

/// The room is loud: the circle swells to coral, past the edges.
class LoudView extends StatelessWidget {
  const LoudView({
    super.key,
    required this.status,
    required this.controls,
    required this.onLook,
  });

  final ParentStatus status;
  final ParentControls controls;
  final VoidCallback onLook;

  static const _hush = Duration(minutes: 5);

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final now = status.at;
    final loudFor = now.difference(status.loudSince!);
    final hushed = switch (status.hushedUntil) {
      final until? when until.isAfter(now) => until,
      _ => null,
    };
    TextStyle ink(TextStyle? style) => style!.copyWith(color: AppColors.dayInk);
    final type = nightTheme.textTheme;
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.4);
    final crowded = MediaQuery.sizeOf(context).height / textScale < 560;
    return PhonePage(
      theme: nightTheme,
      // Large text on a small phone runs past the circle, onto black.
      behind: crowded
          ? const ColoredBox(color: AppColors.loud)
          : const _Swell(),
      children: [
        Text(
          text.parentRoomAtTime(
            AppText.of(context).parentRoom,
            formatTime(context, now),
          ),
          textAlign: TextAlign.center,
          style: ink(type.titleLarge).copyWith(fontWeight: FontWeight.w600),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 30),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 14,
              children: [
                DefaultTextStyle.merge(
                  textAlign: TextAlign.center,
                  child: StateHeadline(
                    text.stateLoud,
                    style: ink(type.displayMedium),
                  ),
                ),
                if (status.cryingSince != null)
                  Text(
                    text.parentSoundsLikeCrying,
                    textAlign: TextAlign.center,
                    style: ink(type.headlineSmall),
                  ),
                Text(
                  text.parentLoudFor(
                    formatDuration(
                      text,
                      loudFor.isNegative ? Duration.zero : loudFor,
                    ),
                  ),
                  textAlign: TextAlign.center,
                  style: ink(type.titleLarge),
                ),
                Text(
                  text.parentConnectionGood,
                  textAlign: TextAlign.center,
                  style: ink(type.bodyLarge),
                ),
              ],
            ),
          ),
        ),
        Column(
          spacing: 12,
          children: [
            ButtonPair(
              AppButton(
                label: status.cameraRunning
                    ? text.parentLook
                    : text.parentCameraOff,
                icon: status.cameraRunning
                    ? Icons.visibility_outlined
                    : Icons.videocam_off_outlined,
                look: ButtonLook.bright,
                height: 98,
                stacked: true,
                onPressed: status.cameraRunning ? onLook : null,
              ),
              status.can(ParentAbility.talk)
                  ? TalkButton(onTalk: controls.talk, look: ButtonLook.bright)
                  : null,
            ),
            if (status.can(ParentAbility.hush))
              AppButton(
                label: hushed == null
                    ? text.parentHush
                    : text.parentHushedUntil(formatTime(context, hushed)),
                icon: hushed == null
                    ? Icons.notifications_none_rounded
                    : Icons.notifications_off_outlined,
                onPressed: hushed == null ? () => controls.hush(_hush) : null,
              )
            else
              _StopButton(controls),
          ],
        ),
      ],
    );
  }
}

class _Swell extends StatelessWidget {
  const _Swell();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // Wide enough to pass both sides, and to end above the buttons.
      final size = math.max(
        constraints.maxWidth * 1.64,
        constraints.maxHeight * .76,
      );
      return TweenAnimationBuilder<double>(
        tween: Tween(begin: .45, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 700),
        curve: const Cubic(.2, .9, .3, 1.1),
        builder: (context, scale, _) => CustomPaint(
          painter: _SwellPainter(
            center: Offset(
              constraints.maxWidth / 2,
              constraints.maxHeight * .783 - size / 2,
            ),
            radius: size / 2 * scale,
          ),
        ),
      );
    },
  );
}

class _SwellPainter extends CustomPainter {
  const _SwellPainter({required this.center, required this.radius});

  final Offset center;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawCircle(center, radius, Paint()..color = AppColors.loud);

  @override
  bool shouldRepaint(_SwellPainter oldDelegate) =>
      center != oldDelegate.center || radius != oldDelegate.radius;
}

/// Contact is uncertain: a broken ring, and the time left until the alarm.
class CheckingView extends StatelessWidget {
  const CheckingView({super.key, required this.status, required this.controls});

  final ParentStatus status;
  final ParentControls controls;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final type = nightTheme.textTheme;
    final gone = status.sinceContact!;
    final left = status.alarmAfter - gone;
    final leftSeconds = (left.inMilliseconds / 1000).ceil();
    return PhonePage(
      theme: nightTheme,
      children: [
        RoomHeader(status: status),
        Expanded(
          child: Center(
            child: CheckingRing(
              size: circleSize(context, 284),
              child: SizedBox(
                width: 220,
                child: Column(
                  spacing: 6,
                  children: [
                    StateHeadline(
                      text.stateChecking,
                      style: type.displaySmall!.copyWith(
                        color: AppColors.lostContact,
                      ),
                    ),
                    Text(
                      text.parentNoContactFor(formatDuration(text, gone)),
                      textAlign: TextAlign.center,
                      style: type.titleMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 12,
                children: [
                  Expanded(
                    child: Text(text.parentAlarmIn, style: type.titleLarge),
                  ),
                  Text(
                    text.parentSecondsShort(leftSeconds),
                    style: type.displaySmall!.copyWith(
                      color: AppColors.lostContact,
                    ),
                  ),
                ],
              ),
            ),
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: left.inMilliseconds / status.alarmAfter.inMilliseconds,
                minHeight: 14,
                borderRadius: BorderRadius.circular(7),
                color: AppColors.lostContact,
                backgroundColor: AppColors.nightCard,
              ),
            ),
            Text(
              status.offline
                  ? text.parentCheckingOffline
                  : status.ownNetwork
                  ? text.parentCheckingOwn
                  : text.parentCheckingHelp,
              style: type.bodyLarge!.copyWith(color: AppColors.nightMuted),
            ),
          ],
        ),
        _StopButton(controls),
      ],
    );
  }
}

/// Nobody is listening: the whole screen yellow, with the alarm ringing until
/// the parent says they are on their way.
class LostView extends StatelessWidget {
  const LostView({super.key, required this.status, required this.controls});

  final ParentStatus status;
  final ParentControls controls;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final type = lostContactTheme.textTheme;
    final since = status.lastContact;
    final battery = status.battery;
    return PhonePage(
      theme: lostContactTheme,
      children: [
        Text(
          AppText.of(context).parentRoom,
          style: type.titleLarge!.copyWith(fontWeight: FontWeight.w600),
        ),
        StateHeadline(
          onTwoLines(text.stateNotListening),
          style: type.displayLarge!,
        ),
        Text(
          since == null
              ? text.parentLostNever
              : text.parentLostSince(formatTime(context, since)),
          style: type.headlineSmall,
        ),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Text(text.parentLostGo, style: type.titleLarge),
              Text(
                status.removed
                    ? text.parentLostRemoved
                    : status.offline
                    ? text.parentLostOffline
                    // An empty battery is the better guess once it was running.
                    : status.ownNetwork && status.charging != false
                    ? text.parentLostOwn
                    : since == null || battery == null
                    ? text.parentLostUnknown
                    : status.charging == true
                    ? text.parentLostCharging(battery)
                    : text.parentLostUnplugged(battery),
                style: type.bodyLarge,
              ),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            if (status.alarmRinging) ...[
              AppButton(
                label: text.parentSilence,
                icon: Icons.notifications_off_outlined,
                look: ButtonLook.main,
                height: 88,
                onPressed: controls.silenceAlarm,
              ),
              AppButton(
                label: text.parentReconnect,
                look: ButtonLook.outlined,
                onPressed: controls.reconnect,
              ),
            ] else ...[
              Text(text.parentSoundOff, style: type.titleSmall),
              AppButton(
                label: text.parentReconnect,
                look: ButtonLook.main,
                height: 88,
                onPressed: controls.reconnect,
              ),
              // The nursery phone may be past saving. Let the parent end here.
              _StopButton(controls),
            ],
          ],
        ),
      ],
    );
  }
}

/// Something needs fixing, but the nursery is still being heard. The circle
/// stays pink and whole, because sound is not in doubt.
class WarningView extends StatelessWidget {
  const WarningView({
    super.key,
    required this.status,
    required this.icon,
    required this.circleDetail,
    required this.title,
    required this.message,
    required this.dismissLabel,
    required this.onDismiss,
    required this.secondary,
  });

  final ParentStatus status;
  final IconData icon;
  final String circleDetail;
  final String title;
  final String message;
  final String dismissLabel;
  final VoidCallback onDismiss;
  final Widget secondary;

  @override
  Widget build(BuildContext context) {
    final type = nightTheme.textTheme;
    TextStyle ink(TextStyle? style) => style!.copyWith(color: AppColors.dayInk);
    return PhonePage(
      theme: nightTheme,
      children: [
        RoomHeader(status: status),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: ListeningCircle(
                size: circleSize(context, 212),
                level: status.level * .5,
                child: Column(
                  spacing: 4,
                  children: [
                    Text(
                      AppText.of(context).stateListening,
                      style: ink(type.displaySmall),
                    ),
                    Text(circleDetail, style: ink(type.titleMedium)),
                  ],
                ),
              ),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.nightText,
            borderRadius: BorderRadius.circular(32),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              Icon(icon, size: 42, color: AppColors.dayInk),
              StateHeadline(title, style: ink(type.headlineMedium)),
              Text(message, style: ink(type.bodyLarge)),
              Theme(
                data: dayTheme,
                child: AppButton(
                  label: dismissLabel,
                  look: ButtonLook.main,
                  height: 64,
                  onPressed: onDismiss,
                ),
              ),
            ],
          ),
        ),
        secondary,
      ],
    );
  }
}

/// Live video, with the listening state kept in view below it.
class LookView extends StatelessWidget {
  const LookView({
    super.key,
    required this.status,
    required this.controls,
    required this.picture,
    required this.onClose,
  });

  final ParentStatus status;
  final ParentControls controls;

  /// The video itself. Left out as soon as it stops being live, because a
  /// frozen picture that looks live is the worst thing this app could show.
  final Widget picture;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final type = nightTheme.textTheme;
    final screen = MediaQuery.sizeOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.4);
    final loud = status.loudSince != null;
    final dimmer = status.nightLight ? status.nightLightLevel : null;
    final flash = status.nightLight ? status.nightLightFlash : null;
    final below =
        248 +
        (status.can(ParentAbility.nightLight) ? 76 : 0) +
        (dimmer == null ? 0 : 68) +
        (flash == null ? 0 : 68) +
        (status.boostTooWarm ? 64 : 0) +
        (status.lightProblem == null ? 0 : 64) +
        (status.cameraStuck ? 64 : 0);
    return PhonePage(
      theme: nightTheme,
      behind: Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          // What the controls below leave free.
          height: math.max(160, screen.height - below * (textScale + 1) / 2),
          width: double.infinity,
          child: status.pictureIsLive
              ? ClipRect(child: picture)
              : ColoredBox(
                  color: AppColors.nightCard,
                  child: _NoPicture(status: status),
                ),
        ),
      ),
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 100, bottom: 48),
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    if (status.pictureIsLive)
                      _Pill(
                        label: text.parentLive(
                          formatTime(context, status.at, seconds: true),
                        ),
                      )
                    else
                      const SizedBox(),
                    if (status.can(ParentAbility.switchCamera))
                      _Pill(
                        label: text.parentSwitchCamera,
                        onPressed: controls.switchCamera,
                      ),
                    if (status.can(ParentAbility.nightBoost))
                      _Pill(
                        label: text.parentNightBoost,
                        on: status.nightBoost,
                        onPressed: () =>
                            controls.setNightBoost(!status.nightBoost),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Row(
          spacing: 20,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: ListeningCircle(
                size: 60,
                color: loud ? AppColors.loud : AppColors.listening,
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text.stateListening, style: type.headlineMedium),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      roomSound(text, status),
                      style: type.bodyLarge!.copyWith(
                        color: AppColors.nightMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        ButtonPair(
          AppButton(
            label: text.parentStopLooking,
            icon: Icons.visibility_off_outlined,
            look: ButtonLook.bright,
            height: 98,
            stacked: true,
            onPressed: onClose,
          ),
          status.can(ParentAbility.talk)
              ? TalkButton(onTalk: controls.talk)
              : null,
        ),
        if (status.cameraStuck)
          Text(text.cameraSwitchFailed, style: type.bodyMedium),
        if (status.lightProblem case final problem?)
          Text(lightProblemText(text, problem), style: type.bodyMedium),
        if (status.boostTooWarm)
          Text(text.parentNightBoostTooWarm, style: type.bodyMedium),
        if (flash != null)
          Row(
            spacing: 8,
            children: [
              for (final (label, value) in [
                (text.parentLightScreen, false),
                (text.nurseryLightFlash, true),
              ])
                Expanded(
                  child: Semantics(
                    selected: flash == value,
                    child: AppButton(
                      label: label,
                      look: flash == value
                          ? ButtonLook.on
                          : ButtonLook.outlined,
                      height: 56,
                      onPressed: () => controls.setNightLightFlash(value),
                    ),
                  ),
                ),
            ],
          ),
        if (dimmer != null)
          BrightnessSlider(
            value: dimmer,
            onChanged: controls.setNightLightLevel,
          ),
        if (status.can(ParentAbility.nightLight))
          AppButton(
            label: text.parentNightLight,
            icon: Icons.lightbulb_outline_rounded,
            look: status.nightLight ? ButtonLook.on : ButtonLook.outlined,
            height: 56,
            onPressed: () => controls.setNightLight(!status.nightLight),
          ),
      ],
    );
  }
}

class _NoPicture extends StatelessWidget {
  const _NoPicture({required this.status});

  final ParentStatus status;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final type = nightTheme.textTheme;
    final waiting = status.cameraRunning && status.sinceFrame == null;
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 40, 32, 60),
        // A small phone with large text leaves little room here.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Icon(
                  waiting
                      ? Icons.videocam_outlined
                      : Icons.videocam_off_outlined,
                  size: 42,
                  color: AppColors.nightMuted,
                ),
                Text(
                  waiting
                      ? text.parentPictureWaiting
                      : text.parentPictureStopped,
                  textAlign: TextAlign.center,
                  style: type.titleLarge,
                ),
                Text(
                  text.parentPictureSoundOn,
                  textAlign: TextAlign.center,
                  style: type.bodyLarge!.copyWith(color: AppColors.nightMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, this.onPressed, this.on = false});

  final String label;
  final VoidCallback? onPressed;
  final bool on;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onPressed != null,
    toggled: onPressed == null ? null : on,
    child: Material(
      color: on ? AppColors.listening : AppColors.night,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          child: Text(
            label,
            style: nightTheme.textTheme.bodyMedium!.copyWith(
              fontWeight: FontWeight.w700,
              color: on ? AppColors.dayInk : null,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Breaks at the space nearest the middle, and nowhere else. Too wide a line is
/// then shrunk, where more lines would push the rest off the screen.
@visibleForTesting
String onTwoLines(String words) {
  final middle = words.length / 2;
  int? best;
  for (final space in ' '.allMatches(words)) {
    if (best == null || (space.start - middle).abs() < (best - middle).abs()) {
      best = space.start;
    }
  }
  final joined = words.replaceAll(' ', '\u00a0');
  return best == null ? joined : joined.replaceRange(best, best + 1, '\n');
}
