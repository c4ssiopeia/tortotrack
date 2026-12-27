// The turtle on the Today screen: body, shell, trend text and the mini line
// of the last 8 days drawn inside the shell.
//
// ALL turtle geometry of the app lives in this file.
// A hand-drawn turtle may replace it later.
//
// HOW TO SWAP IN THE OWNER'S DRAWING
// ----------------------------------
// The turtle is drawn by [_TurtlePainter] on a fixed 350 × 226 canvas
// (the mockup's SVG viewBox, docs/v0.6/mockup/Today.dc.html). To replace it:
//   1. Export the drawing at 350 × 226 (or the same aspect ratio) as PNG or
//      SVG, without the trend line and without text, e.g.
//      `assets/turtle/turtle_light.png` + `turtle_dark.png`, and list them
//      under `flutter: assets:` in pubspec.yaml. (SVG needs the flutter_svg
//      package; ask the owner before adding a dependency.)
//   2. In [TurtleShell.build] replace `CustomPaint(painter: _TurtlePainter(..))`
//      with `Image.asset(isDark ? '…dark.png' : '…light.png', width: 350,
//      height: 226)`.
//   3. If the shell outline moves, adjust [_lineArea] (where the 8-day line
//      sits) and [_textArea] (trend text) — they are the only coordinates the
//      rest of the panel depends on. [_TrendLinePainter] stays as it is.
// Nothing outside this file needs to change.
import 'package:flutter/material.dart';
import '../src/theme.dart';

/// Colours used on top of / around the shell (literal mockup values).
abstract final class TurtleShellColors {
  /// Head, legs, tail (mockup #6F8F6B, both modes).
  static const body = Color(0xFF6F8F6B);
  static const eye = Color(0xFF2E2A26);

  /// Small seam at the top of the shell (mockup #3E6E58 / #4C8A6D).
  static const ridgeLight = Color(0xFF3E6E58);
  static const ridgeDark = Color(0xFF4C8A6D);

  /// 8-day line and today's dot (mockup #E0B75C, both modes).
  static const line = Color(0xFFE0B75C);

  /// "Trend" caption (mockup #D5E3D8).
  static const caption = Color(0xFFD5E3D8);
  static const value = Color(0xFFFFFFFF);

  /// 7-day change line, always this colour (mockup #F0D497; decision E15:
  /// the sign carries the direction, the shell stays calm).
  static const change = Color(0xFFF0D497);
}

/// Turtle panel with the trend value, the 7-day change and a mini line.
class TurtleShell extends StatelessWidget {
  const TurtleShell({
    super.key,
    required this.trendText,
    required this.changeText,
    required this.line,
    required this.semanticLabel,
  });

  /// Panel size = mockup SVG viewBox.
  static const Size size = Size(350, 226);

  /// Big number, e.g. "82.01 kg" (already unit- and separator-formatted).
  final String trendText;

  /// Second line, e.g. "−0.43 kg in 7 days".
  final String changeText;

  /// Trend of the last 8 days, oldest first; `null` = no value that day.
  /// Only the shape matters, so the unit (kg / lbs) is irrelevant.
  final List<double?> line;

  /// Read by screen readers for the whole panel.
  final String semanticLabel;

  // Where the mini line is drawn (x of the first and last day, y band).
  static const _lineArea = Rect.fromLTRB(42, 143, 280, 187);
  // Text block: mockup `left: 51px; top: 36px; width: 220px`.
  static const _textArea = Rect.fromLTWH(51, 36, 220, 120);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shell = TortoColors.of(context).shell;
    return Semantics(
      container: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: SizedBox.fromSize(
        size: size,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _TurtlePainter(
                  shell: shell,
                  ridge: isDark
                      ? TurtleShellColors.ridgeDark
                      : TurtleShellColors.ridgeLight,
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _TrendLinePainter(
                    values: line, area: _lineArea, dotRing: shell),
              ),
            ),
            Positioned.fromRect(
              rect: _textArea,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Trend',
                      style: TextStyle(
                          fontSize: 14, color: TurtleShellColors.caption)),
                  SizedBox(
                    height: 54,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        trendText,
                        maxLines: 1,
                        style: const TextStyle(
                          fontFamily: TortoFonts.heading,
                          fontWeight: FontWeight.w700,
                          fontSize: 44,
                          height: 54 / 44,
                          color: TurtleShellColors.value,
                        ),
                      ),
                    ),
                  ),
                  Text(changeText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14, color: TurtleShellColors.change)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Paints the placeholder turtle (paths copied from the mockup SVG).
/// Replace with the owner's drawing, see the file header.
class _TurtlePainter extends CustomPainter {
  _TurtlePainter({required this.shell, required this.ridge});

  final Color shell;
  final Color ridge;

  @override
  void paint(Canvas canvas, Size size) {
    final body = Paint()..color = TurtleShellColors.body;
    // Tail: M22 186 L4 198 L30 202 Z
    canvas.drawPath(
        Path()
          ..moveTo(22, 186)
          ..lineTo(4, 198)
          ..lineTo(30, 202)
          ..close(),
        body);
    // Legs: rects 44 × 36, rx 16.
    for (final x in const [56.0, 222.0]) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, 186, 44, 36), const Radius.circular(16)),
          body);
    }
    // Head: M286 200 C300 200 304 188 304 172 C304 152 346 150 346 176
    //       C346 200 326 212 290 212 Z
    canvas.drawPath(
        Path()
          ..moveTo(286, 200)
          ..cubicTo(300, 200, 304, 188, 304, 172)
          ..cubicTo(304, 152, 346, 150, 346, 176)
          ..cubicTo(346, 200, 326, 212, 290, 212)
          ..close(),
        body);
    canvas.drawCircle(
        const Offset(329, 173), 3.5, Paint()..color = TurtleShellColors.eye);
    // Shell: M16 200 C16 76 76 6 161 6 C246 6 306 76 306 200 Z
    canvas.drawPath(
        Path()
          ..moveTo(16, 200)
          ..cubicTo(16, 76, 76, 6, 161, 6)
          ..cubicTo(246, 6, 306, 76, 306, 200)
          ..close(),
        Paint()..color = shell);
    // Seam: M161 6 L161 26, stroke 3, round caps.
    canvas.drawLine(
        const Offset(161, 6),
        const Offset(161, 26),
        Paint()
          ..color = ridge
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_TurtlePainter old) =>
      old.shell != shell || old.ridge != ridge;
}

/// Mini line of the last 8 trend values plus a dot on the newest one.
///
/// Independent of the turtle drawing; only [area] ties it to the shell.
class _TrendLinePainter extends CustomPainter {
  _TrendLinePainter(
      {required this.values, required this.area, required this.dotRing});

  final List<double?> values;
  final Rect area;
  final Color dotRing;

  /// Smallest vertical span in data units (kg or lbs). Without it a flat
  /// week (e.g. ±0.05 kg) would be stretched into a dramatic zig-zag.
  static const double minSpan = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    final known = values.whereType<double>().toList();
    if (known.isEmpty) return;
    var lo = known.reduce((a, b) => a < b ? a : b);
    var hi = known.reduce((a, b) => a > b ? a : b);
    if (hi - lo < minSpan) {
      final mid = (hi + lo) / 2;
      lo = mid - minSpan / 2;
      hi = mid + minSpan / 2;
    }
    final step = values.length > 1 ? area.width / (values.length - 1) : 0.0;
    Offset at(int i, double v) => Offset(area.left + i * step,
        area.bottom - (v - lo) / (hi - lo) * area.height);

    final stroke = Paint()
      ..color = TurtleShellColors.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // Missing days split the line instead of bridging them silently.
    Path? path;
    Offset? last;
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v == null) {
        if (path != null) canvas.drawPath(path, stroke);
        path = null;
        continue;
      }
      final p = at(i, v);
      path == null ? path = (Path()..moveTo(p.dx, p.dy)) : path.lineTo(p.dx, p.dy);
      last = p;
    }
    if (path != null) canvas.drawPath(path, stroke);
    if (last != null) {
      canvas.drawCircle(last, 7, Paint()..color = TurtleShellColors.line);
      canvas.drawCircle(
          last,
          7,
          Paint()
            ..color = dotRing
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
    }
  }

  @override
  bool shouldRepaint(_TrendLinePainter old) =>
      old.dotRing != dotRing || !_sameValues(old.values, values);

  static bool _sameValues(List<double?> a, List<double?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
