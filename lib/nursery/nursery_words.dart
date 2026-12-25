import 'package:material_ui/material_ui.dart';

import '../l10n/app_text.dart';
import 'nursery_status.dart';

/// Chooses what the nursery phone says about a status.
class NurseryWords {
  const NurseryWords(this.text, this.time);

  factory NurseryWords.of(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    final hour24 = MediaQuery.alwaysUse24HourFormatOf(context);
    return NurseryWords(
      AppText.of(context),
      (at) => material.formatTimeOfDay(
        TimeOfDay.fromDateTime(at),
        alwaysUse24HourFormat: hour24,
      ),
    );
  }

  final AppText text;
  final String Function(DateTime at) time;

  String title(NurseryHealth health) => switch (health) {
    NurseryHealth.listening => text.stateListening,
    NurseryHealth.checking => text.stateChecking,
    NurseryHealth.noContact => text.nurseryNoContact,
    NurseryHealth.microphoneStopped => text.stateNotListening,
  };

  String detail(NurseryStatus status, NurseryHealth health) {
    return switch (health) {
      NurseryHealth.listening =>
        status.phones > 1
            ? text.nurseryPhonesConnected(status.phones)
            : text.nurseryConnected,
      NurseryHealth.checking => text.nurseryChecking,
      NurseryHealth.noContact when status.offline => text.nurseryOffline,
      NurseryHealth.noContact => switch (status.parentAt) {
        null when status.ownNetwork => text.nurseryNeverAnsweredOwn,
        null => text.nurseryNeverAnswered,
        final at when status.ownNetwork => text.nurseryStoppedAnsweringOwn(
          time(at),
        ),
        final at => text.nurseryStoppedAnswering(time(at)),
      },
      NurseryHealth.microphoneStopped => text.nurseryMicrophoneStopped,
    };
  }

  /// What the person leaving the room has to know about this screen.
  String leaving(NurseryStatus status) => switch (status.device) {
    NurseryDevice.iphone =>
      status.camera == NurseryCamera.off
          ? text.nurseryLeaveOpen
          : text.nurseryLeaveOpenCamera,
    NurseryDevice.android =>
      status.screenIsLight
          ? text.nurseryScreenIsLight
          : text.nurseryScreenMayGoOff,
  };

  String lightSource(LightSource source) => switch (source) {
    LightSource.redScreen => text.nurseryLightRed,
    LightSource.warmScreen => text.nurseryLightWarm,
    LightSource.whiteScreen => text.nurseryLightWhite,
    LightSource.flash => text.nurseryLightFlash,
  };

  /// Rounds down: a battery that outlives the promise harms nobody.
  String battery(Unplugged unplugged) {
    final since = time(unplugged.since);
    return switch (unplugged.timeLeft?.inMinutes) {
      null => text.nurseryBatteryAt(since, unplugged.batteryPercent),
      < 10 => text.nurseryBatteryAlmostEmpty(since),
      final minutes && < 60 => text.nurseryBatteryMinutes(
        since,
        minutes ~/ 10 * 10,
      ),
      final minutes => text.nurseryBatteryHours(since, minutes ~/ 60),
    };
  }

  /// Claims sound still works only while that is known to be true.
  String cameraStopped(NurseryStatus status, NurseryHealth health) =>
      health == NurseryHealth.listening
      ? text.nurseryHeardNotSeen
      : text.nurseryNotSeen;

  /// The Android notification, which is all there is to see with the screen
  /// locked. Kotlin shows these words. It never has to work out the state.
  ({String title, String body}) notification(
    NurseryStatus status,
    NurseryHealth health,
  ) {
    if (health != NurseryHealth.listening) {
      return (title: title(health), body: detail(status, health));
    }
    if (status.unplugged case final unplugged?) {
      return (title: text.nurseryPlugIn, body: battery(unplugged));
    }
    if (status.camera == NurseryCamera.stopped) {
      return (
        title: text.nurseryCameraStopped,
        body: cameraStopped(status, health),
      );
    }
    return (
      title: status.camera == NurseryCamera.on
          ? text.nurseryMicrophoneAndCameraOn
          : text.nurseryMicrophoneOn,
      body: '${detail(status, health)}. ${leaving(status)}',
    );
  }
}
