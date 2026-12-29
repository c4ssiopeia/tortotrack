import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart' show DecimalSeparator;
import '../src/number_format.dart';
import '../src/theme.dart';
import 'step_button.dart';

/// kg ↔ lbs factor used everywhere in the app (storage is always kg).
const double kLbsPerKg = 2.20462;

/// Plausible range for a typed or stepped weight. Same bounds as the CSV
/// import (lib/src/csv_io.dart), so nothing can be entered that the app
/// itself would refuse to import again.
const double kMinWeightKg = 20;
const double kMaxWeightKg = 500;

/// Size of one −/+ step on the "Weight today" card, in hundredths of the
/// user's unit (kg or lbs): 5 = 0.05.
///
/// Owner decision E19 (playtest v0.6.0): the owner's scale measures in
/// 0.05 steps, so this overrides the Lastenheft's original ± 0.1. Kept as
/// an integer number of hundredths so stepping stays exact (no float drift).
const int weightStepHundredths = 5;

/// [weightStepHundredths] as text for labels, e.g. "0.05".
String get weightStepText =>
    formatNumber(weightStepHundredths / 100, decimals: 2);

/// "Weight today" card: text field + −/+ one step of
/// [weightStepHundredths] (mockup Today.dc.html; step size decision E19).
///
/// The field stays empty while there is no entry for today. Values are shown
/// and stepped in the user's unit (kg or lbs) with their decimal separator;
/// [onSave] always receives kg.
class WeightTodayCard extends StatefulWidget {
  const WeightTodayCard({
    super.key,
    required this.todayKg,
    required this.fallbackKg,
    required this.useLbs,
    required this.separator,
    required this.onSave,
    this.label = 'Weight today',
    this.fieldKey = const Key('weightTodayField'),
    this.inlineErrors = false,
  });

  /// Caption above the field ("Weight" in the List's day sheet).
  final String label;

  /// Key of the text field (tests find the field by it).
  final Key fieldKey;

  /// Show range/format errors as red text under the card instead of a
  /// snackbar. The day sheet needs this: a snackbar would appear behind
  /// the modal sheet.
  final bool inlineErrors;

  /// Today's stored weight, `null` = no entry yet (field stays empty).
  final double? todayKg;

  /// Most recent earlier weight. −/+ on an empty field start from here, so a
  /// typical day is "tap − once" instead of typing the whole number.
  final double? fallbackKg;
  final bool useLbs;

  /// Current decimal separator setting. The text itself is formatted via
  /// `formatNumber`; this field only tells the card to re-format when the
  /// setting changes.
  final DecimalSeparator separator;
  final Future<void> Function(double kg) onSave;

  /// Text shown for [kg] in the user's unit: always two decimals ("81.40",
  /// "79.95") with the user's decimal separator, like every other weight in
  /// the app since v0.5.1 (`formatWeight`) and as 0.05 steps need.
  static String fieldText(double kg, bool useLbs) =>
      formatNumber(useLbs ? kg * kLbsPerKg : kg, decimals: 2);

  /// Parses user input with '.' or ',' as decimal separator; `null` if it is
  /// not a number.
  static double? parse(String text) {
    final t = text.trim().replaceAll(',', '.');
    if (t.isEmpty) return null;
    return double.tryParse(t);
  }

  @override
  State<WeightTodayCard> createState() => _WeightTodayCardState();
}

class _WeightTodayCardState extends State<WeightTodayCard> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  /// Error under the card when [WeightTodayCard.inlineErrors] is on.
  String? _errorText;

  String get _unit => widget.useLbs ? 'lbs' : 'kg';

  @override
  void initState() {
    super.initState();
    _showStored();
    // Typing is committed when the field loses focus (e.g. tapping
    // elsewhere), not only on the keyboard's "done" key.
    _focus.addListener(() {
      // Focus changes are delivered asynchronously and may arrive after the
      // card was removed.
      if (!mounted) return;
      if (!_focus.hasFocus) _commitTyped();
      setState(() {}); // focus ring colour
    });
  }

  @override
  void didUpdateWidget(WeightTodayCard old) {
    super.didUpdateWidget(old);
    // Never overwrite what the user is typing right now.
    if (!_focus.hasFocus &&
        (old.todayKg != widget.todayKg ||
            old.useLbs != widget.useLbs ||
            old.separator != widget.separator)) {
      _showStored();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _showStored() {
    final kg = widget.todayKg;
    _controller.text =
        kg == null ? '' : WeightTodayCard.fieldText(kg, widget.useLbs);
  }

  double _toKg(double v) => widget.useLbs ? v / kLbsPerKg : v;

  Future<void> _save(double displayValue) async {
    final kg = _toKg(displayValue);
    if (kg < kMinWeightKg || kg > kMaxWeightKg) {
      _error();
      return;
    }
    _controller.text = WeightTodayCard.fieldText(kg, widget.useLbs);
    if (_errorText != null) setState(() => _errorText = null);
    try {
      await widget.onSave(kg);
    } catch (_) {
      // Database errors must not vanish silently; show the stored value
      // again so the field never claims a weight that was not saved.
      if (!mounted) return;
      _showStored();
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('Could not save the weight. Please try again.')));
    }
  }

  void _error() {
    final lo = WeightTodayCard.fieldText(
        kMinWeightKg.toDouble(), widget.useLbs);
    final hi = WeightTodayCard.fieldText(
        kMaxWeightKg.toDouble(), widget.useLbs);
    final text = 'Enter a weight between $lo and $hi $_unit.';
    if (widget.inlineErrors) {
      setState(() => _errorText = text);
      return;
    }
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));
  }

  void _commitTyped() {
    final text = _controller.text;
    if (text.trim().isEmpty) {
      // Clearing the field does not delete today's entry (that stays a
      // deliberate action: "Delete" in the List's day sheet); just show the
      // stored value again.
      _showStored();
      return;
    }
    final v = WeightTodayCard.parse(text);
    if (v == null) {
      _error();
      return;
    }
    final stored = widget.todayKg;
    // Unchanged value (e.g. focus moved away, or "81.4" typed for a stored
    // 81.40) must not write the DB again; compared in hundredths of the
    // displayed unit.
    if (stored != null) {
      final shown = widget.useLbs ? stored * kLbsPerKg : stored;
      if ((shown * 100).round() == (v * 100).round()) {
        _showStored();
        return;
      }
    }
    _save(v);
  }

  /// Start value for −/+: typed number, else today's, else the last weight.
  double? get _base {
    final typed = WeightTodayCard.parse(_controller.text);
    if (typed != null) return typed;
    final kg = widget.todayKg ?? widget.fallbackKg;
    if (kg == null) return null;
    return widget.useLbs ? kg * kLbsPerKg : kg;
  }

  /// One −/+ tap: [direction] is -1 or +1 step of [weightStepHundredths].
  void _step(int direction) {
    final base = _base;
    if (base == null) return;
    // Work in whole hundredths so 79.95 + 0.05 = 80.00 exactly (no float
    // drift); a typed value like 81.43 is rounded to hundredths first.
    _save(((base * 100).round() + direction * weightStepHundredths) / 100);
  }

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final canStep = widget.todayKg != null ||
        widget.fallbackKg != null ||
        WeightTodayCard.parse(_controller.text) != null;
    // The number and its unit share one line height. A text field and a text
    // inherit different ones, so their baselines would not match.
    final valueStyle = TextStyle(
        fontSize: 18,
        height: 1.5,
        fontWeight: FontWeight.w600,
        color: c.text);
    final card = Container(
      decoration: BoxDecoration(
          color: c.card, borderRadius: BorderRadius.circular(18)),
      // Mockup padding 8 10 8 16. Right 9 because StepButton adds 1 px tap
      // margin; bottom 6 because the field's touch box adds 2 px.
      padding: const EdgeInsets.fromLTRB(16, 8, 9, 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Text(widget.label,
                      style: TextStyle(fontSize: 14, color: c.textMuted)),
                ),
                // Mockup gap 5 px; the field's 48 px touch box adds 2 px.
                const SizedBox(height: 3),
                Row(
                  children: [
                    // Mockup field is 92 × 44 px. The text field itself is
                    // 48 px high (minimum tap target) and the visible 44 px
                    // box is drawn behind it, centred.
                    SizedBox(
                      width: 92,
                      height: 48,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            top: 2,
                            bottom: 2,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: c.card,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: _focus.hasFocus
                                        ? c.focus
                                        : c.outline,
                                    width: _focus.hasFocus ? 2 : 1),
                              ),
                            ),
                          ),
                          Semantics(
                            label: '${widget.label} in $_unit',
                            child: TextField(
                              key: widget.fieldKey,
                              controller: _controller,
                              focusNode: _focus,
                              textAlign: TextAlign.right,
                              textAlignVertical: TextAlignVertical.center,
                              expands: true,
                              maxLines: null,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              textInputAction: TextInputAction.done,
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                    RegExp(r'[0-9.,]')),
                                LengthLimitingTextInputFormatter(6),
                              ],
                              style: valueStyle,
                              cursorColor: c.text,
                              onChanged: (_) => setState(() {}),
                              onSubmitted: (_) => _focus.unfocus(),
                              decoration: const InputDecoration(
                                isDense: true,
                                border: InputBorder.none,
                                contentPadding:
                                    EdgeInsets.symmetric(horizontal: 10),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ExcludeSemantics(child: Text(_unit, style: valueStyle)),
                  ],
                ),
              ],
            ),
          ),
          StepButton(
            glyph: '−',
            semanticLabel: 'Lower weight by $weightStepText $_unit',
            onPressed: canStep ? () => _step(-1) : null,
            background: c.control,
            foreground: c.text,
          ),
          // 8 px visible gap: 6 px here + 1 px tap margin on each button.
          const SizedBox(width: 6),
          StepButton(
            glyph: '+',
            semanticLabel: 'Raise weight by $weightStepText $_unit',
            onPressed: canStep ? () => _step(1) : null,
            background: c.control,
            foreground: c.text,
          ),
        ],
      ),
    );
    final error = _errorText;
    if (error == null) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        card,
        const SizedBox(height: 6),
        Semantics(
          liveRegion: true,
          child: Text(error,
              key: const Key('weightInlineError'),
              style: TextStyle(fontSize: 13, color: c.awayFromGoal)),
        ),
      ],
    );
  }
}
