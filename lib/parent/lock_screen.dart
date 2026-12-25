import 'package:material_ui/material_ui.dart';

import '../l10n/app_text.dart';
import '../ui/format.dart';
import '../ui/listening_circle.dart';
import '../ui/listening_state.dart';
import '../ui/theme.dart';
import 'parent_status.dart';

/// The words for the parent's lock screen.
///
/// Android and iOS draw the lock screen themselves, so the native side takes
/// these for its notification or Live Activity. They stay true while nothing
/// updates them: times of day, never "3 seconds ago".
({ListeningState state, String title, String detail}) lockScreenWords(
  BuildContext context,
  ParentStatus status,
) {
  final text = AppText.of(context);
  final since = switch (status.lastContact) {
    final time? => formatTime(context, time),
    null => null,
  };
  final crying = status.cryingSince != null;
  return (
    state: status.state,
    title: switch (status.state) {
      ListeningState.listening => text.stateListening,
      ListeningState.loud => text.stateLoud,
      ListeningState.checking => text.stateChecking,
      ListeningState.notListening => text.stateNotListening,
    },
    detail: switch (status.state) {
      ListeningState.listening when crying => text.parentSoundsLikeCrying,
      ListeningState.listening => switch (status.charging) {
        true => text.parentLockQuietCharging,
        false => text.parentLockQuietUnplugged,
        null => text.parentRoomQuiet,
      },
      ListeningState.loud => [
        if (crying) '${text.parentSoundsLikeCrying}.',
        text.parentLockLoudSince(formatTime(context, status.loudSince!)),
      ].join(' '),
      ListeningState.checking => text.parentLockChecking(since!),
      ListeningState.notListening =>
        since == null ? text.parentLockLostNever : text.parentLockLost(since),
    },
  );
}

/// How the lock screen card should look, for the native versions to match.
///
/// It has no Stop. In the app that takes a long hold, and one touch on a locked
/// phone in a dark bedroom must not end the night.
class LockScreenCard extends StatelessWidget {
  const LockScreenCard({super.key, required this.status});

  final ParentStatus status;

  @override
  Widget build(BuildContext context) {
    final words = lockScreenWords(context, status);
    final lost = words.state == ListeningState.notListening;
    final theme = lost ? lostContactTheme : nightTheme;
    return Theme(
      data: theme,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Row(
          spacing: 20,
          children: [
            SizedBox(
              width: 62,
              child: Center(
                child: switch (words.state) {
                  ListeningState.listening => const ListeningCircle(size: 52),
                  ListeningState.loud => const ListeningCircle(
                    size: 52,
                    color: AppColors.loud,
                  ),
                  ListeningState.checking => const CheckingRing(
                    size: 58,
                    child: SizedBox(),
                  ),
                  // No circle of any kind once nobody is listening.
                  ListeningState.notListening => Icon(
                    Icons.hearing_disabled_rounded,
                    size: 46,
                    color: theme.colorScheme.onSurface,
                  ),
                },
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    words.title,
                    style: theme.textTheme.headlineSmall!.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    words.detail,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
