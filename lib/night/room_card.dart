import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';

import '../nursery/nursery_status.dart';
import '../nursery/nursery_words.dart';
import '../parent/lock_screen.dart';
import '../parent/parent_status.dart';
import '../ui/listening_state.dart';

/// How a card is drawn. The names are what the native side looks for.
enum CardLook {
  listening,
  loud,
  checking,
  lost,

  /// Lost, on the phone beside the sleeping baby: no yellow surface there.
  lostDim,
}

/// What the lock screen says from [after] onwards, unless news arrives first.
typedef CardStage = ({
  Duration after,
  CardLook look,
  String title,
  String detail,
});

/// The lock screen card, with its own future.
///
/// If this side of the app freezes, nobody is left to say that contact was
/// lost. So every card already carries the words for that, and the native side
/// moves on to them by the clock. It never has to work out a state.
class RoomCard {
  const RoomCard({required this.contactAt, required this.stages});

  factory RoomCard.parent(BuildContext context, ParentStatus status) {
    final since = status.sinceContact;
    return RoomCard(
      contactAt: status.lastContact,
      stages: [
        for (final after in _steps([
          if (since != null) ...[
            checkingAfter + _justOver - since,
            status.alarmAfter - since,
          ],
        ]))
          _parentStage(context, status, after),
      ],
    );
  }

  factory RoomCard.nursery(BuildContext context, NurseryStatus status) {
    final now = clock.now();
    final words = NurseryWords.of(context);
    final sound = status.soundAt, parent = status.parentAt;
    return RoomCard(
      contactAt: parent,
      stages: [
        for (final after in _steps([
          for (final at in [?sound, ?parent]) ...[
            at.add(checkingAfter + _justOver).difference(now),
            at.add(NurseryStatus.lostAfter).difference(now),
          ],
        ]))
          _nurseryStage(words, status, now, after),
      ],
    );
  }

  /// When the other phone was last heard. The system shows how long ago that
  /// is, and keeps counting even if the whole app is frozen.
  final DateTime? contactAt;

  /// In order of time. The first one holds from now.
  final List<CardStage> stages;

  static const _justOver = Duration(milliseconds: 1);

  static List<Duration> _steps(List<Duration> changes) => {
    Duration.zero,
    ...changes.where((after) => after > Duration.zero).toList()..sort(),
  }.toList();

  static CardStage _parentStage(
    BuildContext context,
    ParentStatus status,
    Duration after,
  ) {
    final (:state, :title, :detail) = lockScreenWords(
      context,
      status.olderBy(after),
    );
    return (
      after: after,
      look: switch (state) {
        ListeningState.listening => CardLook.listening,
        ListeningState.loud => CardLook.loud,
        ListeningState.checking => CardLook.checking,
        ListeningState.notListening => CardLook.lost,
      },
      title: title,
      detail: detail,
    );
  }

  static CardStage _nurseryStage(
    NurseryWords words,
    NurseryStatus status,
    DateTime now,
    Duration after,
  ) {
    final health = status.healthAt(now.add(after));
    final (:title, :body) = words.notification(status, health);
    return (
      after: after,
      look: switch (health) {
        NurseryHealth.listening => CardLook.listening,
        NurseryHealth.checking => CardLook.checking,
        NurseryHealth.noContact ||
        NurseryHealth.microphoneStopped => CardLook.lostDim,
      },
      title: title,
      detail: body,
    );
  }

  /// Whether [other] says the same, apart from how long each stage has left.
  bool saysTheSameAs(RoomCard other) =>
      contactAt == other.contactAt &&
      stages.length == other.stages.length &&
      stages.indexed.every((entry) {
        final (i, stage) = entry;
        final theirs = other.stages[i];
        return stage.look == theirs.look &&
            stage.title == theirs.title &&
            stage.detail == theirs.detail;
      });

  Map<String, Object?> toMap() => {
    'contactAt': contactAt?.millisecondsSinceEpoch,
    'stages': [
      for (final stage in stages)
        {
          'after': stage.after.inMilliseconds,
          'look': stage.look.name,
          'title': stage.title,
          'detail': stage.detail,
        },
    ],
  };
}
