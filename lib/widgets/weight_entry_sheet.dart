// Bottom sheet "Today's weight" (design F, 0.7.2): one large number field,
// a line for hints, and Save directly above the phone's own keyboard.
//
// The sheet writes nothing. It only returns what the user decided with Save
// (or Done / Enter) or "Remove weight"; closing it in any other way returns
// `null`, so leaving can never save or delete.
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart' show DecimalSeparator, decimalSeparatorNotifier;
import '../src/text_measure.dart';
import '../src/theme.dart';
import '../src/weight_input.dart';
import 'today_palette.dart';
import 'weight_today_card.dart' show WeightTodayCard;

const String weightSheetTitle = "Today's weight";
const String removeWeightText = 'Remove weight';

/// What the user decided in the sheet.
sealed class WeightDecision {
  const WeightDecision();
}

class SaveWeight extends WeightDecision {
  const SaveWeight(this.kg);
  final double kg;
}

class RemoveWeight extends WeightDecision {
  const RemoveWeight();
}

/// Opens the sheet. [storedKg] is the weight to edit, `null` = none yet.
/// [area] is the weight area on Today: the sheet never ends in the middle of
/// it but covers it completely.
Future<WeightDecision?> showWeightEntrySheet(
  BuildContext context, {
  required double? storedKg,
  required WeightRules rules,
  Rect? area,
}) {
  final c = TortoColors.of(context);
  final dark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<WeightDecision>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: dark ? c.card : c.background,
    // Same scrim as the other sheets (mockup rgba(20, 18, 16, 0.55)).
    barrierColor: const Color(0x8C141210),
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      side: dark ? BorderSide(color: c.outline) : BorderSide.none,
    ),
    builder: (_) =>
        WeightEntrySheet(storedKg: storedKg, rules: rules, area: area),
  );
}

/// Sheet content; public so tests can find it.
class WeightEntrySheet extends StatefulWidget {
  const WeightEntrySheet({
    super.key,
    required this.storedKg,
    required this.rules,
    this.area,
  });

  final double? storedKg;
  final WeightRules rules;
  final Rect? area;

  @override
  State<WeightEntrySheet> createState() => _WeightEntrySheetState();
}

class _WeightEntrySheetState extends State<WeightEntrySheet> {
  late final TextEditingController _controller;
  final _focus = FocusNode();
  late final WeightInputFormatter _formatter = WeightInputFormatter(
    largestWithoutPoint: widget.rules.largestWithoutPoint,
    separator: decimalSeparatorNotifier.value == DecimalSeparator.comma
        ? ','
        : '.',
  );

  /// Done was pressed on a value that cannot be saved.
  bool _submitted = false;

  /// A decision was made; a second tap must not close the page below.
  bool _closing = false;

  String get _text => _controller.text;
  bool get _removing => widget.storedKg != null && _text.isEmpty;

  @override
  void initState() {
    super.initState();
    final kg = widget.storedKg;
    final text = kg == null
        ? ''
        : WeightTodayCard.fieldText(kg, widget.rules.useLbs);
    // All of it marked: the next digit starts a new number.
    _controller = TextEditingController.fromValue(
      TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: 0, extentOffset: text.length),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _close([WeightDecision? decision]) {
    if (_closing || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _closing = true;
    Navigator.of(context).pop(decision);
  }

  /// Save, and the keyboard's Done / Enter. Never removes a weight.
  void _save() {
    final value = widget.rules.valid(_text);
    if (value != null) {
      _close(SaveWeight(widget.rules.toKg(value)));
    } else if (_text.isNotEmpty) {
      setState(() => _submitted = true);
    }
  }

  void _focusEnd() {
    _controller.selection = TextSelection.collapsed(offset: _text.length);
    if (_focus.hasFocus) {
      // Focused, but the back gesture may have put the keyboard away.
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } else {
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The keyboard, or the system's bottom bar while there is no keyboard.
    final bottom = media.viewInsets.bottom + media.padding.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        label: weightSheetTitle,
        explicitChildNodes: true,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _extraHeight(media.size.height - bottom)),
          duration: media.disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 150),
          builder: (context, extra, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Large text on a small phone: this part scrolls (the field
              // comes into view by itself), the hint and Save stay.
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _title(context),
                      SizedBox(height: 3 + extra / 2),
                      _field(context),
                    ],
                  ),
                ),
              ),
              _hint(context, extra / 2),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: _button(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Height at normal text size (design F).
  static const double _baseHeight = 216;

  /// Extra height that lets the sheet cover the weight area completely if its
  /// edge would otherwise cut through it. [bottom] is the sheet's lower edge.
  double _extraHeight(double bottom) {
    final area = widget.area;
    // With large text the sheet is taller than this and needs its room.
    if (area == null || MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return 0;
    }
    final top = bottom - _baseHeight;
    return top > area.top && top < area.bottom ? top - area.top : 0;
  }

  Widget _title(BuildContext context) {
    final c = TortoColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 7, 14, 0),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                weightSheetTitle,
                style: TextStyle(
                  fontFamily: TortoFonts.heading,
                  fontWeight: FontWeight.w700,
                  fontSize: 22,
                  color: c.text,
                ),
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'Close',
            excludeSemantics: true,
            onTap: _close,
            child: InkWell(
              key: const Key('weightSheetClose'),
              onTap: _close,
              borderRadius: BorderRadius.circular(24),
              child: SizedBox.square(
                dimension: 48,
                child: Center(
                  child: CustomPaint(
                    size: const Size.square(14),
                    painter: _CrossPainter(c.text),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const double _fieldGap = 12;

  Widget _field(BuildContext context) {
    final c = TortoColors.of(context);
    final rules = widget.rules;
    TextStyle number(double size) => TextStyle(
      fontFamily: TortoFonts.heading,
      fontWeight: FontWeight.w700,
      fontSize: size,
      height: 1.2,
      color: c.text,
    );
    TextStyle unit(double size) => number(
      size * 0.62,
    ).copyWith(fontWeight: FontWeight.w600, color: c.textMuted);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scale = MediaQuery.textScalerOf(context).scale(38) / 38;
          final width = math.min(
            constraints.maxWidth,
            270.0 * math.max(1.0, scale),
          );
          Size measure(String text, TextStyle style) => measureText(
            context,
            text,
            style,
            textScaler: TextScaler.noScaling,
          );
          // Large text grows only as far as the longest number still fits.
          final room = width - 32;
          final widest =
              measure('8888.88', number(38)).width +
              _fieldGap +
              measure(rules.unit, unit(38)).width;
          final size = 38.0 * math.min(math.max(1.0, scale), room / widest);

          final numberWidth = measure(_text, number(size)).width;
          final unitWidth = measure(rules.unit, unit(size)).width;
          // Number and unit are centred together. The text field itself reaches
          // to the left edge, so there is room to tap and to paste.
          final right = math.max(
            16.0,
            (width - numberWidth - _fieldGap - unitWidth) / 2,
          );
          return Center(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: _focusEnd,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? c.background
                      : c.card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.outline, width: 1.5),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints.tightFor(
                    width: width,
                  ).copyWith(minHeight: 62),
                  child: Center(
                    heightFactor: 1,
                    child: MediaQuery.withNoTextScaling(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Semantics(
                              label: '$weightSheetTitle in ${rules.unit}',
                              child: TextField(
                                key: const Key('weightEntryField'),
                                controller: _controller,
                                focusNode: _focus,
                                autofocus: true,
                                textAlign: TextAlign.right,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                textInputAction: TextInputAction.done,
                                inputFormatters: [_formatter],
                                style: number(size),
                                cursorColor: c.text,
                                cursorWidth: 2.5,
                                onChanged: (_) =>
                                    setState(() => _submitted = false),
                                // Replaces the default, which would close the
                                // keyboard even if nothing can be saved.
                                onEditingComplete: _save,
                                decoration: const InputDecoration(
                                  isCollapsed: true,
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.only(
                                    left: 12,
                                    top: 6,
                                    bottom: 6,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: _fieldGap - 4),
                          ExcludeSemantics(
                            child: Text(rules.unit, style: unit(size)),
                          ),
                          SizedBox(width: right),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Line between field and button. Its room is reserved, so a hint that
  /// appears moves nothing.
  Widget _hint(BuildContext context, double extra) {
    final c = TortoColors.of(context);
    final style = TextStyle(
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w600,
      color: c.link,
    );
    final text = widget.rules.hint(_text, submitted: _submitted);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth - 40;
        final reserved = [
          32.0,
          for (final longest in widget.rules.longestHints)
            measureText(
                  context,
                  longest,
                  style,
                  maxWidth: width,
                  maxLines: null,
                ).height +
                8,
        ].reduce(math.max);
        return Container(
          height: reserved + extra,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          alignment: Alignment.center,
          child: text == null
              ? null
              : Semantics(
                  liveRegion: true,
                  child: Text(
                    text,
                    key: const Key('weightEntryHint'),
                    textAlign: TextAlign.center,
                    style: style,
                  ),
                ),
        );
      },
    );
  }

  Widget _button(BuildContext context) {
    final c = TortoColors.of(context);
    final palette = TodayPalette.of(context);
    final value = widget.rules.valid(_text);
    final remove = _removing;
    final enabled = remove || value != null;
    final label = remove
        ? removeWeightText
        : (value == null ? 'Save' : 'Save ${widget.rules.label(value)}');
    final onTap = remove
        ? () => _close(const RemoveWeight())
        : (enabled ? _save : null);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: remove
            ? Colors.transparent
            : (enabled ? c.selection : palette.sheetControl),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: remove ? BorderSide(color: c.link, width: 2) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key(remove ? 'weightEntryRemove' : 'weightEntrySave'),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Center(
                heightFactor: 1,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: remove || !enabled
                        ? FontWeight.w600
                        : palette.selectedLabelWeight,
                    color: remove
                        ? c.link
                        : (enabled ? c.onSelection : c.textMuted),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CrossPainter extends CustomPainter {
  const _CrossPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset.zero, Offset(size.width, size.height), p);
    canvas.drawLine(Offset(size.width, 0), Offset(0, size.height), p);
  }

  @override
  bool shouldRepaint(_CrossPainter old) => old.color != color;
}
