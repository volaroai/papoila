import 'package:material_ui/material_ui.dart';

import '../crying.dart';
import '../l10n/app_text.dart';
import '../ui/buttons.dart';
import '../ui/format.dart';
import '../ui/whole_words.dart';
import 'parent_status.dart';

/// The room's name and the time, at the top of a night screen.
class RoomHeader extends StatelessWidget {
  const RoomHeader({super.key, required this.status});

  final ParentStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: 12,
      children: [
        Expanded(
          child: Text(
            AppText.of(context).parentRoom,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleLarge,
          ),
        ),
        Text(
          formatTime(context, status.at),
          style: theme.textTheme.titleLarge!.copyWith(
            fontWeight: FontWeight.w500,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// The headline of a state. Screen readers say it as soon as it changes.
class StateHeadline extends StatelessWidget {
  const StateHeadline(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    liveRegion: true,
    child: WholeWords(child: Text(text, style: style)),
  );
}

/// The three things the rest of the night depends on.
class NightFacts extends StatelessWidget {
  const NightFacts({super.key, required this.status});

  final ParentStatus status;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        _Fact(
          icon: switch (status.charging) {
            true => Icons.power_outlined,
            false => Icons.power_off_outlined,
            null => Icons.battery_unknown_rounded,
          },
          title: switch (status.charging) {
            true => text.parentCharging,
            false => text.parentUnplugged,
            null => text.parentBatteryUnknown,
          },
          detail: switch (status.battery) {
            final percent? => text.parentPercent(percent),
            null => text.parentUnknown,
          },
        ),
        _Fact(
          icon: status.weakSignal
              ? Icons.wifi_2_bar_rounded
              : Icons.wifi_rounded,
          title: switch (status.network) {
            Network.homeWifi => text.parentHomeWifi,
            Network.internet => text.parentInternet,
            Network.direct => text.parentDirect,
            null => text.parentConnection,
          },
          detail: status.network == null
              ? text.parentUnknown
              : status.weakSignal
              ? text.parentSignalWeak
              : text.parentSignalStrong,
        ),
        _Fact(
          icon: status.alarmReady
              ? Icons.notifications_none_rounded
              : Icons.notifications_off_outlined,
          title: status.alarmReady
              ? text.parentAlarmReady
              : text.parentAlarmOff,
          detail: !status.alarmReady
              ? text.parentAlarmCheck
              : switch (status.alarmTestedAt) {
                  final time? => text.parentAlarmTested(
                    formatTime(context, time),
                  ),
                  null => text.parentAlarmUntested,
                },
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.title, required this.detail});

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Expanded(
      child: MergeSemantics(
        child: Column(
          spacing: 3,
          children: [
            Icon(icon, size: 26, color: muted),
            WholeWords(
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium!.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            WholeWords(
              child: Text(
                detail,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall!.copyWith(color: muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the room sounds like, for beside the word "Listening".
String roomSound(AppText text, ParentStatus status) => [
  if (status.loudSince != null) text.stateLoud,
  if (status.cryingSince != null) text.parentSoundsLikeCrying,
  if (status.loudSince == null && status.cryingSince == null)
    text.parentRoomQuiet,
].join('. ');

/// Turns the crying label on and off, and admits when it does not work.
class CryButton extends StatelessWidget {
  const CryButton({super.key, required this.status, required this.controls});

  final ParentStatus status;
  final ParentControls controls;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final watch = status.cryWatch;
    return AppButton(
      label: switch (watch) {
        CryWatch.off => text.parentCryOff,
        CryWatch.starting || CryWatch.on => text.parentCryOn,
        CryWatch.notWorking => text.parentCryNotWorking,
      },
      icon: watch == CryWatch.on || watch == CryWatch.starting
          ? Icons.child_care_rounded
          : Icons.voice_over_off_outlined,
      look: ButtonLook.outlined,
      height: 56,
      onPressed: () => controls.spotCrying(watch == CryWatch.off),
    );
  }
}

/// Sends the parent's voice for as long as it is held.
class TalkButton extends StatefulWidget {
  const TalkButton({
    super.key,
    required this.onTalk,
    this.look = ButtonLook.plain,
    this.height = 98,
  });

  final ValueChanged<bool> onTalk;
  final ButtonLook look;
  final double height;

  @override
  State<TalkButton> createState() => _TalkButtonState();
}

class _TalkButtonState extends State<TalkButton> {
  bool _talking = false;

  void _set(bool talking) {
    // A finger that was down when the screen changed still reports here.
    if (!mounted || talking == _talking) return;
    setState(() => _talking = talking);
    widget.onTalk(talking);
  }

  @override
  void dispose() {
    // The screen can change under the parent's thumb. Never leave their
    // microphone open behind it.
    if (_talking) widget.onTalk(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final label = _talking ? text.parentTalking : text.parentTalk;
    return Semantics(
      button: true,
      label: label,
      // A screen reader can't hold, so a double tap starts and stops.
      onTap: () => _set(!_talking),
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AppButton(
          label: label,
          icon: Icons.mic_none_rounded,
          look: _talking ? ButtonLook.on : widget.look,
          height: widget.height,
          stacked: widget.height > 70,
          onPressed: () {},
        ),
      ),
    );
  }
}

/// Puts two buttons side by side, equally wide and equally tall. One that is
/// null leaves its room to the other.
class ButtonPair extends StatelessWidget {
  const ButtonPair(this.first, this.second, {super.key});

  final Widget? first;
  final Widget? second;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        for (final button in [first, second])
          if (button != null) Expanded(child: button),
      ],
    ),
  );
}
