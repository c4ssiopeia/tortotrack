import 'package:intl/intl.dart';
import '../database/weight_entry.dart';

// Import limits. A Fourmilab export of 30 years is ~11 000 day rows and
// well under 1 MB, so these bounds only stop garbage / hostile files.
const int maxImportChars = 2 * 1024 * 1024;
const int maxImportLines = 50000;
const double minImportWeightKg = 20;
const double maxImportWeightKg = 500;

/// Thrown by [parseCsv] when the whole file is rejected. [message] is a short
/// English text the UI can show.
class CsvImportException implements Exception {
  final String message;
  const CsvImportException(this.message);
  @override
  String toString() => 'CsvImportException: $message';
}

// Detects whether [content] is a Fourmilab Hacker's Diet export or the simple
// tortotrack format (date,weight_kg), then parses and returns all valid entries.
//
// Fourmilab quirks handled:
//   - Days with no measurement have an empty weight column — skipped.
//   - The Preferences line declares the unit (kilogram or pound); pound values
//     are converted to kg automatically.
//   - Non-data header rows (Epoch, User, Preferences, Diet-Plan, Date, StartTrend)
//     are ignored because they don't start with a YYYY-MM-DD date.
//
// Hardening: files over [maxImportChars] or [maxImportLines] throw
// [CsvImportException]; single rows with an impossible date (e.g. 2026-02-30)
// or a weight outside [minImportWeightKg]–[maxImportWeightKg] kg are skipped.
List<WeightEntry> parseCsv(String content) {
  if (content.length > maxImportChars) {
    throw const CsvImportException('File is too large.');
  }
  final lines = content.split(RegExp(r'\r?\n'));
  if (lines.length > maxImportLines) {
    throw const CsvImportException('File has too many rows.');
  }
  final firstLine = lines.isNotEmpty ? lines.first.trim() : '';

  final isFourmilab = firstLine.startsWith('Epoch,') ||
      content.contains('Date,Weight,Rung,Flag,Comment');

  // Check if the fourmilab file tracks in pounds (column 2 of Preferences line).
  double conversionFactor = 1.0;
  if (isFourmilab) {
    for (final line in lines) {
      if (line.startsWith('Preferences,')) {
        final cols = line.split(',');
        if (cols.length > 2 && cols[2].trim().toLowerCase() == 'pound') {
          conversionFactor = 1.0 / 2.20462;
        }
        break;
      }
    }
  }

  final entries = <WeightEntry>[];
  final datePattern = RegExp(r'^\d{4}-\d{2}-\d{2},');

  for (final raw in lines) {
    final line = raw.trim();
    if (!datePattern.hasMatch(line)) continue;

    final cols = line.split(',');
    if (cols.length < 2) continue;

    final date = cols[0].trim();
    if (!isValidIsoDate(date)) continue;
    final weightStr = cols[1].trim();
    if (weightStr.isEmpty) continue; // Fourmilab day with no measurement
    if (weightStr.length > 12) continue;

    final weight = double.tryParse(weightStr);
    if (weight == null || !weight.isFinite) continue;
    final kg = weight * conversionFactor;
    if (kg < minImportWeightKg || kg > maxImportWeightKg) continue;

    entries.add(WeightEntry(date: date, weightKg: kg));
  }

  return entries;
}

// Produces the simple two-column tortotrack format:
//   date,weight_kg
//   YYYY-MM-DD,XX.X
String buildSimpleCsv(List<WeightEntry> entries) {
  final buf = StringBuffer('date,weight_kg\n');
  for (final e in entries) {
    buf.writeln('${e.date},${e.weightKg}');
  }
  return buf.toString();
}

// Produces a Fourmilab Hacker's Diet compatible CSV export.
//
// Structure:
//   Global header (Epoch, User, Preferences, Diet-Plan)
//   One block per month containing entries, with:
//     - Date,Weight,Rung,Flag,Comment header
//     - StartTrend row (EMA trend value at start of that month)
//     - One row per calendar day (empty weight if no measurement that day)
//
// The StartTrend for each month after the first is the EMA trend value at
// the last day of the previous month, computed via calculateTrend().
//
// Privacy (owner override 3): the file holds nothing beyond the weights.
//   - Epoch = date of the newest entry at 00:00:00Z (not the export time).
//   - User line: only the app name, no person name / e-mail / timestamp.
//   - Diet-Plan: neutral zeros (no calorie balance, weights, start date);
//     the last field stays 1 as in earlier exports, for import compatibility.
//   - Flag and Comment columns stay EMPTY (owner, 2026-12-27): no flag 0 on
//     day rows and no timestamps on the StartTrend rows, so no number in the
//     file can be tied to an earlier Fourmilab export.
String buildFourmilabCsv(List<WeightEntry> entries) {
  if (entries.isEmpty) return '';

  final newest = entries.map((e) => e.date).reduce(
      (a, b) => a.compareTo(b) >= 0 ? a : b);
  final epoch = '${newest}T00:00:00Z';

  final weightMap = <String, double>{
    for (final e in entries) e.date: e.weightKg,
  };
  final trend = calculateTrend(weightMap);

  // Group entries by YYYY-MM
  final byMonth = <String, Map<String, double>>{};
  for (final e in entries) {
    final month = e.date.substring(0, 7);
    byMonth.putIfAbsent(month, () => {})[e.date] = e.weightKg;
  }
  final sortedMonths = byMonth.keys.toList()..sort();

  final buf = StringBuffer();
  buf.writeln('Epoch,$epoch,,,,,,');
  buf.writeln('User,1,tortotrack,,,,,,');
  buf.writeln('Preferences,1,kilogram,kilogram,calorie,0,.,');
  buf.writeln('Diet-Plan,1,0,0,0,,1,');

  final fmt = DateFormat('yyyy-MM-dd');

  for (int mi = 0; mi < sortedMonths.length; mi++) {
    final month = sortedMonths[mi];
    final year = int.parse(month.substring(0, 4));
    final monthNum = int.parse(month.substring(5, 7));

    // StartTrend: trend value at end of previous month, or 0 for the first block.
    double startTrend = 0;
    if (mi > 0) {
      // DateTime.utc(year, monthNum, 0) = last day of the previous month.
      final lastDayOfPrev = DateTime.utc(year, monthNum, 0);
      final lastDayStr = fmt.format(lastDayOfPrev);
      if (trend.containsKey(lastDayStr)) {
        startTrend = trend[lastDayStr]!;
      } else {
        // Gap between months: use the most recent trend value before this month.
        final before = trend.keys
            .where((d) => d.compareTo(month) < 0)
            .toList()
          ..sort();
        if (before.isNotEmpty) startTrend = trend[before.last]!;
      }
    }

    buf.writeln('Date,Weight,Rung,Flag,Comment,,,');
    buf.writeln('StartTrend,$startTrend,0,,,1,,');

    final lastDay = DateTime.utc(year, monthNum + 1, 0).day;
    final monthMap = byMonth[month]!;

    for (int day = 1; day <= lastDay; day++) {
      final dateStr = fmt.format(DateTime.utc(year, monthNum, day));
      final weight = monthMap[dateStr];
      final weightStr = weight != null ? weight.toString() : '';
      buf.writeln('$dateStr,$weightStr,,,,,,');
    }
  }

  return buf.toString();
}
