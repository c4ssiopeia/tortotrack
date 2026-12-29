// Typing a weight on Today: the automatic decimal point, what counts as a
// valid value, and the short hints. Pure logic without widgets.
//
// People read "80.45" off the scale and type 8 0 4 5. [typeWeight] puts the
// point in for them, but only while single digits are added at the end, and
// never against a point or comma they typed themselves.
import 'dart:math' as math;
import 'package:flutter/services.dart';
import '../widgets/weight_today_card.dart'
    show WeightTodayCard, kLbsPerKg, kMaxWeightKg, kMinWeightKg;
import 'number_format.dart';

/// More than this away from the trend: the hint asks "Correct?".
const double kTrendCheckKg = 2;

/// Without a trend, the hint asks "Correct?" from here on, in hundredths.
const int kFirstCheckKgHundredths = 25000;
const int kFirstCheckLbsHundredths = 55000;

const String tooManyDecimalsHint = 'Use up to 2 decimals';

/// Limits, conversion and texts for one unit and one trend weight. Values are
/// whole hundredths of the user's unit (8045 = 80.45), so nothing drifts.
class WeightRules {
  WeightRules({required this.useLbs, this.trendKg});

  final bool useLbs;

  /// Trend weight to compare with; `null` if there is none yet.
  final double? trendKg;

  String get unit => useLbs ? 'lbs' : 'kg';
  double get _factor => useLbs ? kLbsPerKg : 1;

  int fromKg(double kg) => (kg * _factor * 100).round();

  /// Clamped because converting the limits to lbs and back is not exact.
  double toKg(int value) =>
      (value / 100 / _factor).clamp(kMinWeightKg, kMaxWeightKg).toDouble();

  // Rounded inwards: 44.09 lbs would be just under 20 kg. The tiny amount
  // keeps a limit that is exact (2000, 50000) from being rounded away.
  late final int min = (kMinWeightKg * _factor * 100 - 1e-6).ceil();
  late final int max = (kMaxWeightKg * _factor * 100 + 1e-6).floor();

  late final int? trend = switch (trendKg) {
    final kg? => fromKg(kg),
    null => null,
  };

  /// Largest number that can be meant without a decimal point.
  late final int largestWithoutPoint = switch (trend) {
    final t? => math.min(max, 2 * t),
    null => max,
  };

  bool inRange(int value) => value >= min && value <= max;

  /// The typed value if it can be saved, otherwise `null`.
  int? valid(String text) {
    if (decimalsOf(text) > 2) return null;
    final v = WeightTodayCard.parse(text);
    if (v == null) return null;
    final value = v * 100;
    // Compared before rounding to an int, which fails for absurdly long input.
    if (value > max + 1) return null;
    final rounded = value.round();
    return inRange(rounded) ? rounded : null;
  }

  /// "80.45 kg" with the user's decimal separator.
  String label(int value) => '${formatNumber(value / 100)} $unit';

  /// Hint under the field, or `null`. A short number without a point ("8") may
  /// still be on its way to a valid one, so it is only called out when
  /// [submitted] (Done was pressed).
  String? hint(String text, {bool submitted = false}) {
    if (text.isEmpty) return null;
    final value = valid(text);
    if (value == null) {
      final v = WeightTodayCard.parse(text);
      final inside = v != null && v * 100 >= min && v * 100 <= max;
      if (inside) return tooManyDecimalsHint;
      final unfinished =
          v != null && v * 100 < min && !text.contains(RegExp('[.,]'));
      if (unfinished && !submitted) return null;
      return 'Enter ${formatNumber(min / 100)} to ${label(max)}';
    }
    final t = trend;
    if (t == null) {
      final from = useLbs ? kFirstCheckLbsHundredths : kFirstCheckKgHundredths;
      return value >= from ? '${label(value)}. Correct?' : null;
    }
    final off = value - t;
    if (off.abs() <= fromKg(kTrendCheckKg)) return null;
    return '${label(off.abs())} ${off > 0 ? 'above' : 'below'} trend. Correct?';
  }

  /// The widest hints possible, to reserve room for them.
  List<String> get longestHints => [
    'Enter ${formatNumber(min / 100)} to ${label(max)}',
    '${label(88888)} above trend. Correct?',
  ];
}

/// Digits after the last separator in [text].
int decimalsOf(String text) {
  final at = text.lastIndexOf(RegExp('[.,]'));
  return at < 0 ? 0 : text.length - at - 1;
}

/// Content of the weight field: text, cursor, and whether the separator in it
/// was put there automatically.
class WeightText {
  const WeightText(this.text, this.cursor, {this.auto = false});

  final String text;
  final int cursor;
  final bool auto;

  @override
  bool operator ==(Object other) =>
      other is WeightText &&
      other.text == text &&
      other.cursor == cursor &&
      other.auto == auto;

  @override
  int get hashCode => Object.hash(text, cursor, auto);

  @override
  String toString() => 'WeightText("$text", $cursor${auto ? ', auto' : ''})';
}

/// Applies one edit: the selection [start]..[end] of [old] was replaced by
/// [inserted]. Returns `null` if the edit is refused (nothing changes).
///
/// - One digit added at the very end: if the number without a separator would
///   exceed [largestWithoutPoint] (hundredths), the separator goes before it.
/// - One separator: always wins over an automatic one, which disappears.
///   Refused at the start and next to another typed one.
/// - Everything else (pasting, deleting, several characters): as entered.
WeightText? typeWeight(
  WeightText old, {
  required int start,
  required int end,
  required String inserted,
  required String separator,
  required int largestWithoutPoint,
}) {
  final typed = inserted.replaceAll(RegExp('[.,]'), separator);
  final before = old.text.substring(0, start);
  final after = old.text.substring(end);
  final rest = before + after;
  final hasSeparator = rest.contains(separator);

  if (typed == separator) {
    if (hasSeparator && !old.auto) return null;
    final head = before.replaceAll(separator, '');
    if (head.isEmpty) return null;
    return WeightText(
      head + separator + after.replaceAll(separator, ''),
      head.length + 1,
    );
  }

  if (typed.length == 1) {
    if (rest.isEmpty && typed == '0') return null;
    if (hasSeparator) {
      final inDecimals = before.contains(separator);
      if (inDecimals && decimalsOf(rest) >= 2) return null;
    } else if (start == old.text.length && rest.isNotEmpty) {
      final number = double.parse(rest + typed);
      if (number * 100 > largestWithoutPoint) {
        final text = rest + separator + typed;
        return WeightText(text, text.length, auto: true);
      }
    }
  }

  final text = before + typed + after;
  return WeightText(
    text,
    start + typed.length,
    // Pasting brings its own separator or replaces the automatic one.
    auto: old.auto && typed.length <= 1 && text.contains(separator),
  );
}

/// [typeWeight] for a text field. Works the same with the phone's keyboard and
/// a computer keyboard. Use one instance per field: it remembers whether the
/// separator is automatic.
class WeightInputFormatter extends TextInputFormatter {
  WeightInputFormatter({
    required this.largestWithoutPoint,
    required this.separator,
  });

  final int largestWithoutPoint;
  final String separator;

  /// Text whose separator is automatic, `null` if none is.
  String? _autoText;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final old = oldValue.text;
    final text = newValue.text;
    if (text == old) return newValue;

    final (:start, :end, :inserted) = _edit(oldValue, newValue);
    final allowed = inserted.replaceAll(RegExp('[^0-9.,]'), '');
    if (allowed.isEmpty && inserted.isNotEmpty) return oldValue;

    final result = typeWeight(
      WeightText(old, start, auto: _autoText == old),
      start: start,
      end: end,
      inserted: allowed,
      separator: separator,
      largestWithoutPoint: largestWithoutPoint,
    );
    if (result == null) return oldValue;
    _autoText = result.auto ? result.text : null;
    // Unchanged: keep the value with the keyboard's own composing state.
    if (result.text == text &&
        newValue.selection == TextSelection.collapsed(offset: result.cursor)) {
      return newValue;
    }
    return TextEditingValue(
      text: result.text,
      selection: TextSelection.collapsed(offset: result.cursor),
    );
  }

  /// Which part of the old text was replaced by what. The keyboard only
  /// reports the text before and after, so this is worked out from the end of
  /// the new cursor: everything behind it is unchanged.
  static ({int start, int end, String inserted}) _edit(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final old = oldValue.text;
    final text = newValue.text;
    final cursor = newValue.selection.isValid
        ? newValue.selection.end
        : text.length;

    // The marked part was replaced.
    final marked = oldValue.selection;
    if (marked.isValid && !marked.isCollapsed) {
      final head = old.substring(0, marked.start);
      final tail = old.substring(marked.end);
      if (text.length >= head.length + tail.length &&
          text.startsWith(head) &&
          text.endsWith(tail)) {
        return (
          start: marked.start,
          end: marked.end,
          inserted: text.substring(marked.start, text.length - tail.length),
        );
      }
    }

    var tail = 0;
    final maxTail = math.min(old.length, text.length - cursor);
    while (tail < maxTail &&
        old[old.length - 1 - tail] == text[text.length - 1 - tail]) {
      tail++;
    }
    var head = 0;
    final maxHead = math.min(old.length, text.length) - tail;
    while (head < maxHead && old[head] == text[head]) {
      head++;
    }
    return (
      start: head,
      end: old.length - tail,
      inserted: text.substring(head, text.length - tail),
    );
  }
}
