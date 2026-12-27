import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../database/tally_models.dart';
import '../src/tally_presets.dart' show TallyRules;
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
///                  plus the red colour or the check
/// - just count:    "2 × 250 ml · no limit"
/// An empty unit drops the " × unit" part ("3 of 2", "2 · no limit").
String tallyLabel({required int count, required int? limit, required String unit}) {
  final per = unit.isEmpty ? '' : ' × $unit';
  if (limit == null) return '$count$per · no limit';
  return '$count of $limit$per';
}

/// How each slot is drawn. A tally is filled, a slot without one is an
/// outline, so they differ without colour too. The order is the order of the
/// slots in a row.
enum TallyDot {
  /// One tally: filled green.
  used,

  /// Tally above the limit: filled in the over-limit colour.
  overLimit,

  /// Slot without a tally, nothing wrong with that: green outline.
  free,

  /// Tally missing for a goal on a logged day: outline in the over-limit
  /// colour.
  missing,
}

/// Up to this many slots are drawn as dots; more become one bar ([_TallyBar]).
const int maxTallyDots = 10;

/// Dots for one row: one per slot of the daily number plus one per tally above
/// it. A goal has no "over", so those stay normal. Before anything is logged
/// ([dayLogged] false) nothing counts as missing.
List<TallyDot> tallyDots(int count, int? limit,
    {TallyKind kind = TallyKind.limit, bool dayLogged = true}) {
  final slots = count > (limit ?? 0) ? count : (limit ?? 0);
  final below = dayLogged && isBelowGoal(count, limit, kind);
  return [
    for (var k = 0; k < slots; k++)
      if (k >= count)
        below ? TallyDot.missing : TallyDot.free
      else if (isOverLimit(k + 1, limit, kind: kind))
        TallyDot.overLimit
      else
        TallyDot.used,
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
    required this.dayLogged,
    required this.onEdit,
    required this.onAdd,
    required this.onRemove,
    this.showChevron = true,
  });

  final TallyCategory category;
  final int count;

  /// Whether anything was logged that day ([isDayLogged]). Only then does a
  /// limit of 0 get its check and a goal below its number turn red, so a fresh
  /// morning looks neither finished nor wrong.
  final bool dayLogged;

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
    final within = dayLogged && isWithinLimit(count, limit, category.kind);
    final below = dayLogged && isBelowGoal(count, limit, category.kind);
    final label = tallyLabel(count: count, limit: limit, unit: category.unit);
    final name = category.name;
    final canAdd = count < TallyRules.maxCountPerDay;

    // Minimum, not fixed: the row grows with a large system font.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: onEdit != null,
              label: onEdit != null ? 'Edit $name' : name,
              value: [
                label,
                if (over) 'over limit',
                if (reached) 'goal reached',
                if (within) 'within limit',
                if (below) 'below goal',
              ].join(', '),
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
                        dayLogged: dayLogged,
                        full: reached || (within && count == limit),
                        bad: over || below,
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
            onPressed: canAdd ? onAdd : null,
            background: canAdd ? pal.plusButton : pal.plusButtonDisabled,
            foreground: canAdd ? pal.onPlusButton : pal.minusDisabled,
          ),
          ],
        ],
      ),
    );
  }
}

/// Second line of a row: dots (or a bar), the label, and a check for a
/// reached goal or a limit that is exactly used up.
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
    required this.dayLogged,
    required this.full,
    required this.bad,
  });

  final TallyCategory category;
  final int count;
  final String label;

  final bool dayLogged;

  /// Goal reached (or passed) or limit exactly used up: check after the label.
  final bool full;

  /// Too much for a limit or too little for a goal: label in the alert colour.
  final bool bad;

  static const double _dotWidth = 14;
  static const double _dotGap = 4;
  static const double _labelGap = 8;
  static const double _maxBarWidth = 72;
  static const double _minBarWidth = 24;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final dots = tallyDots(count, category.dailyLimit,
        kind: category.kind, dayLogged: dayLogged);
    final style = TextStyle(
      fontSize: 13,
      // Mockup uses the link/alert colour for the text (better contrast than
      // the dot colour).
      color: bad
          ? c.link
          : (category.justCount ? c.textMuted : c.towardGoal),
    );
    final scaler = MediaQuery.textScalerOf(context);
    final checkSize = scaler.scale(12);

    return LayoutBuilder(builder: (context, box) {
      final maxLines = scaler.scale(1) > 1 ? 3 : 2;
      Size measure(String text, {double maxWidth = double.infinity}) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: DefaultTextStyle.of(context).style.merge(style).merge(
                MediaQuery.boldTextOf(context)
                    ? const TextStyle(fontWeight: FontWeight.bold)
                    : null),
          ),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: maxLines,
        )..layout(maxWidth: maxWidth);
        final size = painter.size;
        painter.dispose();
        return size;
      }

      // The check's room is always reserved, here and in the row below, so that
      // its appearing never turns the dots into a bar or wraps the label anew.
      final checkRoom = category.justCount ? 0.0 : _dotGap + checkSize;
      final textWidth = measure(label).width.ceilToDouble() + checkRoom;
      // "1" is narrower than "0", the widest digit, and 9 narrower than 10:
      // without this height a label that just fits with one count would wrap
      // with the next. Two digits cover every count up to the highest.
      final minHeight = measure(
        label.replaceFirst('$count', '0' * math.max(2, '$count'.length)),
        maxWidth: math.max(0, box.maxWidth - checkRoom),
      ).height;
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
              decoration: _decoration(c, d),
            ),
          ],
        ]);
      } else if (room >= _minBarWidth) {
        marks = _TallyBar(
            dots: dots, width: room < _maxBarWidth ? room : _maxBarWidth);
      } else {
        marks = null;
      }

      return ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Row(children: [
          if (marks != null) ...[marks, const SizedBox(width: _labelGap)],
          Flexible(
            child: Text(
              label,
              key: Key('tallyLabel-${category.id}'),
              // More than one line only happens with a large system font, or
              // with the longest unit on a 320 dp phone.
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          if (!category.justCount) ...[
            const SizedBox(width: _dotGap),
            // The cue besides the colour; the row reads it out as text.
            SizedBox.square(
              dimension: checkSize,
              child: full
                  ? CustomPaint(
                      key: Key('tallyCheck-${category.id}'),
                      painter: _CheckPainter(c.towardGoal),
                    )
                  : null,
            ),
          ],
        ]),
      );
    });
  }
}

/// A slot is either filled or, without a tally, only outlined.
BoxDecoration _decoration(TortoColors c, TallyDot d) {
  final color = switch (d) {
    TallyDot.used || TallyDot.free => c.tallyInLimit,
    TallyDot.overLimit || TallyDot.missing => c.tallyOverLimit,
  };
  final filled = d == TallyDot.used || d == TallyDot.overLimit;
  return BoxDecoration(
    color: filled ? color : null,
    border: filled ? null : Border.all(color: color, width: 1.5),
    borderRadius: BorderRadius.circular(4),
  );
}

/// The dots as one bar: the tallies in green, then in proportion the rest
/// (over the limit, free or missing). With slots left the whole bar has their
/// outline and the green part covers its start.
class _TallyBar extends StatelessWidget {
  const _TallyBar({required this.dots, required this.width});

  final List<TallyDot> dots;
  final double width;

  /// Least width of a part, so that 21 of 20 still shows its red end.
  static const double _minPart = 8;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final used = dots.where((d) => d == TallyDot.used).length;
    final rest = dots.length - used;
    final restWidth = used == 0
        ? width
        : (width * rest / dots.length).clamp(_minPart, width - _minPart);
    // All slots after the used ones are of the same kind.
    final restLook = _decoration(c, dots.last);
    return ClipRRect(
      key: const Key('tallyBar'),
      borderRadius: BorderRadius.circular(4),
      child: DecoratedBox(
        decoration: BoxDecoration(
            border: restLook.border, borderRadius: BorderRadius.circular(4)),
        child: SizedBox(
          width: width,
          height: 8,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (used > 0)
              Expanded(
                child: ColoredBox(color: _decoration(c, TallyDot.used).color!),
              ),
            if (rest > 0)
              SizedBox(
                width: restWidth,
                child: ColoredBox(color: restLook.color ?? Colors.transparent),
              ),
          ]),
        ),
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
