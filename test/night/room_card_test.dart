import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:night_test/l10n/app_text.dart';
import 'package:night_test/night/room_card.dart';
import 'package:night_test/nursery/nursery_status.dart';
import 'package:night_test/parent/parent_status.dart';

void main() {
  final night = DateTime(2026, 12, 24, 3, 12);

  ParentStatus parent(int? since) => ParentStatus(
    at: night,
    sinceContact: since == null ? null : Duration(seconds: since),
    charging: true,
  );

  Future<BuildContext> context(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppText.localizationsDelegates,
        home: SizedBox(),
      ),
    );
    return tester.element(find.byType(SizedBox).first);
  }

  List<(int, CardLook)> plan(RoomCard card) => [
    for (final stage in card.stages) (stage.after.inMilliseconds, stage.look),
  ];

  testWidgets('every card already knows when to stop saying "Listening"', (
    tester,
  ) async {
    final card = RoomCard.parent(await context(tester), parent(3));
    expect(plan(card), [
      (0, CardLook.listening),
      (7001, CardLook.checking),
      (42000, CardLook.lost),
    ]);
    expect(card.stages.last.title, 'Not listening');
    expect(card.stages.last.detail, contains('3:11'));
    expect(card.contactAt, night.subtract(const Duration(seconds: 3)));
  });

  testWidgets('an old or missing contact is never "Listening"', (tester) async {
    final here = await context(tester);
    expect(plan(RoomCard.parent(here, parent(20))), [
      (0, CardLook.checking),
      (25000, CardLook.lost),
    ]);
    expect(plan(RoomCard.parent(here, parent(300))), [(0, CardLook.lost)]);
    expect(plan(RoomCard.parent(here, parent(null))), [(0, CardLook.lost)]);
  });

  testWidgets('the same news is sent once, new contact again', (tester) async {
    final here = await context(tester);
    final card = RoomCard.parent(here, parent(3));
    final later = parent(3).olderBy(const Duration(seconds: 2));
    expect(RoomCard.parent(here, later).saysTheSameAs(card), isTrue);
    expect(RoomCard.parent(here, parent(0)).saysTheSameAs(card), isFalse);
  });

  testWidgets('the nursery phone goes through the same, without yellow', (
    tester,
  ) async {
    final here = await context(tester);
    final now = DateTime.now();
    final card = RoomCard.nursery(
      here,
      NurseryStatus(
        device: NurseryDevice.android,
        soundAt: now,
        parentAt: now.subtract(const Duration(seconds: 4)),
      ),
    );
    expect(card.stages.first.look, CardLook.listening);
    expect(card.stages.last.look, CardLook.lostDim);
    expect(card.stages.map((s) => s.look), isNot(contains(CardLook.lost)));
    final checking = card.stages.firstWhere((s) => s.look == CardLook.checking);
    expect(checking.after.inMilliseconds, closeTo(6000, 200));
  });
}
