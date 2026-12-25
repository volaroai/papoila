import 'package:material_ui/material_ui.dart';

import '../ui/phone_page.dart';
import '../ui/theme.dart';
import '../ui/whole_words.dart';
import 'strings.dart';

/// A setup screen that says so while nothing behind it is real.
class SetupPage extends StatelessWidget {
  const SetupPage({
    super.key,
    required this.sample,
    required this.children,
    this.theme,
    this.behind,
  });

  final bool sample;
  final List<Widget> children;

  /// Pink unless given.
  final ThemeData? theme;
  final Widget? behind;

  @override
  Widget build(BuildContext context) => PhonePage(
    theme: theme ?? dayTheme,
    behind: behind,
    children: [if (sample) const SampleBanner(), ...children],
  );
}

class SampleBanner extends StatelessWidget {
  const SampleBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        context.strings.setupSampleBanner,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall!.copyWith(
          color: theme.colorScheme.surface,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class SetupTitle extends StatelessWidget {
  const SetupTitle(this.text, {super.key, this.huge = false});

  final String text;

  /// One idea filling the screen.
  final bool huge;

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    return Semantics(
      header: true,
      child: WholeWords(
        child: Text(
          text,
          style: huge ? styles.displayLarge : styles.headlineLarge,
        ),
      ),
    );
  }
}

/// A filled tick for good, an open ring for not yet or not right. The text
/// beside it always says which, so nothing depends on seeing the mark.
class StateMark extends StatelessWidget {
  const StateMark(this.state, {super.key});

  final MarkState state;

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: state == MarkState.good ? AppColors.dayInk : null,
      border: Border.all(color: AppColors.dayInk, width: 3),
    ),
    child: switch (state) {
      MarkState.good => const Icon(
        Icons.check_rounded,
        size: 20,
        color: AppColors.day,
      ),
      MarkState.problem => const Icon(
        Icons.priority_high_rounded,
        size: 18,
        color: AppColors.dayInk,
      ),
      MarkState.waiting => null,
    },
  );
}

enum MarkState { good, problem, waiting }

/// A mark, a name, and what is known about it.
class StateRow extends StatelessWidget {
  const StateRow({
    super.key,
    required this.state,
    required this.name,
    required this.detail,
  });

  final MarkState state;
  final String name;
  final String detail;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 54),
      child: Row(
        spacing: 14,
        children: [
          StateMark(state),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Text(name, style: Theme.of(context).textTheme.titleSmall),
                Text(detail),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class SoftCard extends StatelessWidget {
  const SoftCard({super.key, required this.child, this.onTap});

  final Widget child;

  /// Makes the whole card a button.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null ? true : null,
    child: Material(
      color: AppColors.dayCard,
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: child,
        ),
      ),
    ),
  );
}
