import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:night_test/ui/buttons.dart';
import 'package:night_test/ui/listening_circle.dart';
import 'package:night_test/ui/listening_state.dart';
import 'package:night_test/ui/phone_page.dart';
import 'package:night_test/ui/theme.dart';

import '../support/screens.dart';

void main() {
  setUpAll(loadFonts);

  test('only recent contact counts as listening', () {
    ListeningState after(int? seconds, {bool loud = false}) => listeningState(
      sinceContact: seconds == null ? null : Duration(seconds: seconds),
      alarmAfter: const Duration(seconds: 45),
      loud: loud,
    );
    expect(after(null), ListeningState.notListening);
    expect(after(0), ListeningState.listening);
    expect(after(10), ListeningState.listening);
    expect(after(11), ListeningState.checking);
    expect(after(44), ListeningState.checking);
    expect(after(45), ListeningState.notListening);
    // A cry heard before contact was lost says nothing about now.
    expect(after(3, loud: true), ListeningState.loud);
    expect(after(20, loud: true), ListeningState.checking);
    expect(after(60, loud: true), ListeningState.notListening);
  });

  testWidgets('a hold button ignores a tap', (tester) async {
    var held = 0;
    await showScreen(
      tester,
      PhonePage(
        theme: nightTheme,
        children: [HoldButton(label: 'Hold to stop', onHeld: () => held++)],
      ),
    );
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(HoldButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await finger.up();
    await tester.pumpAndSettle();
    expect(held, 0);

    final again = await tester.startGesture(
      tester.getCenter(find.byType(HoldButton)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1300));
    expect(held, 1);
    await again.up();
    await tester.pumpAndSettle();
    expect(held, 1);
  });

  testWidgets('the parts in all three themes', (tester) async {
    Widget part(ThemeData theme) => PhonePage(
      theme: theme,
      children: [
        Builder(
          builder: (context) => Text(
            'Phone in the nursery',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
        ),
        for (final look in ButtonLook.values)
          AppButton(
            label: look.name,
            icon: Icons.notifications_none_rounded,
            look: look,
            onPressed: () {},
          ),
        const AppButton(label: 'unavailable', onPressed: null),
        HoldButton(
          label: 'Hold to stop',
          icon: Icons.stop_rounded,
          onHeld: () {},
        ),
        if (theme == nightTheme) ...[
          const Center(child: ListeningCircle(size: 60)),
          const Center(child: CheckingRing(size: 90, child: Text('Checking'))),
        ],
      ],
    );
    await showScreen(
      tester,
      Row(
        children: [
          for (final theme in [nightTheme, dayTheme, lostContactTheme])
            Expanded(child: part(theme)),
        ],
      ),
      size: const Size(1170, 844),
    );
    await expectPicture('parts');
  });
}
