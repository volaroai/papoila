import '../host.dart';

/// What to do to the next night on purpose. Used once, then forgotten.
class TestPlan {
  const TestPlan({
    this.fault = Fault.none,
    this.after = const Duration(minutes: 2),
    this.quick = false,
    this.backupNotification = true,
  });

  final Fault fault;
  final Duration after;

  /// Rings within a minute, to try an alarm without waiting.
  final bool quick;

  /// iPhone only: also sends a notification with the backup alarm.
  final bool backupNotification;

  TestPlan copyWith({
    Fault? fault,
    Duration? after,
    bool? quick,
    bool? backupNotification,
  }) => TestPlan(
    fault: fault ?? this.fault,
    after: after ?? this.after,
    quick: quick ?? this.quick,
    backupNotification: backupNotification ?? this.backupNotification,
  );
}
