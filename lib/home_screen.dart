import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'host.dart';
import 'l10n/app_text.dart';
import 'language.dart';
import 'new_version.dart';
import 'setup/model.dart';
import 'setup/widgets.dart';
import 'tools/test_plan.dart';
import 'tour/tour_button.dart';
import 'ui/buttons.dart';
import 'ui/format.dart';
import 'ui/theme.dart';

/// Where a phone that is already paired opens.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.role,
    required this.plan,
    required this.language,
    required this.onStart,
    required this.onPhones,
    required this.onChangeRole,
    required this.onTour,
    required this.onTools,
    this.newVersions,
    this.mayLook,
  });

  final PhoneRole role;
  final ValueListenable<TestPlan> plan;
  final Language language;
  final VoidCallback onStart;
  final VoidCallback onPhones;
  final VoidCallback onChangeRole;
  final VoidCallback onTour;
  final VoidCallback onTools;

  /// Null in a copy that a store updates.
  final NewVersions? newVersions;
  final bool Function()? mayLook;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final nursery = role == PhoneRole.nursery;
    return SetupPage(
      sample: false,
      children: [
        SetupTitle(nursery ? text.homeTitleNursery : text.homeTitleParent),
        if (newVersions case final versions?)
          NewVersionCard(versions: versions, mayLook: mayLook ?? () => true),
        const Spacer(),
        AppButton(
          label: nursery ? text.homeStartNursery : text.homeStartParent,
          look: ButtonLook.main,
          height: 88,
          onPressed: onStart,
        ),
        AppButton(
          label: text.homePairedPhones,
          look: ButtonLook.outlined,
          onPressed: onPhones,
        ),
        AppButton(
          label: text.homeChangeRole,
          look: ButtonLook.outlined,
          onPressed: onChangeRole,
        ),
        TourButton(onPressed: onTour),
        AppFooter(
          language: language,
          plan: plan,
          onTools: onTools,
          onNewVersions: newVersions?.reconsider,
        ),
      ],
    );
  }
}

/// What does not belong to tonight: the language, the test tools, and the
/// reminder that this is not finished.
class AppFooter extends StatelessWidget {
  const AppFooter({
    super.key,
    required this.language,
    required this.plan,
    required this.onTools,
    this.onNewVersions,
  });

  final Language language;
  final ValueListenable<TestPlan> plan;
  final VoidCallback onTools;

  /// Asks again whether to look for new versions.
  final VoidCallback? onNewVersions;

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    final style = TextButton.styleFrom(
      foregroundColor: AppColors.dayInk,
      minimumSize: const Size(48, 48),
    );
    return Column(
      spacing: 4,
      children: [
        ValueListenableBuilder(
          valueListenable: plan,
          builder: (context, plan, _) {
            final after = formatDuration(text, plan.after);
            return Column(
              children: [
                if (plan.fault == Fault.kill)
                  Text(
                    text.toolsPlannedKill(after),
                    textAlign: TextAlign.center,
                  ),
                if (plan.fault == Fault.freeze)
                  Text(
                    text.toolsPlannedFreeze(after),
                    textAlign: TextAlign.center,
                  ),
                if (plan.quick)
                  Text(text.toolsPlannedQuick, textAlign: TextAlign.center),
              ],
            );
          },
        ),
        Text(
          text.homeNotReady,
          textAlign: TextAlign.center,
          style: dayTheme.textTheme.bodySmall,
        ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            TextButton.icon(
              style: style,
              icon: const Icon(Icons.language_rounded),
              label: Text(text.languageTitle),
              onPressed: () => _chooseLanguage(context),
            ),
            if (onNewVersions case final onNewVersions?)
              TextButton(
                style: style,
                onPressed: onNewVersions,
                child: Text(text.versionTitle),
              ),
            TextButton(
              style: style,
              onPressed: onTools,
              child: Text(text.homeTestTools),
            ),
            TextButton(
              style: style,
              onPressed: () => _showLicences(context),
              child: Text(text.licencesTitle),
            ),
          ],
        ),
      ],
    );
  }

  void _showLicences(BuildContext context) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => Theme(
          data: dayTheme,
          child: LicensePage(
            applicationName: AppText.of(context).appName,
            applicationLegalese: AppText.of(context).licencesNotice,
          ),
        ),
      ),
    ),
  );

  Future<void> _chooseLanguage(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => Theme(
      data: dayTheme,
      child: SimpleDialog(
        title: Text(AppText.of(context).languageTitle),
        children: [
          for (final (code, name) in [
            (null, AppText.of(context).languagePhone),
            for (final MapEntry(:key, :value) in Language.names.entries)
              (key, value),
          ])
            ListTile(
              title: Text(name),
              selected: language.value?.languageCode == code,
              trailing: language.value?.languageCode == code
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () {
                Navigator.of(context).pop();
                language.choose(code);
              },
            ),
        ],
      ),
    ),
  );
}
