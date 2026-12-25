import '../l10n/app_text.dart';
import '../light.dart';

String lightProblemText(AppText text, LightProblem problem) =>
    switch (problem) {
      LightProblem.tooWarm => text.lightTooWarm,
      LightProblem.lowBattery => text.lightLowBattery,
      LightProblem.failed => text.lightFailed,
    };
