import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/database/tally_models.dart' show TallyKind;
import 'package:tortotrack/database/weight_entry.dart';
import 'package:tortotrack/src/csv_io.dart';
import 'package:tortotrack/src/tally_csv.dart';

void main() {
  group('csvCell', () {
    test('plain text untouched', () {
      expect(csvCell('Oil and spreads'), 'Oil and spreads');
      expect(csvCell('Süßes 🍫'), 'Süßes 🍫');
      expect(csvCell(''), '');
    });
    test('comma, quote and newline are quoted (RFC 4180)', () {
      expect(csvCell('a,b'), '"a,b"');
      expect(csvCell('say "hi"'), '"say ""hi"""');
      expect(csvCell('two\nlines'), '"two\nlines"');
      expect(csvCell(' padded'), '" padded"');
    });
    test('formula injection is neutralised', () {
      expect(csvCell('=SUM(A1)'), "'=SUM(A1)");
      expect(csvCell('+1'), "'+1");
      expect(csvCell('-2'), "'-2");
      expect(csvCell('@cmd'), "'@cmd");
      expect(csvCell('\t=1'), "'\t=1");
      expect(csvCell('\r=1'), "\"'\r=1\"");
      expect(csvCell('=1,"x"'), "\"'=1,\"\"x\"\"\"");
      expect(csvCell('a=b'), 'a=b'); // only a leading sign is dangerous
    });
  });

  group('buildTallyCsv', () {
    test('header, rows, empty limit for just-count, CRLF', () {
      final csv = buildTallyCsv(const [
        TallyCsvRow(
            date: '2026-03-01', category: 'Oil, butter', unit: '1 tbsp',
            limit: 3, count: 2, kind: TallyKind.limit),
        TallyCsvRow(
            date: '2026-03-01', category: '=HYPERLINK("x")', unit: '@u',
            limit: null, count: 1, kind: TallyKind.count),
        TallyCsvRow(
            date: '2026-03-02', category: 'Bière "blonde"\nlarge',
            unit: '500 ml', limit: 5, count: 4, kind: TallyKind.goal),
      ]);
      expect(
          csv,
          'date,category,unit,limit,count,kind\r\n'
          '2026-03-01,"Oil, butter",1 tbsp,3,2,limit\r\n'
          '2026-03-01,"\'=HYPERLINK(""x"")",\'@u,,1,count\r\n'
          '2026-03-02,"Bière ""blonde""\nlarge",500 ml,5,4,goal\r\n');
    });
    test('empty export has only the header', () {
      expect(buildTallyCsv(const []), 'date,category,unit,limit,count,kind\r\n');
    });
  });

  group('parseCsv hardening', () {
    test('simple format still parses', () {
      final e = parseCsv('date,weight_kg\n2026-01-01,80.5\r\n2026-01-02,80.1\n');
      expect(e.map((x) => (x.date, x.weightKg)),
          [('2026-01-01', 80.5), ('2026-01-02', 80.1)]);
    });
    test('skips invalid dates and out-of-range weights', () {
      final e = parseCsv('date,weight_kg\n'
          '2026-02-30,80\n' // impossible date
          '2026-13-01,80\n'
          '2026-01-01,19.9\n' // below 20 kg
          '2026-01-02,500.1\n' // above 500 kg
          '2026-01-03,NaN\n'
          '2026-01-04,=1+1\n'
          '2026-01-05,1e400\n'
          '2026-01-06,20\n'
          '2026-01-07,500\n');
      expect(e.map((x) => x.date), ['2026-01-06', '2026-01-07']);
    });
    test('range check applies after pound conversion', () {
      final e = parseCsv('Epoch,2026-01-01T00:00:00Z,,,,,,\n'
          'Preferences,1,pound,pound,calorie,0,.,\n'
          'Date,Weight,Rung,Flag,Comment,,,\n'
          '2026-01-01,40,,0,,,,\n' // 18.1 kg → rejected
          '2026-01-02,200,,0,,,,\n');
      expect(e.single.date, '2026-01-02');
      expect(e.single.weightKg, closeTo(200 / 2.20462, 1e-9));
    });
    test('oversized file and too many rows are rejected', () {
      expect(() => parseCsv('x' * (maxImportChars + 1)),
          throwsA(isA<CsvImportException>()));
      expect(() => parseCsv('\n' * maxImportLines),
          throwsA(isA<CsvImportException>()));
    });
    test('binary garbage yields no entries', () {
      expect(parseCsv('\u0000\u0001PK\u0003\u0004,,,\n;;;'), isEmpty);
    });
  });

  group('Fourmilab export privacy', () {
    final entries = const [
      WeightEntry(date: '2026-02-27', weightKg: 80.2),
      WeightEntry(date: '2026-03-05', weightKg: 79.4),
    ];

    test('epoch is the newest entry date at midnight, not export time', () {
      final csv = buildFourmilabCsv(entries);
      expect(csv.split('\n').first, 'Epoch,2026-03-05T00:00:00Z,,,,,,');
      // Same input → byte-identical output: nothing time-dependent inside.
      expect(buildFourmilabCsv(entries), csv);
    });

    test('header carries no personal data', () {
      final lines = buildFourmilabCsv(entries).split('\n');
      expect(lines[1], 'User,1,tortotrack,,,,,,');
      expect(lines[2], 'Preferences,1,kilogram,kilogram,calorie,0,.,');
      expect(lines[3], 'Diet-Plan,1,0,0,0,,1,');
      expect(lines.where((l) => l.contains('@')), isEmpty);
    });

    test('Flag and Comment columns are empty on every row', () {
      final rows = buildFourmilabCsv(entries)
          .split('\n')
          .where((l) =>
              l.startsWith('StartTrend,') ||
              RegExp(r'^\d{4}-\d{2}-\d{2},').hasMatch(l))
          .toList();
      expect(rows, isNotEmpty);
      for (final row in rows) {
        final cols = row.split(',');
        expect(cols[3], isEmpty, reason: 'Flag in: $row');
        expect(cols[4], isEmpty, reason: 'Comment in: $row');
      }
    });

    test('export round-trips through the importer', () {
      final back = parseCsv(buildFourmilabCsv(entries));
      expect(back.map((e) => (e.date, e.weightKg)),
          [('2026-02-27', 80.2), ('2026-03-05', 79.4)]);
    });
  });
}
