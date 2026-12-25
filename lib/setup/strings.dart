import 'package:material_ui/material_ui.dart';

import '../host.dart';
import '../l10n/app_text.dart';
import '../trouble.dart';
import 'model.dart';

extension SetupContext on BuildContext {
  AppText get strings => AppText.of(this);
}

/// Picks the words for each state. The words themselves are in
/// `lib/l10n/app_en.arb`, under keys that start with "setup".
extension SetupStrings on AppText {
  String permissionsTitle(PhoneRole role) => switch (role) {
    PhoneRole.nursery => setupPermissionsTitleNursery,
    PhoneRole.parent => setupPermissionsTitleParent,
  };

  String permissionsReady(PhoneRole role) => switch (role) {
    PhoneRole.nursery => setupPermissionsReadyNursery,
    PhoneRole.parent => setupPermissionsReadyParent,
  };

  String permissionName(PhonePermission permission) => switch (permission) {
    PhonePermission.microphone => setupPermissionNameMicrophone,
    PhonePermission.camera => setupPermissionNameCamera,
    PhonePermission.notifications => setupPermissionNameNotifications,
    PhonePermission.alarms => setupPermissionNameAlarms,
    PhonePermission.background => setupPermissionNameBackground,
  };

  String permissionReason(PhonePermission permission) => switch (permission) {
    PhonePermission.microphone => setupPermissionReasonMicrophone,
    PhonePermission.camera => setupPermissionReasonCamera,
    PhonePermission.notifications => setupPermissionReasonNotifications,
    PhonePermission.alarms => setupPermissionReasonAlarms,
    PhonePermission.background => setupPermissionReasonBackground,
  };

  String permissionAllow(PhonePermission permission) => switch (permission) {
    PhonePermission.microphone => setupPermissionAllowMicrophone,
    PhonePermission.camera => setupPermissionAllowCamera,
    PhonePermission.notifications => setupPermissionAllowNotifications,
    PhonePermission.alarms => setupPermissionAllowAlarms,
    PhonePermission.background => setupPermissionAllowBackground,
  };

  String permissionRefused(PhonePermission permission) => switch (permission) {
    PhonePermission.microphone => setupPermissionRefusedMicrophone,
    PhonePermission.camera => setupPermissionRefusedCamera,
    PhonePermission.notifications => setupPermissionRefusedNotifications,
    PhonePermission.alarms => setupPermissionRefusedAlarms,
    PhonePermission.background => setupPermissionRefusedBackground,
  };

  String troubleTitle(Trouble trouble) => switch (trouble) {
    Trouble.noWifi => troubleNoWifiTitle,
    Trouble.wifiOff => troubleWifiOffTitle,
    Trouble.networkNotAllowed => troubleNotAllowedTitle,
    Trouble.networkFailed => troubleNetworkFailedTitle,
    Trouble.notJoined => troubleNotJoinedTitle,
    Trouble.capture => troubleCaptureTitle,
    Trouble.nursery => troubleNurseryTitle,
    Trouble.unknown => troubleUnknownTitle,
  };

  String troubleHelp(Trouble trouble, {required bool forCode}) =>
      switch (trouble) {
        Trouble.noWifi =>
          forCode ? troubleNoWifiHelpCode : troubleNoWifiHelpStart,
        Trouble.wifiOff => troubleWifiOffHelp,
        Trouble.networkNotAllowed => troubleNotAllowedHelp,
        Trouble.networkFailed => troubleNetworkFailedHelp,
        Trouble.notJoined => troubleNotJoinedHelp,
        Trouble.capture => troubleCaptureHelp,
        Trouble.nursery => troubleNurseryHelp,
        Trouble.unknown => troubleUnknownHelp,
      };

  /// What the system asks before a phone may make its own network.
  String withoutWifiAsks(NetworkQuestion question) => switch (question) {
    NetworkQuestion.location => withoutWifiAsksLocation,
    NetworkQuestion.nearby => withoutWifiAsksNearby,
  };

  String codeTitle({required bool forNursery}) =>
      forNursery ? setupCodeTitle : setupCodeTitleOtherPhone;

  String codeNote(PairingTrust trust) => switch (trust) {
    PairingTrust.sample => setupCodeNoteSample,
    PairingTrust.verified => setupCodeNoteVerified,
  };

  String codeScannedTitle(PairedPhone phone) => switch (phone.trust) {
    PairingTrust.sample => setupCodeScannedTitleSample,
    PairingTrust.verified => setupCodeScannedTitleVerified(phone.name),
  };

  String codeScannedDetail(PairedPhone phone) => switch (phone.trust) {
    PairingTrust.sample => setupCodeScannedDetailSample(phone.name),
    PairingTrust.verified => setupCodeScannedDetailVerified,
  };

  String scanPairedTitle(PairedPhone phone) => switch (phone.trust) {
    PairingTrust.sample => setupScanPairedTitleSample,
    PairingTrust.verified => setupScanPairedTitleVerified(phone.name),
  };

  String scanPairedDetail(PairingTrust trust) => switch (trust) {
    PairingTrust.sample => setupScanPairedDetailSample,
    PairingTrust.verified => setupScanPairedDetailVerified,
  };

  String scanRejected(ScanRejection reason) => switch (reason) {
    ScanRejection.notOurs => setupScanRejectedNotOurs,
    ScanRejection.expired => setupScanRejectedExpired,
    ScanRejection.alreadyUsed => setupScanRejectedAlreadyUsed,
    ScanRejection.refused => setupScanRejectedRefused,
    ScanRejection.otherNetwork => setupScanRejectedOtherNetwork,
    ScanRejection.noWifi => troubleNoWifiTitle,
    ScanRejection.wifiOff => troubleWifiOffTitle,
    ScanRejection.notJoined => troubleNotJoinedTitle,
    ScanRejection.unreachable => setupScanRejectedUnreachable,
  };

  String scanRejectedHelp(ScanRejection reason) => switch (reason) {
    ScanRejection.notOurs => setupScanRejectedHelpNotOurs,
    ScanRejection.expired ||
    ScanRejection.alreadyUsed => setupScanRejectedHelpExpired,
    ScanRejection.refused => setupScanRejectedHelpRefused,
    ScanRejection.otherNetwork => setupScanRejectedHelpOtherNetwork,
    ScanRejection.noWifi => setupScanNoWifiHelp,
    ScanRejection.wifiOff => troubleWifiOffHelp,
    ScanRejection.notJoined => setupScanNotJoinedHelp,
    ScanRejection.unreachable => setupScanRejectedHelpUnreachable,
  };

  String checkName(CheckKind kind) => switch (kind) {
    CheckKind.charger => setupCheckNameCharger,
    CheckKind.microphone => setupCheckNameMicrophone,
    CheckKind.camera => setupCheckNameCamera,
    CheckKind.connection => setupCheckNameConnection,
    CheckKind.staysOpen => setupCheckNameStaysOpen,
    CheckKind.alarm => setupCheckNameAlarm,
  };

  String checkOk(CheckKind kind) => switch (kind) {
    CheckKind.charger => setupCheckOkCharger,
    CheckKind.microphone => setupCheckOkMicrophone,
    CheckKind.camera => setupCheckOkCamera,
    CheckKind.connection => setupCheckOkConnection,
    CheckKind.staysOpen => setupCheckOkStaysOpen,
    CheckKind.alarm => setupCheckOkAlarm,
  };

  String problemShort(CheckProblem problem) => switch (problem) {
    CheckProblem.microphoneOff ||
    CheckProblem.cameraOff => setupProblemShortTurnedOff,
    CheckProblem.microphoneSilent => setupProblemShortMicrophoneSilent,
    CheckProblem.noContact => setupProblemShortNoContact,
    CheckProblem.noWifi => setupProblemShortNoWifi,
    CheckProblem.notPaired => setupProblemShortNotPaired,
    CheckProblem.otherListening => setupProblemShortOtherListening,
    CheckProblem.alarmNotAllowed => setupProblemShortAlarmNotAllowed,
    CheckProblem.alarmTooQuiet => setupProblemShortAlarmTooQuiet,
    CheckProblem.doNotDisturb => setupProblemShortDoNotDisturb,
    CheckProblem.noAnswer => setupProblemShortNoAnswer,
    CheckProblem.unplugged => setupProblemShortUnplugged,
    CheckProblem.mayClose => setupProblemShortMayClose,
  };

  String problemTitle(NightCheck check) => switch (check.problem!) {
    CheckProblem.microphoneOff => setupProblemTitleMicrophoneOff,
    CheckProblem.microphoneSilent => setupProblemTitleMicrophoneSilent,
    CheckProblem.noContact => setupProblemTitleNoContact,
    CheckProblem.noWifi => troubleNoWifiTitle,
    CheckProblem.notPaired => setupProblemTitleNotPaired,
    CheckProblem.otherListening => setupProblemTitleOtherListening,
    CheckProblem.alarmNotAllowed => setupProblemTitleAlarmNotAllowed,
    CheckProblem.alarmTooQuiet => setupProblemTitleAlarmTooQuiet,
    CheckProblem.doNotDisturb => setupProblemTitleDoNotDisturb,
    CheckProblem.noAnswer => setupProblemTitleNoAnswer(checkName(check.kind)),
    CheckProblem.unplugged => setupProblemTitleUnplugged,
    CheckProblem.cameraOff => setupProblemTitleCameraOff,
    CheckProblem.mayClose => setupProblemTitleMayClose,
  };

  String problemHelp(NightCheck check) => switch (check.problem!) {
    CheckProblem.microphoneOff => setupProblemHelpMicrophoneOff,
    CheckProblem.microphoneSilent => setupProblemHelpMicrophoneSilent,
    CheckProblem.noContact => setupProblemHelpNoContact,
    CheckProblem.noWifi => setupProblemHelpNoWifi,
    CheckProblem.notPaired => setupProblemHelpNotPaired,
    CheckProblem.otherListening => setupProblemHelpOtherListening,
    CheckProblem.alarmNotAllowed => setupProblemHelpAlarmNotAllowed,
    CheckProblem.alarmTooQuiet => setupProblemHelpAlarmTooQuiet,
    CheckProblem.doNotDisturb => setupProblemHelpDoNotDisturb,
    CheckProblem.noAnswer => setupProblemHelpNoAnswer,
    CheckProblem.unplugged => switch (check.batteryPercent) {
      null => setupProblemHelpUnplugged,
      final percent => setupProblemHelpUnpluggedAt(percent),
    },
    CheckProblem.cameraOff => setupProblemHelpCameraOff,
    CheckProblem.mayClose => setupProblemHelpMayClose,
  };

  String startAnyway(CheckProblem problem) => switch (problem) {
    CheckProblem.unplugged => setupStartAnywayUnplugged,
    CheckProblem.cameraOff => setupStartAnywayCameraOff,
    _ => setupStartAnywayAny,
  };

  String removeConsequence(PhoneRole role) => switch (role) {
    PhoneRole.parent => setupRemoveConsequenceParent,
    PhoneRole.nursery => setupRemoveConsequenceNursery,
  };
}
