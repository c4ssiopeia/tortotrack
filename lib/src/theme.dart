// App-wide look of tortotrack v0.6: colours from the Lastenheft colour table
// (docs/v0.6/Lastenheft.md, section "Farben") and the mockups in
// docs/v0.6/mockup/, fonts bundled under assets/fonts/.
//
// Screens should not hard-code colours. Read semantic colours with
//   final c = TortoColors.of(context);   // or
//   Theme.of(context).extension<TortoColors>()!
// so light and dark mode stay consistent in one place.
import 'package:flutter/material.dart';

/// Font family names as registered in pubspec.yaml.
///
/// Both files are variable fonts (google/fonts ships no static instances).
/// Flutter maps `TextStyle.fontWeight` onto the font's 'wght' axis, so plain
/// `FontWeight.w500`/`w700` etc. select the right weight; no `fontVariations`
/// needed (verified in the golden test: w400 and w700 render with different
/// advance widths).
abstract final class TortoFonts {
  /// Body text (mockup: Figtree 400/500/600).
  static const String body = 'Figtree';

  /// Headings, app bar title, big numbers (mockup: Bricolage Grotesque 500/700).
  static const String heading = 'BricolageGrotesque';
}

/// Semantic colours of tortotrack, one instance per brightness.
///
/// Names follow the roles of the Lastenheft colour table so a requirement
/// like "Strich über Limit" maps 1:1 to [tallyOverLimit].
@immutable
class TortoColors extends ThemeExtension<TortoColors> {
  const TortoColors({
    required this.background,
    required this.card,
    required this.text,
    required this.textMuted,
    required this.appBar,
    required this.onAppBar,
    required this.tabIndicator,
    required this.selection,
    required this.onSelection,
    required this.shell,
    required this.tallyInLimit,
    required this.tallyOverLimit,
    required this.tallyEmpty,
    required this.trendLine,
    required this.towardGoal,
    required this.awayFromGoal,
    required this.control,
    required this.outline,
    required this.link,
    required this.focus,
    required this.hint,
    required this.hintOn,
  });

  /// Page background ("Hintergrund").
  final Color background;

  /// Card / panel surface ("Karte").
  final Color card;

  /// Normal text ("Text").
  final Color text;

  /// Secondary text, captions ("gedämpft").
  final Color textMuted;

  /// App bar and tab bar background ("App-Leiste").
  final Color appBar;

  /// Title, tab icons and tab labels on [appBar].
  final Color onAppBar;

  /// 3 px underline under the selected tab (mockup: #E0B75C in both modes).
  final Color tabIndicator;

  /// Selected chip / primary button background ("Auswahl").
  final Color selection;

  /// Text on [selection] ("Auswahl (Text)").
  final Color onSelection;

  /// Turtle shell on the Today screen ("Panzer").
  final Color shell;

  /// Tally mark ("Strich im Limit"), and the outline of a free slot.
  final Color tallyInLimit;

  /// Tally mark above the daily limit ("Strich über Limit"), and what is
  /// missing for a goal (v0.7.1).
  final Color tallyOverLimit;

  /// Dividers and unlogged days on the Graph card (mockup: #DCD8D1 / #4A4540).
  final Color tallyEmpty;

  /// Trend line accent outside the graph ("Trendlinie"). The graph chart keeps
  /// its own colours (design decision).
  final Color trendLine;

  /// Trend moving toward the goal ("Richtung Ziel").
  final Color towardGoal;

  /// Trend moving away from the goal ("weg vom Ziel").
  final Color awayFromGoal;

  /// Background of secondary buttons such as ± (mockup: #E9E6E1 / #3A3632).
  final Color control;

  /// Input borders and outlined buttons (mockup: #8A837A).
  final Color outline;

  /// Text links and destructive text actions (mockup: #A84A28 / #F0A17E).
  final Color link;

  /// Keyboard focus ring (mockup: #C79A3B).
  final Color focus;

  /// Background of hint and notice boxes ("Hinweis", added to the Lastenheft
  /// colour table in v0.6 package F): the warm sand of the mockup's health
  /// notice (#F3E3BC / #3B321E), a light tint of the trend-line gold.
  final Color hint;

  /// Text and icon colour on [hint] (= Text of the table, contrast > 10:1).
  final Color hintOn;

  static const TortoColors light = TortoColors(
    background: Color(0xFFF3F3F1),
    card: Color(0xFFFFFFFF),
    text: Color(0xFF2E2A26),
    textMuted: Color(0xFF5A554E),
    appBar: Color(0xFF2E2A26),
    onAppBar: Color(0xFFFFFFFF),
    tabIndicator: Color(0xFFE0B75C),
    selection: Color(0xFF2E2A26),
    onSelection: Color(0xFFFFFFFF),
    shell: Color(0xFF1F4D3A),
    tallyInLimit: Color(0xFF1F4D3A),
    tallyOverLimit: Color(0xFFB5532F),
    tallyEmpty: Color(0xFFDCD8D1),
    trendLine: Color(0xFFC48A1E),
    towardGoal: Color(0xFF226A3D),
    awayFromGoal: Color(0xFFA3341F),
    control: Color(0xFFE9E6E1),
    outline: Color(0xFF8A837A),
    link: Color(0xFFA84A28),
    focus: Color(0xFFC79A3B),
    hint: Color(0xFFF3E3BC),
    hintOn: Color(0xFF2E2A26),
  );

  static const TortoColors dark = TortoColors(
    background: Color(0xFF161514),
    card: Color(0xFF22201E),
    text: Color(0xFFEFEBE5),
    textMuted: Color(0xFFB5AEA4),
    appBar: Color(0xFF22201E),
    onAppBar: Color(0xFFFFFFFF),
    tabIndicator: Color(0xFFE0B75C),
    selection: Color(0xFFE0B75C),
    onSelection: Color(0xFF2E2A26),
    shell: Color(0xFF2F6B50),
    tallyInLimit: Color(0xFF6FB48D),
    tallyOverLimit: Color(0xFFE08A62),
    tallyEmpty: Color(0xFF4A4540),
    trendLine: Color(0xFFE0B75C),
    towardGoal: Color(0xFF7CCB97),
    awayFromGoal: Color(0xFFF09A86),
    control: Color(0xFF3A3632),
    outline: Color(0xFF8A837A),
    link: Color(0xFFF0A17E),
    focus: Color(0xFFC79A3B),
    hint: Color(0xFF3B321E),
    hintOn: Color(0xFFEFEBE5),
  );

  /// Palette for a brightness without needing a BuildContext (used by
  /// helpers like `goalColor()` that only know `isDark`).
  static TortoColors forBrightness(Brightness b) =>
      b == Brightness.dark ? dark : light;

  /// Shortcut for `Theme.of(context).extension<TortoColors>()`. Falls back to
  /// the palette matching the theme brightness if a widget is built under a
  /// foreign theme (e.g. in a test without [buildTheme]).
  static TortoColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<TortoColors>() ?? forBrightness(theme.brightness);
  }

  @override
  TortoColors copyWith({
    Color? background,
    Color? card,
    Color? text,
    Color? textMuted,
    Color? appBar,
    Color? onAppBar,
    Color? tabIndicator,
    Color? selection,
    Color? onSelection,
    Color? shell,
    Color? tallyInLimit,
    Color? tallyOverLimit,
    Color? tallyEmpty,
    Color? trendLine,
    Color? towardGoal,
    Color? awayFromGoal,
    Color? control,
    Color? outline,
    Color? link,
    Color? focus,
    Color? hint,
    Color? hintOn,
  }) {
    return TortoColors(
      background: background ?? this.background,
      card: card ?? this.card,
      text: text ?? this.text,
      textMuted: textMuted ?? this.textMuted,
      appBar: appBar ?? this.appBar,
      onAppBar: onAppBar ?? this.onAppBar,
      tabIndicator: tabIndicator ?? this.tabIndicator,
      selection: selection ?? this.selection,
      onSelection: onSelection ?? this.onSelection,
      shell: shell ?? this.shell,
      tallyInLimit: tallyInLimit ?? this.tallyInLimit,
      tallyOverLimit: tallyOverLimit ?? this.tallyOverLimit,
      tallyEmpty: tallyEmpty ?? this.tallyEmpty,
      trendLine: trendLine ?? this.trendLine,
      towardGoal: towardGoal ?? this.towardGoal,
      awayFromGoal: awayFromGoal ?? this.awayFromGoal,
      control: control ?? this.control,
      outline: outline ?? this.outline,
      link: link ?? this.link,
      focus: focus ?? this.focus,
      hint: hint ?? this.hint,
      hintOn: hintOn ?? this.hintOn,
    );
  }

  /// Needed for animated theme switches (light <-> dark cross-fade).
  @override
  TortoColors lerp(ThemeExtension<TortoColors>? other, double t) {
    if (other is! TortoColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return TortoColors(
      background: l(background, other.background),
      card: l(card, other.card),
      text: l(text, other.text),
      textMuted: l(textMuted, other.textMuted),
      appBar: l(appBar, other.appBar),
      onAppBar: l(onAppBar, other.onAppBar),
      tabIndicator: l(tabIndicator, other.tabIndicator),
      selection: l(selection, other.selection),
      onSelection: l(onSelection, other.onSelection),
      shell: l(shell, other.shell),
      tallyInLimit: l(tallyInLimit, other.tallyInLimit),
      tallyOverLimit: l(tallyOverLimit, other.tallyOverLimit),
      tallyEmpty: l(tallyEmpty, other.tallyEmpty),
      trendLine: l(trendLine, other.trendLine),
      towardGoal: l(towardGoal, other.towardGoal),
      awayFromGoal: l(awayFromGoal, other.awayFromGoal),
      control: l(control, other.control),
      outline: l(outline, other.outline),
      link: l(link, other.link),
      focus: l(focus, other.focus),
      hint: l(hint, other.hint),
      hintOn: l(hintOn, other.hintOn),
    );
  }
}

/// Builds the complete [ThemeData] for one brightness.
///
/// Material widgets that are not restyled per screen (dialogs, switches,
/// list tiles, ...) pick their colours from the [ColorScheme] below, which is
/// derived from the same palette so they blend in with the mockup look.
ThemeData buildTheme(Brightness brightness) {
  final c = TortoColors.forBrightness(brightness);
  final isDark = brightness == Brightness.dark;

  final scheme = ColorScheme(
    brightness: brightness,
    // Primary = the "selection" colour: dark brown in light mode, gold in
    // dark mode, exactly like the mockup's selected chips and main buttons.
    primary: c.selection,
    onPrimary: c.onSelection,
    primaryContainer: c.control,
    onPrimaryContainer: c.text,
    secondary: c.shell,
    onSecondary: const Color(0xFFFFFFFF),
    secondaryContainer: c.control,
    onSecondaryContainer: c.text,
    tertiary: c.trendLine,
    onTertiary: const Color(0xFF2E2A26),
    error: c.awayFromGoal,
    onError: isDark ? const Color(0xFF2E2A26) : const Color(0xFFFFFFFF),
    surface: c.background,
    onSurface: c.text,
    onSurfaceVariant: c.textMuted,
    surfaceContainerLowest: c.card,
    surfaceContainerLow: c.card,
    surfaceContainer: c.card,
    surfaceContainerHigh: c.card,
    surfaceContainerHighest: c.control,
    outline: c.outline,
    outlineVariant: c.tallyEmpty,
  );

  // Base typography in Figtree; headline/title/display styles switch to
  // Bricolage Grotesque bold, matching the mockup's h2 and big numbers.
  final base = (isDark ? Typography.material2021().white
          : Typography.material2021().black)
      .apply(
    fontFamily: TortoFonts.body,
    bodyColor: c.text,
    displayColor: c.text,
  );
  TextStyle? heading(TextStyle? s) => s?.copyWith(
        fontFamily: TortoFonts.heading,
        fontWeight: FontWeight.w700,
      );
  final textTheme = base.copyWith(
    displayLarge: heading(base.displayLarge),
    displayMedium: heading(base.displayMedium),
    displaySmall: heading(base.displaySmall),
    headlineLarge: heading(base.headlineLarge),
    headlineMedium: heading(base.headlineMedium),
    headlineSmall: heading(base.headlineSmall),
    titleLarge: heading(base.titleLarge),
  );

  return ThemeData(
    useMaterial3: true,
    // The same spacing on every platform. By default Flutter packs controls
    // tighter on a desktop, which moved the text in the input fields down.
    visualDensity: VisualDensity.standard,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: TortoFonts.body,
    // Figtree has no "≈" (used in the kcal info texts); Bricolage Grotesque
    // has it, so it is the fallback instead of a tofu box.
    fontFamilyFallback: const [TortoFonts.heading],
    textTheme: textTheme,
    scaffoldBackgroundColor: c.background,
    canvasColor: c.background,
    cardTheme: CardThemeData(
      color: c.card,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    dividerTheme: DividerThemeData(color: c.tallyEmpty, thickness: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: c.appBar,
      foregroundColor: c.onAppBar,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 56,
      titleSpacing: 18,
      titleTextStyle: TextStyle(
        fontFamily: TortoFonts.heading,
        fontWeight: FontWeight.w700,
        fontSize: 22,
        color: c.onAppBar,
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: c.onAppBar,
      unselectedLabelColor: c.onAppBar,
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(color: c.tabIndicator, width: 3),
      ),
      labelStyle: const TextStyle(
        fontFamily: TortoFonts.body,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
      unselectedLabelStyle: const TextStyle(
        fontFamily: TortoFonts.body,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.text,
      selectionColor: c.trendLine.withValues(alpha: 0.4),
      selectionHandleColor: c.trendLine,
    ),
    focusColor: c.focus.withValues(alpha: 0.3),
    extensions: <ThemeExtension<dynamic>>[c],
  );
}
