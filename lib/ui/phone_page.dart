import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A full-screen page in one of the app's three themes.
///
/// [children] fill the height, so one of them can be [Expanded]. If they don't
/// fit, because the phone is small or its text is large, the page scrolls.
class PhonePage extends StatelessWidget {
  const PhonePage({
    super.key,
    required this.theme,
    required this.children,
    this.spacing = 20,
    this.behind,
  });

  final ThemeData theme;
  final List<Widget> children;
  final double spacing;

  /// Drawn edge to edge behind the content.
  final Widget? behind;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final padding = EdgeInsets.fromLTRB(
      math.max(insets.left, 20),
      insets.top + 12,
      math.max(insets.right, 20),
      math.max(insets.bottom + 10, 20),
    );
    return Theme(
      data: theme,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: theme.appBarTheme.systemOverlayStyle!,
        child: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              ?behind,
              // The type is already large. Beyond this, words break apart.
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.4,
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    child: Center(
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 520,
                          minHeight: constraints.maxHeight,
                        ),
                        child: IntrinsicHeight(
                          child: Padding(
                            padding: padding,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: spacing,
                              children: children,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
