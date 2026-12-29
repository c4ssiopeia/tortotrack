// The automatic decimal point, valid values and hints for today's weight
// (lib/src/weight_input.dart), without any screen.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tortotrack/main.dart';
import 'package:tortotrack/src/weight_input.dart';
import 'package:tortotrack/widgets/weight_today_card.dart';

/// Text field in miniature: sends edits through the formatter like
/// EditableText does.
class _Field {
  _Field(WeightRules rules, {String separator = '.'})
      : formatter = WeightInputFormatter(
            largestWithoutPoint: rules.largestWithoutPoint,
            separator: separator);

  final WeightInputFormatter formatter;
  TextEditingValue value = TextEditingValue.empty;

  String get text => value.text;
  int get cursor {
    expect(value.selection.isCollapsed, isTrue);
    return value.selection.baseOffset;
  }

  void select(int start, [int? end]) => value = value.copyWith(
      selection: TextSelection(baseOffset: start, extentOffset: end ?? start));

  /// Replaces the selection (or adds at the cursor), as one edit.
  void insert(String s) {
    final sel = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: text.length);
    _edit(sel.start, sel.end, s);
  }

  void backspace() {
    final sel = value.selection;
    _edit(sel.isCollapsed ? sel.start - 1 : sel.start, sel.end, '');
  }

  void type(String keys) => keys.split('').forEach(insert);

  void _edit(int start, int end, String s) => value = formatter.formatEditUpdate(
      value,
      TextEditingValue(
        text: text.replaceRange(start, end, s),
        selection: TextSelection.collapsed(offset: start + s.length),
      ));
}

void main() {
  tearDown(() => decimalSeparatorNotifier.value = DecimalSeparator.dot);

  WeightRules kg([double? trend]) => WeightRules(useLbs: false, trendKg: trend);
  WeightRules lbs([double? trendLbs]) => WeightRules(
      useLbs: true, trendKg: trendLbs == null ? null : trendLbs / kLbsPerKg);

  group('automatic point', () {
    for (final (rules, keys, shown) in [
      (kg(80.3), '8045', '80.45'),
      (kg(80.3), '804', '80.4'),
      (kg(80.3), '80', '80'),
      (kg(80), '100', '100'),
      (kg(100), '100', '100'),
      (kg(100), '10045', '100.45'),
      (kg(80), '10045', '100.45'),
      (kg(45), '4530', '45.30'),
      (kg(80), '160', '160'), // exactly twice the trend
      (kg(80), '161', '16.1'),
      (kg(), '8045', '80.45'),
      (kg(), '10045', '100.45'),
      (kg(), '500', '500'), // exactly the maximum
      (kg(), '501', '50.1'),
      (kg(), '4530', '453.0'),
      (kg(300), '500', '500'),
      (kg(300), '501', '50.1'), // the maximum counts before twice the trend
      (lbs(177.4), '1774', '177.4'),
      (lbs(177.4), '17735', '177.35'),
      (lbs(), '1102', '1102'),
      (lbs(), '1103', '110.3'),
      (kg(80), '80456', '80.45'), // no third decimal
      (kg(80), '08045', '80.45'), // no zero in front
    ]) {
      test('$keys at trend ${rules.trend} ${rules.unit} shows $shown', () {
        final f = _Field(rules)..type(keys);
        expect(f.text, shown);
        expect(f.cursor, shown.length);
      });
    }

    test('uses the separator of the setting', () {
      final f = _Field(kg(80), separator: ',')..type('8045');
      expect(f.text, '80,45');
      expect(f.cursor, 5);
    });
  });

  group('a typed separator wins', () {
    for (final (keys, shown) in [
      ('80.45', '80.45'),
      ('80,45', '80.45'),
      ('100.45', '100.45'),
      ('800.45', '800.45'),
      ('800,45', '800.45'),
      ('8045.', '8045.'),
      ('800..45', '800.45'), // a second one is refused
      ('8.0.4', '8.04'),
      ('.8045', '80.45'), // nothing to separate yet
      ('80.456', '80.45'),
    ]) {
      test('$keys shows $shown', () {
        final f = _Field(kg(80))..type(keys);
        expect(f.text, shown);
        expect(f.cursor, shown.length);
      });
    }

    test('800.45 cannot be saved', () {
      expect(kg(80).valid('800.45'), isNull);
    });

    test('both keys give a comma with the comma setting', () {
      expect((_Field(kg(80), separator: ',')..type('80.45')).text, '80,45');
      expect((_Field(kg(80), separator: ',')..type('80,45')).text, '80,45');
    });

    test('in the middle it replaces the automatic one', () {
      final f = _Field(kg(80))..type('8045');
      f.select(4); // 80.4|5
      f.insert('.');
      expect(f.text, '804.5');
      expect(f.cursor, 4);
      f.select(2);
      f.insert(','); // the one typed before stays
      expect(f.text, '804.5');
    });

    test('also after a backspace in the decimals', () {
      final f = _Field(kg(80))..type('804');
      f.backspace();
      expect(f.text, '80.');
      f.insert('.'); // now it is typed
      f.insert('4');
      f.insert('.');
      expect(f.text, '80.4');
    });
  });

  group('never for anything but one digit at the end', () {
    test('several characters at once', () {
      for (final (pasted, shown) in [
        ('8045', '8045'),
        ('80.45', '80.45'),
        ('80,45', '80.45'),
        ('80.456', '80.456'),
        (' 80.45 kg', '80.45'),
      ]) {
        final f = _Field(kg(80))..insert(pasted);
        expect(f.text, shown, reason: pasted);
        expect(f.cursor, shown.length);
      }
    });

    test('pasting behind a digit', () {
      final f = _Field(kg(80))
        ..type('8')
        ..insert('045');
      expect(f.text, '8045');
    });

    test('a digit in the middle, also if it equals the last one', () {
      final f = _Field(kg(80))..insert('800');
      f.select(1);
      f.insert('0');
      expect(f.text, '8000');
      expect(f.cursor, 2);
    });

    test('deleting', () {
      final f = _Field(kg(80))..insert('80451');
      f.backspace();
      expect(f.text, '8045');
      expect(f.cursor, 4);

      final g = _Field(kg(80))..type('8045');
      g.select(3); // 80.|45
      g.backspace();
      expect(g.text, '8045');
      expect(g.cursor, 2);
    });

    test('a digit that replaces marked text', () {
      final f = _Field(kg(80))..insert('80456');
      f.select(3, 5);
      f.insert('7');
      expect(f.text, '8047');
      f.select(0, 4);
      f.insert('9');
      expect(f.text, '9');
      expect(f.cursor, 1);
    });
  });

  test('backspace takes back digit by digit, then typing goes on', () {
    final f = _Field(kg(80))..type('8045');
    f.backspace();
    expect(f.text, '80.4');
    f.backspace();
    f.backspace();
    expect(f.text, '80');
    f.type('45');
    expect(f.text, '80.45');
  });

  test('marked value: 0, a point or a letter do not wipe it', () {
    for (final key in ['0', '.', ',', 'x']) {
      final f = _Field(kg(80))..insert('80.45');
      f.select(0, 5);
      f.insert(key);
      expect(f.text, '80.45', reason: key);
      expect(f.value.selection, const TextSelection(baseOffset: 0, extentOffset: 5));
    }
  });

  test("keeps the keyboard's composing range if the text stays as typed", () {
    final f = _Field(kg(80))..type('8');
    const typed = TextEditingValue(
      text: '80',
      selection: TextSelection.collapsed(offset: 2),
      composing: TextRange(start: 0, end: 2),
    );
    expect(f.formatter.formatEditUpdate(f.value, typed), typed);
  });

  test('digits before the separator can be corrected', () {
    final f = _Field(kg(80))..type('80.45');
    f.select(1, 2);
    f.insert('1');
    expect(f.text, '81.45');
    expect(f.cursor, 2);
    f.select(4);
    f.insert('9'); // both decimals are taken
    expect(f.text, '81.45');
  });

  group('valid values', () {
    test('kg from 20 to 500, up to two decimals', () {
      final r = kg(80);
      expect(r.valid('80.45'), 8045);
      expect(r.valid('80,45'), 8045);
      expect(r.valid('80.'), 8000);
      expect(r.valid('80.4'), 8040);
      expect(r.valid('20'), 2000);
      expect(r.valid('19.99'), isNull);
      expect(r.valid('500'), 50000);
      expect(r.valid('500.01'), isNull);
      expect(r.valid('80.456'), isNull);
      expect(r.valid('80.4.5'), isNull);
      expect(r.valid(''), isNull);
      expect(r.valid('9' * 400), isNull);
    });

    test('lbs: every value offered is one the database takes', () {
      final r = lbs();
      expect(r.min, 4410); // 44.09 lbs is just under 20 kg
      expect(r.max, 110231);
      expect(r.toKg(r.min), inInclusiveRange(20, 500));
      expect(r.toKg(r.max), inInclusiveRange(20, 500));
      expect(r.valid('1102.31'), 110231);
      expect(r.valid('1102.32'), isNull);
      expect(r.valid('44.09'), isNull);
      for (final v in [r.min, 17735, 17740, 55000, r.max]) {
        expect(r.fromKg(r.toKg(v)), v);
      }
    });
  });

  group('hints', () {
    test('more than 2 kg from the trend', () {
      final r = kg(80.3);
      expect(r.hint('80.45'), isNull);
      expect(r.hint('82.30'), isNull); // exactly 2 kg
      expect(r.hint('78.30'), isNull);
      expect(r.hint('82.31'), '2.01 kg above trend. Correct?');
      expect(r.hint('84.05'), '3.75 kg above trend. Correct?');
      expect(r.hint('76.55'), '3.75 kg below trend. Correct?');
    });

    test('in lbs the same 2 kg', () {
      final r = lbs(177);
      expect(r.hint('181.41'), isNull);
      expect(r.hint('181.42'), '4.42 lbs above trend. Correct?');
    });

    test('without a trend from 250 kg or 550 lbs', () {
      expect(kg().hint('80.45'), isNull);
      expect(kg().hint('249.99'), isNull);
      expect(kg().hint('250'), '250.00 kg. Correct?');
      expect(kg().hint('453.0'), '453.00 kg. Correct?');
      expect(lbs().hint('549.99'), isNull);
      expect(lbs().hint('550'), '550.00 lbs. Correct?');
    });

    test('impossible values name the range', () {
      const range = 'Enter 20.00 to 500.00 kg';
      expect(kg(80).hint('800.45'), range);
      expect(kg(80).hint('8045'), range);
      expect(kg(80).hint('8.04'), range);
      expect(kg(80).hint('8.0.4'), range);
      expect(kg(80).hint('80.456'), tooManyDecimalsHint);
      expect(lbs().hint('2000'), 'Enter 44.10 to 1102.31 lbs');
    });

    test('an unfinished number only after Done', () {
      expect(kg(80).hint(''), isNull);
      expect(kg(80).hint('8'), isNull);
      expect(kg(80).hint('8', submitted: true), 'Enter 20.00 to 500.00 kg');
    });

    test('with the decimal separator of the setting', () {
      decimalSeparatorNotifier.value = DecimalSeparator.comma;
      expect(kg(80.3).hint('84,05'), '3,75 kg above trend. Correct?');
      expect(kg(80.3).label(8045), '80,45 kg');
      expect(kg(80.3).hint('800,45'), 'Enter 20,00 to 500,00 kg');
    });
  });
}
