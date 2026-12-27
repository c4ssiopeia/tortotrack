// Extra colours of the Today screen and the category sheet that are not
// roles of the Lastenheft colour table (lib/src/theme.dart). Values are the
// literal colours of docs/v0.6/mockup/Today.dc.html / TodayDark.dc.html.
//
// Kept here instead of in TortoColors because only the Today widgets use
// them; if another screen needs one, move it into the theme extension.
import 'package:flutter/material.dart';

@immutable
class TodayPalette {
  const TodayPalette._({
    required this.plusButton,
    required this.onPlusButton,
    required this.sheetControl,
    required this.minusDisabled,
    required this.plusButtonDisabled,
    required this.selectedLabelWeight,
  });

  /// Filled "+" button of a tally row (mockup: #2E2A26 / #4A4540).
  final Color plusButton;

  /// Glyph on [plusButton] (white in both modes).
  final Color onPlusButton;

  /// Unselected chips, stepper and Cancel button in the category sheet
  /// (mockup: #E1DDD6 / #3A3632). Slightly darker than TortoColors.control
  /// in light mode because the sheet sits on the page background, not a card.
  final Color sheetControl;

  /// "−" glyph when the count is already 0 (mockup: #A8A29A / #6B655D).
  final Color minusDisabled;

  /// Background of the "+" button at the highest count; its glyph uses
  /// [minusDisabled].
  final Color plusButtonDisabled;

  /// Label weight on selected chips / the primary button. Figtree w600 is
  /// applied correctly in both modes (see test), but dark text on the gold
  /// dark-mode selection reads optically thinner than the light labels around
  /// it, so dark mode uses w700 there to look like the mockup's w600.
  final FontWeight selectedLabelWeight;

  static const light = TodayPalette._(
    plusButton: Color(0xFF2E2A26),
    onPlusButton: Color(0xFFFFFFFF),
    sheetControl: Color(0xFFE1DDD6),
    minusDisabled: Color(0xFFA8A29A),
    plusButtonDisabled: Color(0xFFE9E6E1),
    selectedLabelWeight: FontWeight.w600,
  );

  static const dark = TodayPalette._(
    plusButton: Color(0xFF4A4540),
    onPlusButton: Color(0xFFFFFFFF),
    sheetControl: Color(0xFF3A3632),
    minusDisabled: Color(0xFF6B655D),
    plusButtonDisabled: Color(0xFF2B2826),
    selectedLabelWeight: FontWeight.w700,
  );

  static TodayPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}
