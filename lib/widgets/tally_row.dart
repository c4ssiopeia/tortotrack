import 'package:flutter/material.dart';
import '../database/tally_models.dart';
import '../src/theme.dart';
import 'step_button.dart';
import 'today_palette.dart';

/// Text next to the tally dots (Lastenheft "Today": "1 of 3 × 1 tbsp").
///
/// Every category with a number uses the same form, limit 0 included (owner
/// playtest v0.6.0) and goals too (owner decision v0.7: no "at least", no
/// "Goal" tag), so all rows read alike:
/// - with a number: "1 of 3 × 1 tbsp", "0 of 0 × 500 ml beer"; a count above
///                  it stays visible as the number ("4 of 3", "1 of 0"),
///                  plus the over-limit colour or the goal check
/// - just count:    "2 × 250 ml · no limit"
/// An empty unit drops the " × unit" part ("3 of 2", "2 · no limit").
String tallyLabel({required int count, required int? limit, required String unit}) {
  final per = unit.isEmpty ? '' : ' × $unit';
  if (limit == null) return '$count$per · no limit';
  return '$count of $limit$per';
}

/// How each dot is drawn: filled (fine), filled over limit, or an empty slot
/// up to the daily number.
enum TallyDot { inLimit, overLimit, empty }

/// Up to this many slots are drawn as dots; more become one bar ([_TallyBar]).
const int maxTallyDots = 10;

/// Dots for one row: one per tally of the daily number (empty if not used)
/// plus one per tally above it. A goal has no "over", so those stay normal.
List<TallyDot> tallyDots(int count, int? limit,
    {TallyKind kind = TallyKind.limit}) {
  final slots = count > (limit ?? 0) ? count : (limit ?? 0);
  return [
    for (var k = 0; k < slots; k++)
      if (k >= count)
        TallyDot.empty
      else if (isOverLimit(k + 1, limit, kind: kind))
        TallyDot.overLimit
      else
        TallyDot.inLimit,
  ];
}

/// One category line in the "Tally" card: name + chevron, dots, label, − and +.
///
/// Also used by the List's day sheet (v0.6.1). For an archived category
/// (only shown there, for a day that has its tallies) [onEdit] is `null`:
/// the name is not tappable and shows "· archived" instead of the chevron.
/// The day sheet hides the chevron ([showChevron] false, owner decision E29:
/// extra symbols there are noise); its names stay tappable.
class TallyRow extends StatelessWidget {
  const TallyRow({
    super.key,
    required this.category,
    required this.count,
    required this.onEdit,
    required this.onAdd,
    required this.onRemove,
    this.showChevron = true,
  });

  final TallyCategory category;
  final int count;
  /// Opens the category sheet; `null` = name not tappable (archived).
  final VoidCallback? onEdit;
  /// `null` for both = read-only row without − and + (an archived category
  /// on the logical today in the day sheet); the label still shows the count.
  final VoidCallback? onAdd;
  final VoidCallback? onRemove;

  /// Chevron after a tappable name (Today: yes; day sheet: no, E29).
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final pal = TodayPalette.of(context);
    final limit = category.dailyLimit;
    final over = isOverLimit(count, limit, kind: category.kind);
    final reached = isGoalReached(count, limit, category.kind);
    final label = tallyLabel(count: count, limit: limit, unit: category.unit);
    final name = category.name;

    // Minimum, not fixed: the row grows with a large system font.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: onEdit != null,
              label: onEdit != null ? 'Edit $name' : name,
              value: over
                  ? '$label, over limit'
                  : (reached ? '$label, goal reached' : label),
              excludeSemantics: true,
              child: InkWell(
                key: Key('tallyEdit-${category.id}'),
                onTap: onEdit,
                borderRadius: BorderRadius.circular(8),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(children: [
                          TextSpan(text: '$name '),
                          if (onEdit != null && showChevron)
                            WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Icon(Icons.chevron_right,
                                    size: 20, color: c.textMuted))
                          else if (category.archived)
                            TextSpan(
                                text: '· archived',
                                style: TextStyle(
                                    color: c.textMuted,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w400)),
                        ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: c.text),
                      ),
                      const SizedBox(height: 6),
                      _TallyStatus(
                        category: category,
                        count: count,
                        label: label,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (onAdd != null || onRemove != null) ...[
          // Visible gap 6 px: 4 px + 2 px tap margin of the 44 px button.
          const SizedBox(width: 4),
          StepButton(
            key: Key('tallyMinus-${category.id}'),
            glyph: '−',
            semanticLabel: '$name: remove tally',
            onPressed: count > 0 ? onRemove : null,
            background: Colors.transparent,
            foreground: count > 0 ? c.textMuted : pal.minusDisabled,
            size: 44,
            fontSize: 22,
          ),
          // Visible gap 6 px: 3 px + 2 px + 1 px tap margins.
          const SizedBox(width: 3),
          StepButton(
            key: Key('tallyPlus-${category.id}'),
            glyph: '+',
            semanticLabel: '$name: add tally',
            onPressed: onAdd,
            background: pal.plusButton,
            foreground: pal.onPlusButton,
          ),
          ],
        ],
      ),
    );
  }
}

/// Second line of a row: dots (or a bar), the label, and a check for a
/// reached goal.
///
/// The numbers matter most, so the label gets its full width first and the
/// dots use what is left. More than [maxTallyDots] slots, or too little room
/// (narrow phone, large font), turn the dots into one short bar; without room
/// for that, the label stands alone.
class _TallyStatus extends StatelessWidget {
  const _TallyStatus({
    required this.category,
    required this.count,
    required this.label,
  });

  final TallyCategory category;
  final int count;
  final String label;

  static const double _dotWidth = 14;
  static const double _dotGap = 4;
  static const double _labelGap = 8;
  static const double _maxBarWidth = 72;
  static const double _minBarWidth = 24;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final limit = category.dailyLimit;
    final over = isOverLimit(count, limit, kind: category.kind);
    final reached = isGoalReached(count, limit, category.kind);
    final dots = tallyDots(count, limit, kind: category.kind);
    final style = TextStyle(
      fontSize: 13,
      // Mockup uses the link/alert colour for the text (better contrast than
      // the dot colour).
      color: over ? c.link : (reached ? c.towardGoal : c.textMuted),
    );
    final scaler = MediaQuery.textScalerOf(context);
    final checkSize = scaler.scale(12);

    return LayoutBuilder(builder: (context, box) {
      final painter = TextPainter(
        text: TextSpan(
          text: label,
          style: DefaultTextStyle.of(context).style.merge(style).merge(
              MediaQuery.boldTextOf(context)
                  ? const TextStyle(fontWeight: FontWeight.bold)
                  : null),
        ),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final textWidth = painter.width.ceilToDouble() +
          (reached ? _dotGap + checkSize : 0);
      painter.dispose();
      final room = box.maxWidth - textWidth - _labelGap;
      final dotsWidth = dots.length * (_dotWidth + _dotGap) - _dotGap;

      final Widget? marks;
      if (dots.isEmpty) {
        // Limit 0 or just count at 0 tallies: the label starts at the name's
        // left edge instead of after an empty gap.
        marks = null;
      } else if (dots.length <= maxTallyDots && dotsWidth <= room) {
        marks = Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, d) in dots.indexed) ...[
            if (i > 0) const SizedBox(width: _dotGap),
            Container(
              width: _dotWidth,
              height: 8,
              decoration: BoxDecoration(
                color: _color(c, d),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ],
        ]);
      } else if (room >= _minBarWidth) {
        marks = _TallyBar(
            dots: dots, width: room < _maxBarWidth ? room : _maxBarWidth);
      } else {
        marks = null;
      }

      return Row(children: [
        if (marks != null) ...[marks, const SizedBox(width: _labelGap)],
        Flexible(
          child: Text(
            label,
            key: Key('tallyLabel-${category.id}'),
            // Two lines only happen with a large system font, or with the
            // longest unit on a 320 dp phone.
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        if (reached) ...[
          const SizedBox(width: _dotGap),
          // The cue besides the colour; "goal reached" is read out by the row.
          CustomPaint(
            key: Key('tallyCheck-${category.id}'),
            size: Size.square(checkSize),
            painter: _CheckPainter(c.towardGoal),
          ),
        ],
      ]);
    });
  }
}

Color _color(TortoColors c, TallyDot d) => switch (d) {
      TallyDot.inLimit => c.tallyInLimit,
      TallyDot.overLimit => c.tallyOverLimit,
      TallyDot.empty => c.tallyEmpty,
    };

/// The dots as one bar, filled in proportion: used tallies, tallies over the
/// limit, free slots.
class _TallyBar extends StatelessWidget {
  const _TallyBar({required this.dots, required this.width});

  final List<TallyDot> dots;
  final double width;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return ClipRRect(
      key: const Key('tallyBar'),
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: width,
        height: 8,
        child: Row(children: [
          for (final d in TallyDot.values)
            if (dots.where((x) => x == d).length case final n when n > 0)
              Expanded(
                flex: n,
                child: ColoredBox(
                    color: _color(c, d), child: const SizedBox.expand()),
              ),
        ]),
      ),
    );
  }
}

/// Small check mark, drawn (the app bundles no icon font that goldens could
/// rely on).
class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.drawPath(
      Path()
        ..moveTo(s * 0.10, s * 0.55)
        ..lineTo(s * 0.38, s * 0.82)
        ..lineTo(s * 0.90, s * 0.20),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.16
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.color != color;
}
