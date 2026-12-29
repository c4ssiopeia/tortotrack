// The turtle on the Today screen: body, shell, and inside the shell the trend
// weight, its change and an arrow in a small hexagon (one scute of the shell).
//
// ALL turtle geometry of the app lives in this file.
// A hand-drawn turtle may replace it later.
//
// HOW TO SWAP IN THE OWNER'S DRAWING
// ----------------------------------
// The turtle is drawn by [_TurtlePainter] on a 350 × 164 canvas. The canvas is
// not always that size: on narrow phones the shell gets shorter (the panel is
// never scaled as a whole, so the text stays readable), and with large system
// text the shell gets higher. [TurtleLayout] works out all positions.
// To replace the drawing:
//   1. Export it at 350 × 164 (or the same aspect ratio) as PNG or SVG,
//      without text, hexagon and arrow, e.g. `assets/turtle/turtle_light.png`
//      + `turtle_dark.png`, and list them under `flutter: assets:` in
//      pubspec.yaml. (SVG needs the flutter_svg package; ask the owner before
//      adding a dependency.)
//   2. In [TurtleShell.build] replace `CustomPaint(painter: _TurtlePainter(..))`
//      with `Image.asset(isDark ? '…dark.png' : '…light.png',
//      fit: BoxFit.fill)`. It fills the panel; on narrow phones and with large
//      text the drawing is then stretched a little instead of redrawn.
//   3. If the shell outline moves, adjust [TurtleLayout]: `centerX`,
//      `shellRight` and `shellBottom` for the place of the texts, and
//      `shellHalfWidthAt`, which keeps them inside the outline.
// Nothing outside this file needs to change.
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../src/text_measure.dart';
import '../src/theme.dart';
import '../src/weekly_trend.dart' show TrendDirection;

/// Colours used on top of / around the shell (literal mockup values).
abstract final class TurtleShellColors {
  /// Head, legs, tail (mockup #6F8F6B, both modes).
  static const body = Color(0xFF6F8F6B);
  static const eye = Color(0xFF2E2A26);

  /// Small seam at the top of the shell (mockup #3E6E58 / #4C8A6D).
  static const ridgeLight = Color(0xFF3E6E58);
  static const ridgeDark = Color(0xFF4C8A6D);

  /// Caption above the number (mockup #D5E3D8).
  static const caption = Color(0xFFD5E3D8);
  static const value = Color(0xFFFFFFFF);

  /// Change of the trend or the short note in its place. Always this colour
  /// (decision E15: the sign carries the direction, the shell stays calm).
  static const rate = Color(0xFFF7E3B5);

  /// Hexagon with the arrow. One arrow colour for every direction: the app
  /// does not judge whether losing or gaining is good.
  static const hexagonLight = Color(0xFF183C2D);
  static const hexagonDark = Color(0xFF245641);
  static const hexagonOutline = Color(0xFFF3F3F1);
  static const arrow = Color(0xFFE0B75C);
}

/// Font size of the trend weight, before it shrinks to fit.
const double trendNumberFontSize = 36;

/// Positions inside the panel in dp, for the given width and text size.
/// All texts are placed by their baseline, like in the mockup.
@immutable
class TurtleLayout {
  /// [availableWidth] is what the parent offers; [textScale] is the system
  /// text size (1 = normal).
  factory TurtleLayout({double availableWidth = fullWidth, double textScale = 1}) {
    final width = availableWidth.clamp(minWidth, fullWidth);
    // Extra room for large text; small text keeps the normal layout.
    final e = math.max(0.0, textScale - 1);
    final caption = 30 + 20 * e;
    final number = caption + 34 + 4 * e;
    final rate = number + 23 + 13 * e;
    final hexagon = rate + 27 + 5 * e;
    return TurtleLayout._(
      width: width,
      captionBaseline: caption,
      numberBaseline: number,
      rateBaseline: rate,
      hexagonY: hexagon,
      shellBottom: hexagon + 24,
    );
  }

  const TurtleLayout._({
    required this.width,
    required this.captionBaseline,
    required this.numberBaseline,
    required this.rateBaseline,
    required this.hexagonY,
    required this.shellBottom,
  });

  /// Panel width with the full-length shell.
  static const double fullWidth = 350;

  /// Below this the legs would meet; an even narrower parent gets the panel
  /// scaled down (no real phone is that narrow).
  static const double minWidth = 240;

  static const double shellLeft = 16;
  static const double shellTop = 6;
  static const double _fullShellWidth = 290;

  /// Widest trend weight inside the full-length shell.
  static const double _fullNumberWidth = 176;

  /// Room between a text and the shell outline on each side.
  static const double _textMargin = 8;

  final double width;
  final double captionBaseline;
  final double numberBaseline;
  final double rateBaseline;
  final double hexagonY;
  final double shellBottom;

  /// A text without hexagon below it sits a little lower.
  double get noteBaseline => rateBaseline + 8;

  /// How far caption and number move down when they stand alone, so that they
  /// sit in the middle of the shell: as much room above the capital letters
  /// of the caption (0.72 em high) as below the number.
  double aloneShift(double captionSize) =>
      (shellBottom - numberBaseline -
          (captionBaseline - 0.72 * captionSize - shellTop)) /
      2;

  Size get size => Size(width, shellBottom + 26);

  /// How much shorter than the full-length shell this one is.
  double get cut => fullWidth - width;

  double get shellRight => shellLeft + _shellWidth;
  double get _shellWidth => _fullShellWidth - cut;
  double get _shellScale => _shellWidth / _fullShellWidth;

  /// Middle of the shell; all texts and the hexagon are centred on it.
  double get centerX => shellLeft + _shellWidth / 2;

  /// Widest trend weight: the design limit, scaled with the shell.
  double get maxNumberWidth => _fullNumberWidth * _shellScale;

  // Control points of the shell curve (mockup: C16 76 76 6 161 6 on a shell
  // from y 6 to 200), stretched to the current height and length.
  double get _curveX => 85 * _shellScale;
  double get _curveY => shellTop + 70 * (shellBottom - shellTop) / 194;

  /// Outline of the shell.
  Path get shellPath => Path()
    ..moveTo(shellLeft, shellBottom)
    ..cubicTo(shellLeft, _curveY, centerX - _curveX, shellTop, centerX, shellTop)
    ..cubicTo(centerX + _curveX, shellTop, shellRight, _curveY, shellRight,
        shellBottom)
    ..close();

  /// Distance from [centerX] to the shell outline at height [y].
  double shellHalfWidthAt(double y) {
    if (y <= shellTop) return 0;
    if (y >= shellBottom) return _shellWidth / 2;
    // Right half of [shellPath] as a cubic with t from 0 (top) to 1 (bottom).
    // y grows with t, so halving the interval finds the t that belongs to y.
    var lo = 0.0;
    var hi = 1.0;
    for (var i = 0; i < 30; i++) {
      final t = (lo + hi) / 2;
      final u = 1 - t;
      final curveY = u * u * u * shellTop +
          3 * u * u * t * shellTop +
          3 * u * t * t * _curveY +
          t * t * t * shellBottom;
      curveY < y ? lo = t : hi = t;
    }
    final t = lo;
    final u = 1 - t;
    return 3 * u * u * t * _curveX +
        3 * u * t * t * _shellWidth / 2 +
        t * t * t * _shellWidth / 2;
  }

  /// Widest text of [fontSize] on [baseline] that stays inside the shell. The
  /// shell is narrowest at the top of the capital letters (0.75 em up).
  double maxTextWidth(double baseline, double fontSize) => math.max(
      0, 2 * (shellHalfWidthAt(baseline - 0.75 * fontSize) - _textMargin));
}

/// Turtle panel with the trend weight, its change and the direction arrow.
class TurtleShell extends StatelessWidget {
  const TurtleShell({
    super.key,
    this.caption = 'Trend weight',
    required this.trendText,
    this.rateText,
    this.direction,
    required this.semanticLabel,
  });

  /// Small line above the number: what the number is.
  final String caption;

  /// Big number, e.g. "82.01 kg" (already unit- and separator-formatted).
  final String trendText;

  /// Line below it: the change ("−0.70 kg/week") or a short note. `null` =
  /// nothing; without an arrow too, the trend weight then moves to the middle.
  final String? rateText;

  /// Where the arrow points; `null` = no hexagon.
  final TrendDirection? direction;

  /// Read by screen readers for the whole panel.
  final String semanticLabel;

  static const double _captionSize = 14;
  static const double _rateSize = 15;
  static const double _hexagonRadius = 18;
  // The outline is drawn half outside the radius.
  static const double _hexagonBox = 2 * _hexagonRadius + 2;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: LayoutBuilder(builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        final layout = TurtleLayout(
          availableWidth: constraints.maxWidth,
          textScale: scaler.scale(_rateSize) / _rateSize,
        );
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox.fromSize(
            size: layout.size,
            child: _panel(context, layout, scaler),
          ),
        );
      }),
    );
  }

  Widget _panel(BuildContext context, TurtleLayout layout, TextScaler scaler) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rate = rateText;
    final arrow = direction;
    final captionSize = scaler.scale(_captionSize);
    final rateSize = scaler.scale(_rateSize);
    final rateBaseline =
        arrow == null ? layout.noteBaseline : layout.rateBaseline;
    final shift = rate == null && arrow == null
        ? layout.aloneShift(captionSize)
        : 0.0;
    final captionBaseline = layout.captionBaseline + shift;
    return Stack(
      children: [
        Positioned.fill(
          child: CustomPaint(
            painter: _TurtlePainter(
              layout: layout,
              shell: TortoColors.of(context).shell,
              ridge: isDark
                  ? TurtleShellColors.ridgeDark
                  : TurtleShellColors.ridgeLight,
            ),
          ),
        ),
        _line(
          context,
          layout,
          caption,
          baseline: captionBaseline,
          maxWidth: layout.maxTextWidth(captionBaseline, captionSize),
          style: TextStyle(
              fontSize: captionSize, color: TurtleShellColors.caption),
        ),
        // The number is large already, so it ignores the system text size.
        _line(
          context,
          layout,
          trendText,
          baseline: layout.numberBaseline + shift,
          maxWidth: layout.maxNumberWidth,
          style: const TextStyle(
            fontFamily: TortoFonts.heading,
            fontWeight: FontWeight.w700,
            fontSize: trendNumberFontSize,
            color: TurtleShellColors.value,
          ),
        ),
        if (rate != null)
          _line(
            context,
            layout,
            rate,
            baseline: rateBaseline,
            maxWidth: layout.maxTextWidth(rateBaseline, rateSize),
            style: TextStyle(
                fontSize: rateSize,
                fontWeight: FontWeight.w600,
                color: TurtleShellColors.rate),
          ),
        if (arrow != null)
          Positioned(
            left: layout.centerX - _hexagonBox / 2,
            top: layout.hexagonY - _hexagonBox / 2,
            width: _hexagonBox,
            height: _hexagonBox,
            child: CustomPaint(
              painter: _HexagonPainter(
                radius: _hexagonRadius,
                fill: isDark
                    ? TurtleShellColors.hexagonDark
                    : TurtleShellColors.hexagonLight,
              ),
              child: AnimatedRotation(
                key: const Key('trendArrow'),
                turns: switch (arrow) {
                  TrendDirection.falling => 1 / 8, // down-right
                  TrendDirection.flat => 0, // right
                  TrendDirection.rising => -1 / 8, // up-right
                },
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                child: const CustomPaint(
                  painter: _ArrowPainter(length: _hexagonRadius),
                  child: SizedBox.expand(),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// One centred line of text on [baseline], in a smaller font if it would be
  /// wider than [maxWidth]. (Not a FittedBox: that would move the baseline.)
  Widget _line(BuildContext context, TurtleLayout layout, String text,
      {required double baseline,
      required double maxWidth,
      required TextStyle style}) {
    final width = measureText(context, text, style,
            textScaler: TextScaler.noScaling) // already in [style]
        .width;
    final letterSpacing =
        DefaultTextStyle.of(context).style.merge(style).letterSpacing ?? 0;
    final fit = width > maxWidth ? maxWidth / width : 1.0;
    return Positioned(
      left: TurtleLayout.shellLeft,
      top: 0,
      width: layout.shellRight - TurtleLayout.shellLeft,
      child: Baseline(
        baseline: baseline,
        baselineType: TextBaseline.alphabetic,
        child: SizedBox(
          width: double.infinity,
          child: Text(
            text,
            maxLines: 1,
            softWrap: false,
            textAlign: TextAlign.center,
            textScaler: TextScaler.noScaling,
            style: style.copyWith(
              fontSize: style.fontSize! * fit,
              letterSpacing: letterSpacing * fit,
              height: 1.2,
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the placeholder turtle (paths copied from the mockup SVG).
/// Replace with the owner's drawing, see the file header.
///
/// Head, legs and tail keep their size and move with the lower right end of
/// the shell; only the shell itself is stretched.
class _TurtlePainter extends CustomPainter {
  _TurtlePainter(
      {required this.layout, required this.shell, required this.ridge});

  final TurtleLayout layout;
  final Color shell;
  final Color ridge;

  @override
  void paint(Canvas canvas, Size size) {
    final body = Paint()..color = TurtleShellColors.body;
    // The mockup paths belong to a shell that ends at y 200.
    final dy = layout.shellBottom - 200;
    final dx = -layout.cut;
    // Tail: M22 186 L4 198 L30 202 Z
    canvas.drawPath(
        Path()
          ..moveTo(22, 186 + dy)
          ..lineTo(4, 198 + dy)
          ..lineTo(30, 202 + dy)
          ..close(),
        body);
    // Legs: rects 44 × 36, rx 16.
    for (final x in [56.0, 222.0 + dx]) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, 186 + dy, 44, 36), const Radius.circular(16)),
          body);
    }
    // Head: M286 200 C300 200 304 188 304 172 C304 152 346 150 346 176
    //       C346 200 326 212 290 212 Z
    canvas.drawPath(
        (Path()
              ..moveTo(286, 200)
              ..cubicTo(300, 200, 304, 188, 304, 172)
              ..cubicTo(304, 152, 346, 150, 346, 176)
              ..cubicTo(346, 200, 326, 212, 290, 212)
              ..close())
            .shift(Offset(dx, dy)),
        body);
    canvas.drawCircle(Offset(329 + dx, 173 + dy), 3.5,
        Paint()..color = TurtleShellColors.eye);
    canvas.drawPath(layout.shellPath, Paint()..color = shell);
    // Seam: 6 dp down from the top of the shell, stroke 3, round caps.
    canvas.drawLine(
        Offset(layout.centerX, TurtleLayout.shellTop),
        Offset(layout.centerX, TurtleLayout.shellTop + 6),
        Paint()
          ..color = ridge
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_TurtlePainter old) =>
      old.layout.size != layout.size ||
      old.shell != shell ||
      old.ridge != ridge;
}

/// Hexagon behind the arrow, with corners at the left and right.
class _HexagonPainter extends CustomPainter {
  const _HexagonPainter({required this.radius, required this.fill});

  final double radius;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final path = Path()
      ..addPolygon([
        for (var i = 0; i < 6; i++)
          center + Offset.fromDirection(i * math.pi / 3, radius),
      ], true);
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
        path,
        Paint()
          ..color = TurtleShellColors.hexagonOutline
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_HexagonPainter old) =>
      old.radius != radius || old.fill != fill;
}

/// Arrow to the right through the centre; [AnimatedRotation] turns it.
class _ArrowPainter extends CustomPainter {
  const _ArrowPainter({required this.length});

  final double length;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final tip = c + Offset(length / 2, 0);
    canvas.drawPath(
        Path()
          ..moveTo(c.dx - length / 2, c.dy)
          ..lineTo(tip.dx, tip.dy)
          ..moveTo(tip.dx - length * 0.38, tip.dy - length * 0.34)
          ..lineTo(tip.dx, tip.dy)
          ..lineTo(tip.dx - length * 0.38, tip.dy + length * 0.34),
        Paint()
          ..color = TurtleShellColors.arrow
          ..style = PaintingStyle.stroke
          ..strokeWidth = length * 0.15
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.length != length;
}
