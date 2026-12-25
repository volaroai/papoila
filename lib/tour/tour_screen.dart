import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_text.dart';
import '../light.dart';
import '../parent/morning_screen.dart';
import '../parent/night_summary.dart';
import '../setup/code_screen.dart';
import '../ui/buttons.dart';
import '../ui/format.dart';
import '../ui/listening_circle.dart';
import '../ui/phone_page.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';
import 'nursery_scene.dart';

enum _Step { start, pair, cry, look, lost, morning }

/// A pretend night to play with: the nursery above, the parent's phone below,
/// and one thing to do in each step.
///
/// Everything here is drawn. It is given no way to reach the microphone, the
/// camera, the other phone or the alarm, and must stay that way.
class TourScreen extends StatefulWidget {
  const TourScreen({super.key, required this.firstTime, required this.onDone});

  /// Shown before setup, so its end leads there.
  final bool firstTime;

  /// The parent finished or skipped.
  final VoidCallback onDone;

  @override
  State<TourScreen> createState() => _TourScreenState();
}

class _TourScreenState extends State<TourScreen>
    with SingleTickerProviderStateMixin {
  static const _alarmAfter = 45;
  static const _tapsToCry = 4;
  static const _enoughLight = .45;

  var _step = _Step.start;

  /// The parent did what the step asks for.
  var _done = false;
  var _taps = 0;
  var _light = 0.0;
  var _colour = LightColour.warm;

  /// The seconds until the alarm, about nine times faster than on a real night.
  late final _countdown =
      AnimationController(
        vsync: this,
        duration: const Duration(seconds: 5),
        // This is waiting, not decoration.
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _finish();
      });

  @override
  void dispose() {
    _countdown.dispose();
    super.dispose();
  }

  bool get _checking => _countdown.isAnimating;

  void _go(_Step step) {
    _countdown.reset();
    setState(() {
      _step = step;
      _done = false;
      _taps = 0;
      _light = 0;
      _colour = LightColour.warm;
    });
  }

  void _finish() {
    if (_done) return;
    HapticFeedback.mediumImpact();
    setState(() => _done = true);
  }

  void _tapBaby() {
    if (_done) return;
    HapticFeedback.selectionClick();
    setState(() => _taps++);
    if (_taps == _tapsToCry) _finish();
  }

  void _setLight(double light) {
    setState(() => _light = light);
    if (light >= _enoughLight) _finish();
  }

  void _setColour(LightColour colour) {
    setState(() => _colour = colour);
    _setLight(math.max(_light, .6));
  }

  void _switchOff() => setState(() {
    _countdown.forward();
  });

  /// Does the step for a parent who can't or won't.
  void _showMe() {
    switch (_step) {
      case _Step.pair:
        _finish();
      case _Step.cry:
        setState(() => _taps = _tapsToCry);
        _finish();
      case _Step.look:
        _setLight(.8);
      case _Step.lost:
        _switchOff();
      case _Step.start || _Step.morning:
        break;
    }
  }

  /// The light in the drawn room.
  Color get _shade => switch (_step) {
    _Step.start || _Step.pair || _Step.morning => Colors.white,
    _Step.cry || _Step.lost => const Color(0xFF8A6A72),
    // Never quite black, so that there is something to look for.
    _Step.look => Color.lerp(
      const Color(0xFF0C0C0C),
      _colour == LightColour.red ? const Color(0xFFFF4A30) : _colour.color,
      _light,
    )!,
  };

  ThemeData get _theme => switch (_step) {
    _Step.start || _Step.pair || _Step.morning => dayTheme,
    _Step.lost when _done => lostContactTheme,
    _Step.cry || _Step.look || _Step.lost => nightTheme,
  };

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final theme = _theme;
    return PopScope(
      canPop: _step == _Step.start,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(_Step.values[_step.index - 1]);
      },
      child: PhonePage(
        theme: theme,
        spacing: 14,
        behind: AnimatedContainer(
          duration: const Duration(milliseconds: 400),
          color: theme.scaffoldBackgroundColor,
        ),
        children: [
          if (_step == _Step.start) ...[
            _Words(
              title: text.tourTitle,
              detail: text.tourIntro,
              style: theme.textTheme.headlineLarge!,
            ),
          ] else ...[
            _Progress(
              step: _step.index,
              count: _Step.values.length - 1,
              onSkip: _step == _Step.morning ? null : widget.onDone,
            ),
            _stepWords(context, text, theme),
          ],
          if (_step == _Step.morning) ...[
            Expanded(
              child: Center(child: NightRing(night: _night)),
            ),
            Text('${text.homeNotReady} ${text.tourNoHealth}'),
          ] else ...[
            Expanded(
              flex: 4,
              child: _Nursery(
                label: text.parentRoom,
                scene: _scene(),
                showCode: _step == _Step.pair && !_done,
                target: switch (_step) {
                  _Step.cry when !_done => (
                    spot: SceneSpots.cot,
                    label: text.tourCryTarget,
                    onTap: _tapBaby,
                  ),
                  _Step.lost when !_done && !_checking => (
                    spot: SceneSpots.phone,
                    label: text.tourLostTarget,
                    onTap: _switchOff,
                  ),
                  _ => null,
                },
              ),
            ),
            Expanded(
              flex: 5,
              child: _YourPhone(
                onSlidUp: _step == _Step.pair && !_done ? _finish : null,
                child: _phoneScreen(text),
              ),
            ),
          ],
          ..._buttons(text),
        ],
      ),
    );
  }

  Widget _stepWords(BuildContext context, AppText text, ThemeData theme) {
    final (title, detail) = switch (_step) {
      _Step.pair when _done => (text.tourPairedTitle, text.tourPairedText),
      _Step.pair => (text.tourPairTitle, text.tourPairText),
      _Step.cry when _done => (text.tourCriedTitle, text.tourCriedText),
      _Step.cry => (text.tourCryTitle, text.tourCryText),
      _Step.look when _done => (text.tourLookedTitle, text.tourLookedText),
      _Step.look => (text.tourLookTitle, text.tourLookText),
      _Step.lost when _done => (text.tourKnowTitle, text.tourKnowText),
      _Step.lost when _checking => (
        text.tourCheckingTitle,
        text.tourCheckingText(text.durationSeconds(_alarmAfter)),
      ),
      _Step.lost => (text.tourLostTitle, text.tourLostText),
      _Step.start ||
      _Step.morning => (text.tourMorningTitle, text.tourMorningText),
    };
    return ConstrainedBox(
      // The drawings stay in place while the words change.
      constraints: const BoxConstraints(minHeight: 152),
      child: _Words(
        time: formatTime(context, _clock),
        title: title,
        detail: detail,
        style: theme.textTheme.headlineMedium!,
      ),
    );
  }

  static DateTime _at(int hour, int minute) =>
      DateTime(2026, 1, hour > 12 ? 1 : 2, hour, minute);

  DateTime get _clock => switch (_step) {
    _Step.start || _Step.pair => _night.start,
    _Step.cry => _night.loud.single.start,
    _Step.look => _at(2, 40),
    _Step.lost => _night.gaps.single.start,
    _Step.morning => _night.end,
  };

  /// What the parent has just played.
  static final _night = NightSummary(
    start: _at(20, 40),
    end: _at(6, 16),
    loud: [NightSpan(_at(2, 15), const Duration(minutes: 6))],
    crying: [NightSpan(_at(2, 15), const Duration(minutes: 6))],
    gaps: [NightSpan(_at(3, 40), const Duration(minutes: 1))],
  );

  Widget _scene() {
    final rocking = _step == _Step.cry && _taps > 0;
    return TweenAnimationBuilder(
      tween: Tween(end: rocking ? (_taps.isOdd ? -.035 : .035) : .0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 120),
      builder: (context, tilt, _) => CustomPaint(
        painter: NurseryScenePainter(
          tilt: tilt,
          shade: _shade,
          waves: math.min(_taps, 3),
          baby: switch (_taps) {
            0 => TourBaby.asleep,
            < _tapsToCry => TourBaby.awake,
            _ => TourBaby.crying,
          },
          phone: switch (_step) {
            _Step.pair when !_done => TourNurseryPhone.code,
            _Step.look when _light > 0 => TourNurseryPhone.lamp,
            _Step.lost when _done || _checking => TourNurseryPhone.off,
            _ => TourNurseryPhone.listening,
          },
        ),
      ),
    );
  }

  Widget _phoneScreen(AppText text) => switch (_step) {
    _Step.pair when _done => _Face(
      key: const ValueKey('paired'),
      children: [
        const CircleAvatar(
          radius: 44,
          backgroundColor: AppColors.listening,
          foregroundColor: AppColors.dayInk,
          child: Icon(Icons.check_rounded, size: 60),
        ),
        const SizedBox(height: 12),
        Text(
          text.setupScanPairedTitleVerified(text.parentRoom),
          textAlign: TextAlign.center,
          style: nightTheme.textTheme.titleLarge,
        ),
      ],
    ),
    _Step.pair => _Face(
      key: const ValueKey('scan'),
      children: [
        const Icon(Icons.keyboard_double_arrow_up_rounded, size: 96),
        Text(
          text.tourPairHint,
          textAlign: TextAlign.center,
          style: nightTheme.textTheme.titleLarge,
        ),
      ],
    ),
    _Step.look => _LookingIn(
      shade: _shade,
      light: _light,
      colour: _colour,
      onLight: _setLight,
      onColour: _setColour,
    ),
    _Step.lost when _done => ColoredBox(
      color: AppColors.lostContact,
      child: _Face(
        children: [
          WholeWords(
            child: Text(
              text.stateNotListening,
              textAlign: TextAlign.center,
              style: lostContactTheme.textTheme.displayMedium,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            text.parentLostGo,
            textAlign: TextAlign.center,
            style: lostContactTheme.textTheme.titleLarge,
          ),
        ],
      ),
    ),
    _Step.lost when _checking => _Face(
      children: [
        CheckingRing(
          size: 176,
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: AppColors.lostContact),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text.stateChecking,
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(text.parentAlarmIn),
                AnimatedBuilder(
                  animation: _countdown,
                  builder: (context, _) => Text(
                    text.parentSecondsShort(
                      (_alarmAfter * (1 - _countdown.value)).ceil(),
                    ),
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
    _ => _Hearing(
      noise: _taps / _tapsToCry,
      title: _taps < _tapsToCry ? text.stateListening : text.stateLoud,
      detail: switch (_taps) {
        0 => text.parentRoomQuiet,
        < _tapsToCry => text.tourCryNoise,
        _ => text.parentSoundsLikeCrying,
      },
    ),
  };

  List<Widget> _buttons(AppText text) => switch (_step) {
    _Step.start => [
      AppButton(
        label: text.tourStart,
        look: ButtonLook.main,
        height: 72,
        onPressed: () => _go(_Step.pair),
      ),
      _QuietButton(
        label: widget.firstTime ? text.tourSkipSetup : text.tourNotNow,
        onPressed: widget.onDone,
      ),
    ],
    _Step.morning => [
      AppButton(
        label: widget.firstTime ? text.tourSetUp : text.setupDone,
        look: ButtonLook.main,
        height: 72,
        onPressed: widget.onDone,
      ),
      _QuietButton(label: text.tourAgain, onPressed: () => _go(_Step.pair)),
    ],
    _ when _done => [
      AppButton(
        label: _step == _Step.lost ? text.tourSeeMorning : text.tourNext,
        look: _step == _Step.cry || _step == _Step.look
            ? ButtonLook.bright
            : ButtonLook.main,
        height: 72,
        onPressed: () => _go(_Step.values[_step.index + 1]),
      ),
    ],
    _ when _checking => const [SizedBox(height: 72)],
    _ => [_QuietButton(label: text.tourShowMe, height: 72, onPressed: _showMe)],
  };
}

class _Words extends StatelessWidget {
  const _Words({
    this.time,
    required this.title,
    required this.detail,
    required this.style,
  });

  final String? time;
  final String title;
  final String detail;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        if (time case final time?)
          Text(time, style: Theme.of(context).textTheme.titleMedium),
        Semantics(
          header: true,
          child: WholeWords(child: Text(title, style: style)),
        ),
        Text(detail, style: Theme.of(context).textTheme.bodyMedium),
      ],
    ),
  );
}

class _Progress extends StatelessWidget {
  const _Progress({
    required this.step,
    required this.count,
    required this.onSkip,
  });

  final int step;
  final int count;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final ink = Theme.of(context).colorScheme.onSurface;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Semantics(
              label: text.tourProgress(step, count),
              child: Row(
                spacing: 6,
                children: [
                  for (var i = 1; i <= count; i++)
                    Expanded(
                      child: Container(
                        height: 8,
                        decoration: BoxDecoration(
                          color: ink.withValues(alpha: i <= step ? 1 : .25),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (onSkip case final onSkip?)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: ink,
                minimumSize: const Size(48, 48),
              ),
              onPressed: onSkip,
              child: Text(text.tourSkip),
            ),
        ],
      ),
    );
  }
}

/// Less inviting than the way forward, but as easy to hit.
class _QuietButton extends StatelessWidget {
  const _QuietButton({
    required this.label,
    required this.onPressed,
    this.height = 56,
  });

  final String label;
  final VoidCallback onPressed;
  final double height;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      minimumSize: Size(48, height),
      textStyle: Theme.of(context).textTheme.labelLarge!
          .copyWith(decoration: TextDecoration.underline),
    ),
    onPressed: onPressed,
    child: Text(label, textAlign: TextAlign.center),
  );
}

typedef _Target = ({Rect spot, String label, VoidCallback onTap});

class _Nursery extends StatelessWidget {
  const _Nursery({
    required this.label,
    required this.scene,
    required this.showCode,
    required this.target,
  });

  final String label;
  final Widget scene;
  final bool showCode;

  /// The thing to tap in this step.
  final _Target? target;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 132),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: Stack(
        children: [
          Positioned.fill(child: scene),
          if (showCode)
            _spot(
              SceneSpots.code,
              const ExcludeSemantics(
                child: FittedBox(
                  child: SizedBox.square(
                    dimension: 230,
                    // Not a pairing code: a scanner says it isn't ours.
                    child: PairingQr('Baby monitor tour'),
                  ),
                ),
              ),
            ),
          _Tag(label),
          if (target case final target?)
            _spot(
              target.spot,
              Semantics(
                button: true,
                label: target.label,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: target.onTap,
                  child: const _TapHint(),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _spot(Rect spot, Widget child) => Positioned.fill(
    child: LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Positioned.fromRect(
            rect: SceneSpots.place(spot, box.biggest),
            child: child,
          ),
        ],
      ),
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 16,
    top: 10,
    right: 16,
    child: IgnorePointer(
      child: Text(
        label,
        style: nightTheme.textTheme.bodySmall!.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

/// A ring that keeps opening where the finger should go.
class _TapHint extends StatefulWidget {
  const _TapHint();

  @override
  State<_TapHint> createState() => _TapHintState();
}

class _TapHintState extends State<_TapHint>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse
        ..stop()
        ..value = .3;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) => Transform.scale(
        scale: .7 + .5 * Curves.easeOut.transform(_pulse.value),
        child: Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 1 - _pulse.value),
              width: 6,
            ),
          ),
        ),
      ),
    ),
  );
}

/// The parent's phone. While [onSlidUp] is set, it can be pushed up to the
/// nursery phone, and springs back when let go too early.
class _YourPhone extends StatefulWidget {
  const _YourPhone({required this.onSlidUp, required this.child});

  final VoidCallback? onSlidUp;
  final Widget child;

  @override
  State<_YourPhone> createState() => _YourPhoneState();
}

class _YourPhoneState extends State<_YourPhone> {
  static const _farEnough = 70.0;

  var _up = 0.0;
  var _held = false;

  void _letGo() => setState(() {
    _held = false;
    _up = 0;
  });

  void _slide(DragUpdateDetails drag) {
    if (!_held) return;
    setState(() => _up = (_up - drag.delta.dy).clamp(0, _farEnough));
    if (_up < _farEnough) return;
    _letGo();
    widget.onSlidUp?.call();
  }

  @override
  Widget build(BuildContext context) {
    final slides = widget.onSlidUp != null;
    final scheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 200),
      child: GestureDetector(
        onVerticalDragStart: slides
            ? (_) => setState(() => _held = true)
            : null,
        onVerticalDragUpdate: slides ? _slide : null,
        onVerticalDragEnd: slides ? (_) => _letGo() : null,
        onVerticalDragCancel: slides ? _letGo : null,
        child: AnimatedContainer(
          duration: _held ? Duration.zero : const Duration(milliseconds: 300),
          curve: Curves.easeOutBack,
          transform: Matrix4.translationValues(0, -_up, 0),
          decoration: BoxDecoration(
            color: Theme.brightnessOf(context) == Brightness.dark
                ? scheme.outline
                : scheme.onSurface,
            borderRadius: BorderRadius.circular(40),
          ),
          padding: const EdgeInsets.all(9),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(31),
            child: Theme(
              data: nightTheme,
              child: Material(
                color: AppColors.night,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned.fill(child: widget.child),
                    if (Theme.brightnessOf(context) == Brightness.light &&
                        scheme.surface != AppColors.lostContact)
                      _Tag(AppText.of(context).tourYourPhone),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What a drawn phone shows, made smaller where it doesn't fit.
class _Face extends StatelessWidget {
  const _Face({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 300),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    ),
  );
}

/// The listening circle, swelling past the edges of the phone as the baby gets
/// louder.
class _Hearing extends StatelessWidget {
  const _Hearing({
    required this.noise,
    required this.title,
    required this.detail,
  });

  /// From 0 to 1, where 1 is loud.
  final double noise;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Center(
    child: AnimatedScale(
      scale: 1 + noise * .3,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
      curve: Curves.easeOutBack,
      child: OverflowBox(
        maxHeight: double.infinity,
        child: ListeningCircle(
          size: 152,
          color: noise < 1 ? AppColors.listening : AppColors.loud,
          child: SizedBox(
            width: 172,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 28,
                    height: 1.05,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: const TextStyle(
                    fontSize: 16,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _LookingIn extends StatelessWidget {
  const _LookingIn({
    required this.shade,
    required this.light,
    required this.colour,
    required this.onLight,
    required this.onColour,
  });

  final Color shade;
  final double light;
  final LightColour colour;
  final ValueChanged<double> onLight;
  final ValueChanged<LightColour> onColour;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: CustomPaint(painter: CotPicturePainter(shade: shade)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  label: text.nurseryBrightness,
                  child: Slider(
                    value: light,
                    activeColor: AppColors.listening,
                    inactiveColor: AppColors.nightLine,
                    onChanged: onLight,
                  ),
                ),
              ),
              for (final (choice, name) in [
                (LightColour.white, text.nurseryLightWhite),
                (LightColour.warm, text.nurseryLightWarm),
                (LightColour.red, text.nurseryLightRed),
              ])
                Semantics(
                  button: true,
                  selected: choice == colour,
                  label: name,
                  child: InkResponse(
                    radius: 24,
                    onTap: () => onColour(choice),
                    child: Container(
                      width: 48,
                      height: 48,
                      padding: const EdgeInsets.all(4),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: choice.color,
                          border: Border.all(
                            width: 5,
                            color: choice == colour
                                ? AppColors.nightText
                                : AppColors.nightLine,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
