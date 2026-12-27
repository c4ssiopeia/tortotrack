// The logical day starts at 03:00 (decision E23, lib/src/logical_day.dart).
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tortotrack/database/database.dart';
import 'package:tortotrack/database/schema.dart';
import 'package:tortotrack/src/logical_day.dart';
import 'package:tortotrack/widgets/day_sheet.dart';

void main() {
  group('logicalToday', () {
    test('02:59 still belongs to the previous day', () {
      expect(logicalToday(DateTime(2026, 12, 27, 2, 59, 59)),
          DateTime(2026, 12, 26));
      expect(isBeforeDayStart(DateTime(2026, 12, 27, 2, 59)), isTrue);
    });

    test('03:00 starts the new day', () {
      expect(logicalToday(DateTime(2026, 12, 27, 3)), DateTime(2026, 12, 27));
      expect(isBeforeDayStart(DateTime(2026, 12, 27, 3)), isFalse);
    });

    test('00:00 belongs to the previous day, 23:59 to the same day', () {
      expect(logicalToday(DateTime(2026, 12, 27)), DateTime(2026, 12, 26));
      expect(logicalToday(DateTime(2026, 12, 26, 23, 59)),
          DateTime(2026, 12, 26));
    });

    test('month and year boundary: Jan 1 01:00 is Dec 31', () {
      expect(logicalTodayString(DateTime(2027, 1, 1, 1)), '2026-12-31');
      expect(logicalTodayString(DateTime(2026, 3, 1, 2)), '2026-02-28');
    });

    test('DST change days (EU: Mar 29 and Oct 25, 2026)', () {
      expect(logicalTodayString(DateTime(2026, 3, 29, 1, 30)), '2026-03-28');
      expect(logicalTodayString(DateTime(2026, 3, 29, 3, 30)), '2026-03-29');
      expect(logicalTodayString(DateTime(2026, 10, 25, 2, 30)), '2026-10-24');
      expect(logicalTodayString(DateTime(2026, 10, 25, 4)), '2026-10-25');
    });

    test('nextDayStart is the next 03:00', () {
      expect(nextDayStart(DateTime(2026, 12, 27, 1, 30)),
          DateTime(2026, 12, 27, 3));
      expect(nextDayStart(DateTime(2026, 12, 26, 12)),
          DateTime(2026, 12, 27, 3));
      expect(nextDayStart(DateTime(2026, 12, 31, 22)), DateTime(2027, 1, 1, 3));
    });

    test('hint text names the logical day and 3:00', () {
      expect(afterMidnightHint(DateTime(2026, 12, 25)),
          'After midnight — this still counts as today until 3:00');
    });
  });

  group('day labels and future guard', () {
    final today = DateTime(2026, 12, 25);
    test('canEditDay: today and past yes, future no', () {
      expect(canEditDay(DateTime(2026, 12, 25, 23), today), isTrue);
      expect(canEditDay(DateTime(2026, 12, 1), today), isTrue);
      expect(canEditDay(DateTime(2026, 12, 26), today), isFalse);
      expect(canEditDay(DateTime(2027, 1, 1), today), isFalse);
    });

    test('labels say "Today" for the logical today; old years get the year',
        () {
      expect(dayLabel(DateTime(2026, 12, 25), today), 'Today · Fri, Dec 25');
      expect(dayLabel(DateTime(2026, 12, 24), today), 'Thu, Dec 24');
      expect(daySheetTitle(DateTime(2025, 12, 24), today), 'Wed, Dec 24, 2025');
    });
  });

  group('database uses the logical day', () {
    late AppDatabase repo;
    // 01:30 on Dec 27 → logical today Dec 26.
    setUp(() {
      sqfliteFfiInit();
      repo = AppDatabase(
        opener: () =>
            openAppDatabase(databaseFactoryFfiNoIsolate, inMemoryDatabasePath),
        clock: () => DateTime(2026, 12, 27, 1, 30),
      );
    });
    tearDown(() => repo.close());

    test('days within limit ends on the logical today', () async {
      final oil = (await repo.getActiveCategories()).first;
      await repo.incrementTally('2026-12-26', oil.id);
      final r = await repo.daysWithinLimit(days: 1);
      expect(r.loggedDays, 1); // Dec 26 counts as "today"
    });

    test('archived: still blocked on the logical today, open for past days',
        () async {
      final oil = (await repo.getActiveCategories()).first;
      await repo.incrementTally('2026-12-20', oil.id);
      await repo.archiveCategory(oil.id);
      await expectLater(repo.incrementTally('2026-12-26', oil.id),
          throwsA(isA<TallyValidationException>()));
      expect(await repo.incrementTally('2026-12-20', oil.id), 2);
      expect(await repo.incrementTally('2026-12-25', oil.id), 1);
    });

    test('decrement never goes below 0', () async {
      final oil = (await repo.getActiveCategories()).first;
      expect(await repo.decrementTally('2026-12-24', oil.id), 0);
      expect(await repo.getTalliesForDate('2026-12-24'), isEmpty);
      await repo.incrementTally('2026-12-24', oil.id);
      expect(await repo.decrementTally('2026-12-24', oil.id), 0);
      expect(await repo.decrementTally('2026-12-24', oil.id), 0);
      expect(await repo.getTalliesForDate('2026-12-24'), isEmpty);
    });

    test('a new row for a past day snapshots the current limit', () async {
      final oil = (await repo.getActiveCategories()).first;
      await repo.updateCategory(oil.id,
          name: oil.name, unit: oil.unit, dailyLimit: 2, note: oil.note);
      await repo.incrementTally('2026-12-10', oil.id);
      expect((await repo.getTalliesForDate('2026-12-10')).single.limitAtDay, 2);
    });
  });
}
