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
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onPressed,
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Center(
                    child: Text(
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
