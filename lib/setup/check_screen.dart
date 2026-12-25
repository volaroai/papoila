import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ui/buttons.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';
import 'model.dart';
import 'services.dart';
import 'strings.dart';
import 'trouble_view.dart';
import 'widgets.dart';

/// Tonight's check: the worst problem on top, everything else in a list.
class CheckScreen extends StatefulWidget {
  const CheckScreen({
    super.key,
    required this.services,
    required this.onTestAlarm,
    required this.onStart,
    this.alarmHeardAt,
    this.onPairAgain,
  });

  final SetupServices services;
  final VoidCallback onTestAlarm;
  final VoidCallback onStart;

  /// When the parent last said the test alarm was loud enough.
  final DateTime? alarmHeardAt;

  /// For a nursery phone that no longer knows this one. Null leaves it out.
  final VoidCallback? onPairAgain;

  @override
  State<CheckScreen> createState() => _CheckScreenState();
}

class _CheckScreenState extends State<CheckScreen> {
  NightReadiness _readiness = NightReadiness(const []);
  StreamSubscription<List<NightCheck>>? _checks;

  @override
  void initState() {
    super.initState();
    _checks = widget.services.watchChecks().listen(
      (checks) => setState(() => _readiness = NightReadiness(checks)),
      // Old results must not stay on screen once nobody is checking.
      onError: (_) => setState(() => _readiness = NightReadiness.noAnswer()),
    );
  }

  @override
  void dispose() {
    _checks?.cancel();
    super.dispose();
  }

  String _title() {
    final problems = _readiness.problems.length;
    if (problems > 0) return context.strings.setupCheckToFix(problems);
    return _readiness.pending
        ? context.strings.setupCheckRunning
        : context.strings.setupCheckReady;
  }

  String _detail(CheckKind kind) {
    final check = _readiness[kind];
    if (check == null) return context.strings.setupCheckPending;
    if (check.problem case final problem?) {
      return context.strings.problemShort(problem);
    }
    if (kind == CheckKind.alarm && widget.alarmHeardAt != null) {
      final time = TimeOfDay.fromDateTime(widget.alarmHeardAt!);
      return context.strings.setupCheckAlarmTested(
        MaterialLocalizations.of(context).formatTimeOfDay(
          time,
          alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
        ),
      );
    }
    return context.strings.checkOk(kind);
  }

  MarkState _mark(CheckKind kind) => switch (_readiness[kind]) {
    null => MarkState.waiting,
    NightCheck(problem: null) => MarkState.good,
    _ => MarkState.problem,
  };

  bool _joining = false;

  Future<void> _useOwnNetwork(OwnNetworkDesk desk) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _joining = true);
    try {
      await desk.join();
    } catch (error) {
      if (mounted) messenger.showTrouble(context, error);
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  /// How to go on where there is no Wi-Fi: with one tap when this phone knows
  /// the nursery phone's own network, and with a scan when it doesn't.
  (String, String, VoidCallback?)? _withoutWifi(CheckProblem problem) {
    if (problem != CheckProblem.noWifi && problem != CheckProblem.noContact) {
      return null;
    }
    final text = context.strings;
    return switch (widget.services.ownNetwork) {
      null => null,
      final desk when desk.inUse => null,
      final desk when desk.canJoin => (
        text.withoutWifiBothPhones,
        text.withoutWifi,
        _joining ? null : () => unawaited(_useOwnNetwork(desk)),
      ),
      _ => switch (widget.onPairAgain) {
        null => null,
        final again => (text.withoutWifiScanAgain, text.setupPairAgain, again),
      },
    };
  }

  /// What the person can do about it on this phone, and what that is called.
  (String, VoidCallback)? _wayOut(CheckProblem problem) => switch (problem) {
    CheckProblem.noWifi => switch (widget.services.openWifi) {
      null => null,
      final open => (
        context.strings.troubleOpenWifi,
        () => unawaited(orSaySo(context, open)),
      ),
    },
    CheckProblem.notPaired => switch (widget.onPairAgain) {
      null => null,
      final again => (context.strings.setupPairAgain, again),
    },
    _ when problem.fixedHere => (
      context.strings.setupFixIt,
      () => unawaited(orSaySo(context, () => widget.services.fix(problem))),
    ),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final worst = _readiness.problems.firstOrNull;
    return SetupPage(
      sample: widget.services.isSample,
      children: [
        Semantics(liveRegion: true, child: SetupTitle(_title())),
        if (worst != null)
          _ProblemCard(
            check: worst,
            wayOut: _wayOut(worst.problem!),
            withoutWifi: _withoutWifi(worst.problem!),
          ),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final kind in CheckKind.values)
                if (kind != worst?.kind)
                  StateRow(
                    state: _mark(kind),
                    name: context.strings.checkName(kind),
                    detail: _detail(kind),
                  ),
            ],
          ),
        ),
        AppButton(
          label: context.strings.setupSoundTestAlarm,
          icon: Icons.notifications_none_rounded,
          look: ButtonLook.plain,
          onPressed: widget.onTestAlarm,
        ),
        AppButton(
          label: _readiness.canStart
              ? worst == null
                    ? context.strings.setupStart
                    : _readiness.problems.length == 1
                    ? context.strings.startAnyway(worst.problem!)
                    : context.strings.startAnyway(CheckProblem.mayClose)
              : worst == null
              ? context.strings.setupCheckPending
              : context.strings.setupCannotStart,
          onPressed: _readiness.canStart ? widget.onStart : null,
          look: ButtonLook.main,
          height: 72,
        ),
      ],
    );
  }
}

class _ProblemCard extends StatelessWidget {
  const _ProblemCard({
    required this.check,
    required this.wayOut,
    required this.withoutWifi,
  });

  final NightCheck check;
  final (String, VoidCallback)? wayOut;

  /// What it means, what the button says, and what it does.
  final (String, String, VoidCallback?)? withoutWifi;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: AppColors.dayInk,
      borderRadius: BorderRadius.circular(28),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Row(
          spacing: 16,
          children: [
            Icon(
              switch (check.kind) {
                CheckKind.charger => Icons.power_rounded,
                CheckKind.microphone => Icons.mic_off_rounded,
                CheckKind.camera => Icons.videocam_off_rounded,
                CheckKind.connection => Icons.wifi_off_rounded,
                CheckKind.staysOpen => Icons.lock_open_rounded,
                CheckKind.alarm => Icons.notifications_off_outlined,
              },
              size: 44,
              color: AppColors.listening,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  WholeWords(
                    child: Text(
                      context.strings.problemTitle(check),
                      style: dayTheme.textTheme.titleLarge!.copyWith(
                        color: AppColors.nightText,
                      ),
                    ),
                  ),
                  Text(
                    context.strings.problemHelp(check),
                    style: dayTheme.textTheme.bodyMedium!.copyWith(
                      color: AppColors.nightText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (wayOut case (final label, final go))
          AppButton(label: label, look: ButtonLook.plain, onPressed: go),
        if (withoutWifi case (final help, final label, final go)) ...[
          Text(
            help,
            style: dayTheme.textTheme.bodyMedium!.copyWith(
              color: AppColors.nightText,
            ),
          ),
          AppButton(label: label, look: ButtonLook.plain, onPressed: go),
        ],
      ],
    ),
  );
}
