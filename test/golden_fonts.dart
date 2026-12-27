// Shared font loading for golden screenshots.
//
// The test binding draws every glyph with a box font ("Ahem") unless a real
// font is registered under the family name the widget asks for. Text uses the
// app's bundled fonts; Material icons (chevrons, arrows, close, delete) use the
// "MaterialIcons" family from the Flutter SDK. A golden that only loads the
// text fonts shows icons as empty squares, so every golden uses
// [loadAppFontsAndIcons].
import 'package:flutter/services.dart';
import 'package:tortotrack/src/theme.dart';

/// Loads the bundled text fonts under the family names used by the theme.
Future<void> loadAppFonts() async {
  final figtree = FontLoader(TortoFonts.body)
    ..addFont(rootBundle.load('assets/fonts/Figtree-Variable.ttf'));
  final bricolage = FontLoader(TortoFonts.heading)
    ..addFont(rootBundle.load('assets/fonts/BricolageGrotesque-Variable.ttf'));
  await Future.wait([figtree.load(), bricolage.load()]);
}

/// Text fonts plus the Material icon font, for every golden screenshot.
Future<void> loadAppFontsAndIcons() async {
  await loadAppFonts();
  await (FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
      .load();
}

