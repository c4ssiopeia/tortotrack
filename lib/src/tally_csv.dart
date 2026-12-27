// Tally CSV export (separate file from the weight CSV, which is unchanged).
//
// Format:  date,category,unit,limit,count,kind
//   limit is the daily number of a limit or goal; empty for "just count".
//   kind (v0.7, last so that no older column moves): limit, goal or count.
// Contains no age, sex or energy-use data (decision D4).
import '../database/tally_models.dart' show TallyKind;

/// One exported row.
class TallyCsvRow {
  final String date;
  final String category;
  final String unit;
  final int? limit;
  final int count;
  final TallyKind kind;
  const TallyCsvRow({
    required this.date,
    required this.category,
    required this.unit,
    required this.limit,
    required this.count,
    required this.kind,
  });
}

const tallyCsvHeader = 'date,category,unit,limit,count,kind';

/// Makes one CSV cell safe:
///
/// 1. Formula injection: spreadsheet apps execute cells that start with
///    `=`, `+`, `-`, `@` (and tab / CR can be used to smuggle those in).
///    Such cells get a leading apostrophe so they are shown as text.
/// 2. RFC 4180 quoting: cells containing a comma, quote, CR or LF (or with
///    leading/trailing spaces) are wrapped in double quotes, inner quotes
///    are doubled.
String csvCell(String value) {
  var v = value;
  if (v.isNotEmpty && '=+-@\t\r'.contains(v[0])) v = "'$v";
  final needsQuotes = v.contains(RegExp(r'[",\r\n]')) || v.trim() != v;
  if (needsQuotes) v = '"${v.replaceAll('"', '""')}"';
  return v;
}

/// Builds the tally CSV. Lines end with CRLF as RFC 4180 recommends.
String buildTallyCsv(Iterable<TallyCsvRow> rows) {
  final buf = StringBuffer('$tallyCsvHeader\r\n');
  for (final r in rows) {
    buf
      ..write(csvCell(r.date))
      ..write(',')
      ..write(csvCell(r.category))
      ..write(',')
      ..write(csvCell(r.unit))
      ..write(',')
      ..write(r.limit?.toString() ?? '')
      ..write(',')
      ..write(r.count)
      ..write(',')
      ..write(r.kind.name)
      ..write('\r\n');
  }
  return buf.toString();
}
