import 'package:flutter/material.dart';

/// Square "−" / "+" button of the Today screen and the category sheet.
///
/// The mockup draws 44–46 px squares; the touchable area is always at least
/// [minTapTarget] (48 px, Material/WCAG guidance). The extra space is
/// transparent padding around the visible square, so the look stays as in the
/// mockup while the button is easy to hit.
class StepButton extends StatelessWidget {
  const StepButton({
    super.key,
    required this.glyph,
    required this.semanticLabel,
    required this.onPressed,
    required this.background,
    required this.foreground,
    this.size = 46,
    this.fontSize = 24,
    this.alignment = Alignment.center,
    this.outline,
    this.drawn = false,
  });

  static const double minTapTarget = 48;

  /// "−" (U+2212) or "+".
  final String glyph;

  /// Read by screen readers instead of the bare glyph, e.g.
  /// "Oil and spreads: add tally".
  final String semanticLabel;

  /// `null` disables the button (still announced, as disabled).
  final VoidCallback? onPressed;
  final Color background;
  final Color foreground;

  /// Visible square edge length in logical px.
  final double size;
  final double fontSize;

  /// Where the visible square sits inside the larger touch area.
  final Alignment alignment;

  /// Thin border around the visible square; `null` = none.
  final Color? outline;

  /// Draws the glyph as a [StepGlyph] instead of text: exactly centred and
  /// the same size at every text size. [fontSize] is not used then.
  final bool drawn;

  @override
  Widget build(BuildContext context) {
    final box = size < minTapTarget ? minTapTarget : size;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onPressed,
      // The outer detector makes the transparent margin tappable too; the
      // inner InkWell wins the gesture arena when the square itself is hit,
      // so a tap never fires twice.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: SizedBox(
          width: box,
          height: box,
          child: Align(
            alignment: alignment,
            child: Material(
              color: background,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: outline == null
                    ? BorderSide.none
                    : BorderSide(color: outline!),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onPressed,
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Center(
                    child: drawn
                        ? StepGlyph(plus: glyph == '+', color: foreground)
                        : Text(
                            glyph,
                            style: TextStyle(
                              fontSize: fontSize,
                              height: 1,
                              color: foreground,
                            ),
                          ),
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

/// "−" or "+" as lines with round ends, 14 dp wide including the ends.
class StepGlyph extends StatelessWidget {
  const StepGlyph({super.key, required this.plus, required this.color});

  static const double size = 14;
  static const double stroke = 2.2;

  final bool plus;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(size),
    painter: _StepGlyphPainter(plus: plus, color: color),
  );
}

class _StepGlyphPainter extends CustomPainter {
  const _StepGlyphPainter({required this.plus, required this.color});

  final bool plus;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = StepGlyph.stroke
      ..strokeCap = StrokeCap.round;
    const start = StepGlyph.stroke / 2;
    final end = size.width - start;
    final middle = size.width / 2;
    canvas.drawLine(Offset(start, middle), Offset(end, middle), paint);
    if (plus) {
      canvas.drawLine(Offset(middle, start), Offset(middle, end), paint);
    }
  }

  @override
  bool shouldRepaint(_StepGlyphPainter old) =>
      old.plus != plus || old.color != color;
}
