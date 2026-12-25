import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'check_screen.dart';
import 'code_screen.dart';
import 'family_screen.dart';
import 'model.dart';
import 'permissions_screen.dart';
import 'role_screen.dart';
import 'scan_screen.dart';
import 'services.dart';
import 'strings.dart';
import 'test_alarm_screen.dart';

/// From a fresh install to the moment monitoring starts.
///
/// Nursery: role, permissions, code. Parent: role, scan, permissions, check.
class SetupFlow extends StatelessWidget {
  const SetupFlow({
    super.key,
    required this.services,
    required this.viewfinder,
    required this.onStart,
    this.sampleCode,
    this.startAt,
    this.onTour,
    this.roleFooter,
    this.alarmHeardAt,
    this.onAlarmHeard,
  });

  final SetupServices services;
  final ViewfinderBuilder viewfinder;
  final String? sampleCode;

  /// Skips the first question, to pair again in the same role.
  final PhoneRole? startAt;

  /// Opens the tour, from the first question.
  final VoidCallback? onTour;

  /// Shown under the first question.
  final Widget? roleFooter;
  final DateTime? alarmHeardAt;
  final ValueChanged<DateTime>? onAlarmHeard;

  /// Setup is done: hand over to the nursery or the parent screens.
  final void Function(BuildContext context, PhoneRole role) onStart;

  Future<void> _push(BuildContext context, WidgetBuilder builder) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: builder));

  @override
  Widget build(BuildContext context) => switch (startAt) {
    PhoneRole.nursery => _permissionsScreen(PhoneRole.nursery, _code),
    PhoneRole.parent => _scanScreen(),
    null => _roleScreen(),
  };

  Widget _roleScreen() => Builder(
    builder: (context) => RoleScreen(
      sample: services.isSample,
      onTour: onTour,
      footer: roleFooter,
      onChosen: (role) => switch (role) {
        PhoneRole.nursery => _permissions(context, role, _code),
        PhoneRole.parent => unawaited(
          // Back at the first question, so the nursery phone is let go.
          _push(
            context,
            (_) => _scanScreen(),
          ).then((_) => services.cancelPairing()),
        ),
      },
    ),
  );

  void _permissions(
    BuildContext context,
    PhoneRole role,
    void Function(BuildContext) next,
  ) => _push(context, (_) => _permissionsScreen(role, next));

  Widget _permissionsScreen(PhoneRole role, void Function(BuildContext) next) =>
      Builder(
        builder: (context) => PermissionsScreen(
          services: services,
          role: role,
          onDone: () => next(context),
        ),
      );

  void _code(BuildContext context) => _push(
    context,
    (context) => CodeScreen(
      services: services,
      forNursery: true,
      onDone: () => onStart(context, PhoneRole.nursery),
    ),
  );

  Widget _scanScreen() => Builder(
    builder: (context) => ScanScreen(
      services: services,
      viewfinder: viewfinder,
      sampleCode: sampleCode,
      onDone: () => _permissions(context, PhoneRole.parent, _check),
    ),
  );

  void _check(BuildContext context) => _push(
    context,
    (context) => TonightsCheck(
      services: services,
      alarmHeardAt: alarmHeardAt,
      onAlarmHeard: onAlarmHeard,
      onStart: () => onStart(context, PhoneRole.parent),
    ),
  );
}

/// The check together with its test alarm. Also opened on its own, on every
/// evening after the first.
class TonightsCheck extends StatefulWidget {
  const TonightsCheck({
    super.key,
    required this.services,
    required this.onStart,
    this.alarmHeardAt,
    this.onAlarmHeard,
    this.onPairAgain,
  });

  final SetupServices services;
  final VoidCallback onStart;

  /// See [CheckScreen.onPairAgain].
  final VoidCallback? onPairAgain;

  /// From an earlier evening.
  final DateTime? alarmHeardAt;
  final ValueChanged<DateTime>? onAlarmHeard;

  @override
  State<TonightsCheck> createState() => _TonightsCheckState();
}

class _TonightsCheckState extends State<TonightsCheck> {
  late DateTime? _heardAt = widget.alarmHeardAt;

  Future<void> _test() async {
    final heard = await Navigator.of(context).push(
      MaterialPageRoute<bool>(
        builder: (context) => TestAlarmScreen(
          services: widget.services,
          onClosed: (heard) => Navigator.of(context).pop(heard),
        ),
      ),
    );
    if (!mounted || heard == null) return;
    // A sample alarm makes no sound, so it cannot count as heard.
    final heardAt = heard && !widget.services.isSample ? DateTime.now() : null;
    setState(() => _heardAt = heardAt);
    if (heardAt != null) widget.onAlarmHeard?.call(heardAt);
  }

  @override
  Widget build(BuildContext context) => CheckScreen(
    services: widget.services,
    alarmHeardAt: _heardAt,
    onTestAlarm: _test,
    onStart: widget.onStart,
    onPairAgain: widget.onPairAgain,
  );
}

/// Who can listen, with the way to let in another phone.
class FamilyAccess extends StatelessWidget {
  const FamilyAccess({
    super.key,
    required this.desk,
    this.onAdd,
    this.onPairAgain,
  });

  final FamilyDesk desk;

  /// In place of showing a code right here.
  final VoidCallback? onAdd;

  /// Pairs this parent phone with a nursery phone. Null during a night, which
  /// it would end.
  final VoidCallback? onPairAgain;

  Future<void> _accept(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.strings.setupNotAdded;
    Navigator.of(context).pop();
    try {
      await desk.acceptPhone();
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  @override
  Widget build(BuildContext context) => FamilyScreen(
    desk: desk,
    onPairAgain: onPairAgain,
    onAdd:
        onAdd ??
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (context) => CodeScreen(
              services: desk,
              forNursery: false,
              onDone: () => unawaited(_accept(context)),
            ),
          ),
        ),
  );
}
