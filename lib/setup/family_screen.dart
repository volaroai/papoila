import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ui/buttons.dart';
import '../ui/theme.dart';
import 'model.dart';
import 'services.dart';
import 'strings.dart';
import 'trouble_view.dart';
import 'widgets.dart';

/// Every phone with access. A phone leaves this list only when its access is
/// really gone.
class FamilyScreen extends StatefulWidget {
  const FamilyScreen({
    super.key,
    required this.desk,
    required this.onAdd,
    this.onPairAgain,
    this.now = DateTime.now,
  });

  final FamilyDesk desk;
  final VoidCallback onAdd;

  /// For a parent phone whose nursery phone is new, or has forgotten it. Null
  /// leaves that out.
  final VoidCallback? onPairAgain;
  final DateTime Function() now;

  @override
  State<FamilyScreen> createState() => _FamilyScreenState();
}

class _FamilyScreenState extends State<FamilyScreen> {
  FamilyNews? _news;
  bool _failed = false;
  final _removing = <String>{};
  final _removeFailed = <String>{};
  StreamSubscription<FamilyNews>? _changes;

  @override
  void initState() {
    super.initState();
    _changes = widget.desk.watchPhones().listen(
      (news) => setState(() {
        _news = news;
        _failed = false;
      }),
      onError: (_) => setState(() => _failed = true),
    );
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

  Future<void> _remove(FamilyPhone phone) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => Theme(
        data: dayTheme,
        child: _RemoveDialog(phone: phone),
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _removing.add(phone.id);
      _removeFailed.remove(phone.id);
    });
    try {
      await widget.desk.removePhone(phone.id);
    } catch (_) {
      _removeFailed.add(phone.id);
    } finally {
      _removing.remove(phone.id);
      if (mounted) setState(() {});
    }
  }

  Future<void> _edit(FamilyPhone phone) async {
    final edit = await showDialog<_Edit>(
      context: context,
      builder: (context) => Theme(
        data: dayTheme,
        child: _EditDialog(phone: phone),
      ),
    );
    if (!mounted) return;
    switch (edit) {
      case null:
        return;
      case _Remove():
        await _remove(phone);
      case _Rename(:final name):
        final failed = context.strings.setupNotSaved;
        final messenger = ScaffoldMessenger.of(context);
        try {
          await widget.desk.renamePhone(phone.id, name);
        } catch (_) {
          messenger.showSnackBar(SnackBar(content: Text(failed)));
        }
    }
  }

  Future<void> _setOutside(OutsideState now) async {
    final change = await showDialog<_Outside>(
      context: context,
      builder: (context) => Theme(
        data: dayTheme,
        child: _OutsideDialog(isOn: now != OutsideState.off),
      ),
    );
    if (change == null || !mounted) return;
    final text = context.strings;
    final messenger = ScaffoldMessenger.of(context);
    String? problem;
    try {
      final taken = await widget.desk.setOutside(change.link);
      if (!taken) problem = text.setupOutsideNotALink;
    } catch (_) {
      problem = text.setupNotSaved;
    }
    if (problem != null) {
      messenger.showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  String _status(FamilyPhone phone) {
    if (_removing.contains(phone.id)) {
      return context.strings.setupFamilyRemoving;
    }
    if (_removeFailed.contains(phone.id)) {
      return context.strings.setupFamilyRemoveFailed;
    }
    if (phone.role == PhoneRole.nursery &&
        !phone.isThisPhone &&
        (phone.connected || phone.lastUsed == null)) {
      if (!phone.connected) return context.strings.setupFamilyNoContact;
      return switch (phone.batteryPercent) {
        null => context.strings.setupFamilyConnected,
        final percent when phone.charging =>
          context.strings.setupFamilyCharging(percent),
        final percent => context.strings.setupFamilyOnBattery(percent),
      };
    }
    if (phone.isThisPhone) {
      return phone.connected
          ? context.strings.setupFamilyThisPhoneListening
          : context.strings.setupFamilyThisPhone;
    }
    if (phone.connected) return context.strings.setupFamilyListening;
    final used = phone.lastUsed;
    if (used == null) return context.strings.setupFamilyNeverUsed;
    final now = widget.now();
    // UTC dates, so a change to summer time cannot shift the count.
    final days = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(used.year, used.month, used.day)).inDays;
    return switch (days) {
      0 => context.strings.setupFamilyUsedToday,
      1 => context.strings.setupFamilyUsedYesterday,
      _ => context.strings.setupFamilyUsedOn(
        MaterialLocalizations.of(context).formatMediumDate(used),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final text = context.strings;
    final phones = _news?.phones ?? const <FamilyPhone>[];
    final answer = _news?.answer ?? NurseryAnswer.waiting;
    final given = answer == NurseryAnswer.given;
    Iterable<Widget> cards(PhoneRole role) => phones
        .where((phone) => phone.role == role)
        .map(
          (phone) => _PhoneCard(
            phone: phone,
            status: _status(phone),
            onEdit:
                phone.role == PhoneRole.parent &&
                    given &&
                    !_removing.contains(phone.id)
                ? () => _edit(phone)
                : null,
            onRemove:
                phone.role == PhoneRole.nursery &&
                    !phone.isThisPhone &&
                    !_removing.contains(phone.id)
                ? () => _remove(phone)
                : null,
          ),
        );
    return SetupPage(
      sample: widget.desk.isSample,
      children: [
        SetupTitle(text.setupFamilyTitle),
        if (!_failed)
          Semantics(
            liveRegion: true,
            child: Text(
              widget.desk.isSample
                  ? text.setupFamilyIntroSample
                  : switch (answer) {
                      NurseryAnswer.waiting => text.setupFamilyAsking,
                      NurseryAnswer.given => text.setupFamilyIntroReal,
                      NurseryAnswer.none => text.setupFamilyNoAnswer,
                      NurseryAnswer.noWifi => text.setupFamilyNoWifi,
                      NurseryAnswer.notPaired => text.setupFamilyForgotten,
                    },
              style: dayTheme.textTheme.bodyLarge,
            ),
          )
        else
          Text(text.setupFamilyFailed, style: dayTheme.textTheme.titleSmall),
        // An empty Column with spacing measures itself as less than nothing.
        if (phones.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              ...cards(PhoneRole.parent),
              if (phones.any((phone) => phone.role == PhoneRole.nursery))
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Semantics(
                    header: true,
                    child: Text(
                      text.setupFamilyNursery,
                      style: dayTheme.textTheme.titleLarge,
                    ),
                  ),
                ),
              ...cards(PhoneRole.nursery),
              // The nursery phone keeps this, so only it can say.
              if (_news?.outside case final outside?
                  when given &&
                      phones.any((phone) => phone.role == PhoneRole.parent))
                _OutsideCard(state: outside, onTap: () => _setOutside(outside)),
            ],
          ),
        const Spacer(),
        if (answer == NurseryAnswer.noWifi) WifiButton(desk: widget.desk),
        if (widget.onPairAgain case final again?
            when answer == NurseryAnswer.none ||
                answer == NurseryAnswer.notPaired)
          AppButton(
            label: text.setupPairAgain,
            icon: Icons.qr_code_scanner_rounded,
            onPressed: again,
            look: answer == NurseryAnswer.notPaired
                ? ButtonLook.main
                : ButtonLook.outlined,
            height: 72,
          ),
        if (answer != NurseryAnswer.notPaired && answer != NurseryAnswer.noWifi)
          AppButton(
            label: text.setupPairAnother,
            icon: Icons.add_rounded,
            // Only the nursery phone can make a code that works.
            onPressed: given ? widget.onAdd : null,
            look: ButtonLook.main,
            height: 72,
          ),
      ],
    );
  }
}

class _PhoneCard extends StatelessWidget {
  const _PhoneCard({
    required this.phone,
    required this.status,
    required this.onEdit,
    required this.onRemove,
  });

  final FamilyPhone phone;
  final String status;

  /// Makes the whole card a button.
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    // Large text leaves no room beside the name.
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final listening = phone.role == PhoneRole.parent && phone.connected;
    final about = Row(
      spacing: 16,
      children: [
        Icon(
          phone.role == PhoneRole.nursery
              ? Icons.videocam_outlined
              : listening
              ? Icons.hearing_rounded
              : Icons.smartphone_rounded,
          size: 30,
          color: AppColors.dayInk,
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(phone.name, style: dayTheme.textTheme.titleSmall),
              Text(
                status,
                style: dayTheme.textTheme.bodyMedium!.copyWith(
                  fontWeight: listening ? FontWeight.w700 : null,
                ),
              ),
            ],
          ),
        ),
        if (onEdit != null)
          const Icon(Icons.edit_outlined, size: 24, color: AppColors.dayInk),
      ],
    );
    final remove = onRemove == null
        ? null
        : OutlinedButton(
            onPressed: onRemove,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.dayInk,
              side: const BorderSide(color: AppColors.dayInk, width: 2),
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              textStyle: dayTheme.textTheme.titleSmall,
            ),
            child: Text(
              context.strings.setupRemove,
              semanticsLabel: context.strings.setupRemoveLabel(phone.name),
            ),
          );
    return SoftCard(
      onTap: onEdit,
      child: largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [about, ?remove],
            )
          : Row(
              spacing: 12,
              children: [
                Expanded(child: about),
                ?remove,
              ],
            ),
    );
  }
}

class _OutsideCard extends StatelessWidget {
  const _OutsideCard({required this.state, required this.onTap});

  final OutsideState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = context.strings;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SoftCard(
        onTap: onTap,
        child: Row(
          spacing: 16,
          children: [
            Icon(
              state == OutsideState.ready
                  ? Icons.public_rounded
                  : Icons.public_off_rounded,
              size: 30,
              color: AppColors.dayInk,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text.setupOutside, style: dayTheme.textTheme.titleSmall),
                  Text(switch (state) {
                    OutsideState.off => text.setupOutsideOff,
                    OutsideState.asleep => text.setupOutsideAsleep,
                    OutsideState.connecting => text.setupOutsideConnecting,
                    OutsideState.ready => text.setupOutsideReady,
                    OutsideState.wrongCode => text.setupOutsideWrongCode,
                    OutsideState.noServer => text.setupOutsideNoServer,
                  }, style: dayTheme.textTheme.bodyMedium),
                ],
              ),
            ),
            const Icon(Icons.edit_outlined, size: 24, color: AppColors.dayInk),
          ],
        ),
      ),
    );
  }
}

/// What the person chose. No link turns it off.
class _Outside {
  const _Outside(this.link);

  final String? link;
}

class _OutsideDialog extends StatefulWidget {
  const _OutsideDialog({required this.isOn});

  final bool isOn;

  @override
  State<_OutsideDialog> createState() => _OutsideDialogState();
}

class _OutsideDialogState extends State<_OutsideDialog> {
  final _link = TextEditingController();

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _save() {
    final link = _link.text.trim();
    Navigator.of(context).pop(link.isEmpty ? null : _Outside(link));
  }

  @override
  Widget build(BuildContext context) {
    final text = context.strings;
    return AlertDialog(
      backgroundColor: AppColors.dayCard,
      scrollable: true,
      title: Text(text.setupOutside, style: dayTheme.textTheme.titleLarge),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Text(text.setupOutsideHow, style: dayTheme.textTheme.bodyLarge),
          TextField(
            controller: _link,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            style: dayTheme.textTheme.titleMedium,
            decoration: InputDecoration(labelText: text.setupOutsideLink),
          ),
        ],
      ),
      actions: [
        AppButton(
          label: text.setupSave,
          onPressed: _save,
          look: ButtonLook.main,
          height: 72,
        ),
        if (widget.isOn) ...[
          const SizedBox(height: 10),
          AppButton(
            label: text.setupOutsideTurnOff,
            look: ButtonLook.outlined,
            onPressed: () => Navigator.of(context).pop(const _Outside(null)),
          ),
        ],
      ],
    );
  }
}

sealed class _Edit {}

class _Remove extends _Edit {}

class _Rename extends _Edit {
  _Rename(this.name);

  final String name;
}

/// Everything there is to do with one phone: its name, and its access.
class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.phone});

  final FamilyPhone phone;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _name = TextEditingController(text: widget.phone.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    Navigator.of(context)
        .pop(name.isEmpty || name == widget.phone.name ? null : _Rename(name));
  }

  @override
  Widget build(BuildContext context) {
    final text = context.strings;
    return AlertDialog(
      backgroundColor: AppColors.dayCard,
      scrollable: true,
      title: Text(text.setupPhoneName, style: dayTheme.textTheme.titleLarge),
      content: TextField(
        controller: _name,
        maxLength: 30,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _save(),
        style: dayTheme.textTheme.titleMedium,
        decoration: InputDecoration(
          hintText: text.setupPhoneNameHint,
          counterText: '',
          suffixIcon: IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: text.setupPhoneNameClear,
            onPressed: _name.clear,
          ),
        ),
      ),
      actions: [
        AppButton(
          label: text.setupSave,
          onPressed: _save,
          look: ButtonLook.main,
          height: 72,
        ),
        // Leaving is done with the nursery phone's own card.
        if (!widget.phone.isThisPhone) ...[
          const SizedBox(height: 10),
          AppButton(
            label: text.setupRemovePhone,
            look: ButtonLook.outlined,
            onPressed: () => Navigator.of(context).pop(_Remove()),
          ),
        ],
      ],
    );
  }
}

class _RemoveDialog extends StatelessWidget {
  const _RemoveDialog({required this.phone});

  final FamilyPhone phone;

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: AppColors.dayCard,
    scrollable: true,
    title: Text(
      context.strings.setupRemoveQuestion(phone.name),
      style: dayTheme.textTheme.headlineSmall,
    ),
    content: Text(
      context.strings.removeConsequence(phone.role),
      style: dayTheme.textTheme.bodyLarge,
    ),
    actions: [
      AppButton(
        label: context.strings.setupRemove,
        onPressed: () => Navigator.of(context).pop(true),
        look: ButtonLook.main,
        height: 72,
      ),
      const SizedBox(height: 10),
      AppButton(
        label: context.strings.setupCancel,
        look: ButtonLook.outlined,
        onPressed: () => Navigator.of(context).pop(false),
      ),
    ],
  );
}
