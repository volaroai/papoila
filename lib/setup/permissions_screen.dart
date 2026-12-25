import 'package:material_ui/material_ui.dart';

import '../ui/buttons.dart';
import 'model.dart';
import 'services.dart';
import 'strings.dart';
import 'trouble_view.dart';
import 'widgets.dart';

/// Asks for one thing at a time, each with its reason in view.
class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({
    super.key,
    required this.services,
    required this.role,
    required this.onDone,
  });

  final SetupServices services;
  final PhoneRole role;
  final VoidCallback onDone;

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen> {
  // The answer can change in the system settings while we are away.
  late final AppLifecycleListener _lifecycle;
  List<PermissionNeed>? _needs;
  final _skipped = <PhonePermission>{};
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _refresh();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final needs = await widget.services.permissions(widget.role);
      if (!mounted) return;
      setState(() {
        _needs = needs;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _request(PhonePermission permission) async {
    setState(() => _busy = true);
    try {
      await orSaySo(
        context,
        () => widget.services.requestPermission(permission),
      );
      await _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final needs = _needs;
    final next = needs
        ?.where((need) => !need.granted && !_skipped.contains(need.permission))
        .firstOrNull;
    final ready = needs != null && next == null;
    return SetupPage(
      sample: widget.services.isSample,
      children: [
        SetupTitle(
          ready
              ? context.strings.permissionsReady(widget.role)
              : context.strings.permissionsTitle(widget.role),
        ),
        for (final need in needs ?? const <PermissionNeed>[])
          _NeedCard(need: need),
        const Spacer(),
        if (_failed)
          Text(
            context.strings.setupPermissionsUnread,
            textAlign: TextAlign.center,
          ),
        if (needs == null && _failed)
          AppButton(
            label: context.strings.setupTryAgain,
            onPressed: _refresh,
            look: ButtonLook.main,
            height: 72,
          )
        else if (next != null) ...[
          AppButton(
            label: next.answer == PermissionAnswer.refused
                ? context.strings.setupOpenSettings
                : context.strings.permissionAllow(next.permission),
            onPressed: _busy ? null : () => _request(next.permission),
            look: ButtonLook.main,
            height: 72,
          ),
          if (!next.required)
            AppButton(
              label: next.permission == PhonePermission.camera
                  ? context.strings.setupSkipCamera
                  : context.strings.setupSkipThis,
              look: ButtonLook.outlined,
              onPressed: _busy
                  ? null
                  : () => setState(() => _skipped.add(next.permission)),
            ),
        ] else if (ready)
          AppButton(
            label: context.strings.setupContinueLabel,
            onPressed: widget.onDone,
            look: ButtonLook.main,
            height: 72,
          ),
      ],
    );
  }
}

class _NeedCard extends StatelessWidget {
  const _NeedCard({required this.need});

  final PermissionNeed need;

  @override
  Widget build(BuildContext context) => SoftCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StateRow(
          state: switch (need.answer) {
            PermissionAnswer.granted => MarkState.good,
            PermissionAnswer.refused => MarkState.problem,
            PermissionAnswer.notAsked => MarkState.waiting,
          },
          name: context.strings.permissionName(need.permission),
          detail: need.granted
              ? context.strings.setupAllowed
              : context.strings.setupNotAllowed,
        ),
        Text(
          need.answer == PermissionAnswer.refused
              ? context.strings.permissionRefused(need.permission)
              : context.strings.permissionReason(need.permission),
        ),
      ],
    ),
  );
}
