// Today's weight on the Today screen (design F, 0.7.2):
// - nothing entered: a large yellow area "Enter today's weight";
// - entered: [−] 80.45 kg [+]; tapping the number opens the sheet.
// Both have the same height, so nothing below them jumps. Typing happens in
// weight_entry_sheet.dart. The List's day sheet has its own card
// (weight_today_card.dart).
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../main.dart' show DecimalSeparator;
import '../src/text_measure.dart';
import '../src/theme.dart';
import '../src/weight_input.dart';
import 'step_button.dart';
import 'today_palette.dart';
import 'weight_today_card.dart' show weightStepHundredths, weightStepText;

const String enterWeightText = "Enter today's weight";
const String weightNotChangedText =
    'Could not change the weight. Please try again.';

/// Dark ink on the yellow area, the same in light and dark mode.
const Color _ink = Color(0xFF2E2A26);

/// Opens the sheet; [area] is where the panel is on the screen.
typedef WeightEditor = void Function(Rect area);

class WeightTodayPanel extends StatefulWidget {
  const WeightTodayPanel({
    super.key,
    required this.kg,
    required this.loaded,
    required this.useLbs,
    required this.separator,
    required this.onEdit,
    required this.onSave,
  });

  /// Height at normal text size (design F).
  static const double minHeight = 85;

  /// Today's stored weight, `null` = none.
  final double? kg;

  /// Whether [kg] is known already. Before that the panel is an empty card,
  /// so a stored weight never flashes up as "Enter today's weight".
  final bool loaded;
  final bool useLbs;

  /// Only tells the panel to format again when the setting changes.
  final DecimalSeparator separator;
  final WeightEditor onEdit;

  /// Stores a weight changed by − or +.
  final Future<void> Function(double kg) onSave;

  @override
  State<WeightTodayPanel> createState() => _WeightTodayPanelState();
}

class _WeightTodayPanelState extends State<WeightTodayPanel> {
  /// Weight after a − or + that the database has not reported back yet, so
  /// that quick taps count from the number on the screen.
  double? _stepped;
  int _saving = 0;

  /// Whether − or + was used. Only then is the number a live region, so a
  /// screen reader speaks each new weight but not the one Today opens with.
  bool _announce = false;

  double? get _kg => _stepped ?? widget.kg;

  @override
  void didUpdateWidget(WeightTodayPanel old) {
    super.didUpdateWidget(old);
    if (_saving == 0 && old.kg != widget.kg) _stepped = null;
  }

  Future<void> _step(WeightRules rules, int direction) async {
    final kg = _kg;
    if (kg == null) return;
    final value = rules.fromKg(kg) + direction * weightStepHundredths;
    if (!rules.inRange(value)) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final next = rules.toKg(value);
    setState(() {
      _stepped = next;
      _announce = true;
    });
    _saving++;
    var failed = false;
    try {
      await widget.onSave(next);
    } catch (_) {
      failed = true;
      messenger?.showSnackBar(
        const SnackBar(content: Text(weightNotChangedText)),
      );
    }
    _saving--;
    if (!mounted || _saving > 0) return;
    if (failed || widget.kg == _stepped) setState(() => _stepped = null);
  }

  void _edit() {
    final box = context.findRenderObject()! as RenderBox;
    widget.onEdit(box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    // The design's smaller sizes for narrow phones.
    final narrow = MediaQuery.sizeOf(context).width < 390;
    final areaStyle = TextStyle(
      fontSize: narrow ? 18 : 20,
      height: 1.25,
      fontWeight: FontWeight.w600,
      color: _ink,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final number = _numberStyle(context, narrow);
        // Both looks are measured, whichever is shown: the height only depends
        // on the width and the text size.
        final height = [
          WeightTodayPanel.minHeight,
          measureText(
                context,
                enterWeightText,
                areaStyle,
                maxWidth: math.max(0, width - _areaLeft(narrow) - 16),
                maxLines: null,
              ).height +
              24,
          _captionHeight(context) +
              measureText(context, '0', number).height +
              _underlineRoom +
              2 * _cardPadding,
        ].reduce(math.max).ceilToDouble();
        final Widget child;
        if (!widget.loaded) {
          child = _surface(TortoColors.of(context).card);
        } else if (_kg case final kg?) {
          child = _card(context, kg, number);
        } else {
          child = _area(areaStyle, narrow);
        }
        return SizedBox(height: height, child: child);
      },
    );
  }

  static double _areaLeft(bool narrow) => narrow ? 74 : 78;
  static const double _cardPadding = 10;
  static const double _underlineRoom = 5;

  static Widget _surface(Color color, [Widget? child]) => Material(
    color: color,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: child,
  );

  Widget _area(TextStyle style, bool narrow) {
    return Semantics(
      button: true,
      label: enterWeightText,
      excludeSemantics: true,
      onTap: _edit,
      child: _surface(
        // The yellow of the design is the tab indicator's.
        TortoColors.of(context).tabIndicator,
        _FocusFrame(
          key: const Key('weightTodayEnter'),
          onTap: _edit,
          color: _ink,
          radius: 18,
          child: Stack(
            children: [
              const Positioned(
                left: 22,
                top: 0,
                bottom: 0,
                child: Center(
                  child: CustomPaint(
                    size: Size.square(40),
                    painter: _PlusDiscPainter(),
                  ),
                ),
              ),
              Positioned.fill(
                left: _areaLeft(narrow),
                right: 16,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(enterWeightText, style: style),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static TextStyle _captionStyle(Color color) =>
      TextStyle(fontSize: 14, height: 20 / 14, color: color);

  static double _captionHeight(BuildContext context) =>
      measureText(context, 'Weight today', _captionStyle(_ink)).height;

  static TextStyle _numberStyle(BuildContext context, bool narrow) => TextStyle(
    fontFamily: TortoFonts.heading,
    fontWeight: FontWeight.w700,
    fontSize: narrow ? 26 : 30,
    height: 1.2,
    color: TortoColors.of(context).text,
  );

  Widget _card(BuildContext context, double kg, TextStyle numberStyle) {
    final c = TortoColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final rules = WeightRules(useLbs: widget.useLbs);
    final value = rules.fromKg(kg);
    final number = rules.label(value);

    Widget step(String glyph, String verb, int direction) {
      final possible = rules.inRange(value + direction * weightStepHundredths);
      return StepButton(
        glyph: glyph,
        semanticLabel: '$verb weight by $weightStepText ${rules.unit}',
        onPressed: possible ? () => _step(rules, direction) : null,
        background: c.control,
        foreground: possible ? c.text : TodayPalette.of(context).minusDisabled,
        outline: dark ? c.outline : null,
        drawn: true,
      );
    }

    return _surface(
      c.card,
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15),
        child: Row(
          children: [
            step('−', 'Lower', -1),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                button: true,
                liveRegion: _announce,
                label: 'Weight today $number. Edit',
                onTapHint: 'edit',
                excludeSemantics: true,
                onTap: _edit,
                child: _FocusFrame(
                  key: const Key('weightTodayNumber'),
                  onTap: _edit,
                  color: c.focus,
                  radius: 12,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Scaled down rather than cut off with large text.
                      _fit(
                        _captionHeight(context),
                        Text('Weight today', style: _captionStyle(c.textMuted)),
                      ),
                      _fit(
                        measureText(context, '0', numberStyle).height +
                            _underlineRoom,
                        CustomPaint(
                          foregroundPainter: _DottedLinePainter(c.outline),
                          child: Padding(
                            padding: const EdgeInsets.only(
                              bottom: _underlineRoom,
                            ),
                            child: Text(number, style: numberStyle),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            step('+', 'Raise', 1),
          ],
        ),
      ),
    );
  }

  static Widget _fit(double height, Widget child) => SizedBox(
    height: height,
    child: FittedBox(fit: BoxFit.scaleDown, child: child),
  );
}

/// Ink well with a visible frame while it has the keyboard focus.
class _FocusFrame extends StatefulWidget {
  const _FocusFrame({
    super.key,
    required this.onTap,
    required this.color,
    required this.radius,
    required this.child,
  });

  final VoidCallback onTap;
  final Color color;
  final double radius;
  final Widget child;

  @override
  State<_FocusFrame> createState() => _FocusFrameState();
}

class _FocusFrameState extends State<_FocusFrame> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(widget.radius);
    final show =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: show ? Border.all(color: widget.color, width: 3) : null,
      ),
      child: InkWell(
        onTap: widget.onTap,
        onFocusChange: (f) => setState(() => _focused = f),
        focusColor: Colors.transparent,
        borderRadius: radius,
        child: widget.child,
      ),
    );
  }
}

/// White "+" on a dark disc (drawn: goldens load no icon for it).
class _PlusDiscPainter extends CustomPainter {
  const _PlusDiscPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final m = size.center(Offset.zero);
    canvas.drawCircle(m, size.width / 2, Paint()..color = _ink);
    final p = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(m - const Offset(7, 0), m + const Offset(7, 0), p);
    canvas.drawLine(m - const Offset(0, 7), m + const Offset(0, 7), p);
  }

  @override
  bool shouldRepaint(_PlusDiscPainter old) => false;
}

/// Dashes of 3 along the bottom edge, from the first to the last pixel.
class _DottedLinePainter extends CustomPainter {
  const _DottedLinePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const dash = 3.0;
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final count = math.max(2, ((size.width + 4) / 7).round());
    final period = (size.width - dash) / (count - 1);
    final y = size.height - 1;
    for (var i = 0; i < count; i++) {
      canvas.drawLine(Offset(i * period, y), Offset(i * period + dash, y), p);
    }
  }

  @override
  bool shouldRepaint(_DottedLinePainter old) => old.color != color;
}
