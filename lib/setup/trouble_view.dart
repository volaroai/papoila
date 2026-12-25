import 'package:material_ui/material_ui.dart';

import '../trouble.dart';
import '../ui/buttons.dart';
import '../ui/theme.dart';
import 'model.dart';
import 'services.dart';
import 'strings.dart';
import 'widgets.dart';

/// Opens the system's Wi-Fi settings. Nothing where an app may not do that.
class WifiButton extends StatelessWidget {
  const WifiButton({
    super.key,
    required this.desk,
    this.look = ButtonLook.main,
  });

  final WifiDesk desk;
  final ButtonLook look;

  @override
  Widget build(BuildContext context) => switch (desk.openWifi) {
    null => const SizedBox.shrink(),
    final open => AppButton(
      label: context.strings.troubleOpenWifi,
      icon: Icons.wifi_rounded,
      look: look,
      height: 72,
      onPressed: () => orSaySo(context, open),
    ),
  };
}

/// Runs something that leads to the system settings, and says how to get there
/// by hand when the phone doesn't open them.
Future<void> orSaySo(BuildContext context, Future<void> Function() open) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = context.strings.setupSettingsFailed;
  try {
    await open();
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(failed)));
  }
}

/// The way out where there is no Wi-Fi to join.
class HotspotCard extends StatelessWidget {
  const HotspotCard({super.key, required this.role});

  /// Which phone this is. The parent's own phone always makes the hotspot, so
  /// that the nursery phone needs no mobile data.
  final PhoneRole role;

  @override
  Widget build(BuildContext context) => SoftCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(
          context.strings.troubleHotspotTitle,
          style: dayTheme.textTheme.titleSmall,
        ),
        Text(switch (role) {
          PhoneRole.nursery => context.strings.troubleHotspotNursery,
          PhoneRole.parent => context.strings.troubleHotspotParent,
        }),
      ],
    ),
  );
}

/// A whole screen for something that stopped the person: what is wrong, the
/// one thing to do about it, and a button that does it where there is one.
class TroubleView extends StatelessWidget {
  const TroubleView({
    super.key,
    required this.desk,
    required this.trouble,
    required this.role,
    required this.onRetry,
    this.forCode = false,
  });

  final CodeDesk desk;
  final Trouble trouble;
  final PhoneRole role;
  final VoidCallback onRetry;

  /// In place of a pairing code, which comes by itself once there is Wi-Fi.
  /// Otherwise in place of a night that should have started.
  final bool forCode;

  @override
  Widget build(BuildContext context) {
    final text = context.strings;
    final noWifi = trouble == Trouble.noWifi;
    final canOpen = noWifi && desk.openWifi != null;
    return SetupPage(
      sample: desk.isSample,
      children: [
        Semantics(
          liveRegion: true,
          child: SetupTitle(text.troubleTitle(trouble)),
        ),
        Text(
          text.troubleHelp(trouble, forCode: forCode),
          style: dayTheme.textTheme.titleMedium,
        ),
        if (noWifi) HotspotCard(role: role),
        const Spacer(),
        // Nobody may walk away from this thinking that the night has begun.
        if (!forCode)
          Text(
            text.troubleNotListening,
            textAlign: TextAlign.center,
            style: dayTheme.textTheme.titleSmall,
          ),
        if (canOpen) WifiButton(desk: desk),
        AppButton(
          label: text.setupTryAgain,
          onPressed: onRetry,
          look: canOpen ? ButtonLook.outlined : ButtonLook.main,
          height: canOpen ? 60 : 72,
        ),
      ],
    );
  }
}
