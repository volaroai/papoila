import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:night_test/night/until_lost.dart';
import 'package:night_test/parent/parent_status.dart';

void main() {
  testWidgets('a page over the night leaves when contact is lost', (
    tester,
  ) async {
    final status = ValueNotifier(
      ParentStatus(at: clock.now(), sinceContact: Duration.zero),
    );
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(navigatorKey: navigator, home: const Text('night')),
    );
    void open(Widget page) =>
        navigator.currentState!.push(MaterialPageRoute(builder: (_) => page));
    open(UntilLost(status: status, child: const Text('phones')));
    await tester.pumpAndSettle();
    open(const Text('code'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 30));
    expect(find.text('code'), findsOne, reason: 'still only checking');
    // Nothing changes the status here: whatever feeds it may be frozen.
    await tester.pump(const Duration(seconds: 16));
    await tester.pumpAndSettle();
    expect(find.text('night'), findsOne);
    expect(find.text('code'), findsNothing);
  });
}
