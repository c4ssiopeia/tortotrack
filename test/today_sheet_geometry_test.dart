// Pins the category sheet geometry the design review checks against
// docs/v0.6/mockup/TodayAdd*.dc.html: same 22 px top padding above the title
// in the add and the edit sheet, and the mockup scrim rgba(20, 18, 16, 0.55).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'golden_fonts.dart';
import 'today_test_utils.dart';

void main() {
  setUpAll(loadAppFonts);

  for (final b in Brightness.values) {
    testWidgets('sheet title padding and scrim ($b)', (tester) async {
      final db = newTestDb();
      await seedMockup(db);
      phoneView(tester);
      await tester.pumpWidget(todayApp(db, brightness: b));
      await tester.pumpAndSettle();

      double titleOffset(String title) =>
          tester.getTopLeft(find.text(title)).dy -
          tester.getTopLeft(find.byType(BottomSheet)).dy;

      await tester.tap(find.text('Add category'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sugary drinks'));
      await tester.pumpAndSettle();
      expect(titleOffset('New category'), 22);
      final barrier =
          tester.widgetList<ModalBarrier>(find.byType(ModalBarrier)).last;
      // 0x8C = 140 / 255 = 0.549, the closest 8-bit alpha to 0.55.
      expect(barrier.color, const Color(0x8C141210));

      Navigator.of(tester.element(find.text('New category'))).pop();
      await tester.pumpAndSettle();
      final oil = (await db.getActiveCategories()).first;
      await tester.tap(find.byKey(Key('tallyEdit-${oil.id}')));
      await tester.pumpAndSettle();
      expect(titleOffset('Edit category'), 22);

      // Archive link: 16 px below the Save row.
      final saveBottom =
          tester.getBottomLeft(find.byKey(const Key('categorySave'))).dy;
      final archiveTop =
          tester.getTopLeft(find.byKey(const Key('categoryArchive'))).dy;
      expect(archiveTop - saveBottom, 16);

      await closeTestDb(tester, db);
    });
  }
}
