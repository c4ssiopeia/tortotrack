// Constants for the tally categories: the three fixed defaults, the
// suggestions offered in the "add category" sheet, and the kcal-per-tally
// info texts. Kept in one place so UI and database seed use the same values.
//
// Sources for the kcal values: see docs/v0.6/Lastenheft.md and the "Why it
// works this way" page.

/// Stable keys stored in `categories.preset_key`. They let the app find the
/// fixed categories even after the user renamed them (e.g. when applying
/// suggested limits).
abstract final class TallyPresetKey {
  static const oil = 'oil';
  static const nuts = 'nuts';
  static const snacks = 'snacks';
  static const sugaryDrinks = 'sugary_drinks';
  static const alcohol = 'alcohol';
  static const cappuccino = 'cappuccino';
}

/// Validation limits for categories (Lastenheft "Kategorien").
abstract final class TallyRules {
  static const maxNameLength = 36;
  static const maxUnitLength = 12;
  static const maxNoteLength = 200;
  static const minLimit = 0;

  /// A goal of 0 would always be reached.
  static const minGoal = 1;

  /// Highest daily number of a limit or goal (also a CHECK in schema.dart).
  static const maxLimit = 20;

  /// From this many active categories on, Today recommends not adding more.
  /// Only a recommendation: any number of categories works.
  static const recommendedActiveCategories = 5;

  /// "+" stops at this count per day and category (up to v0.7.0: 99). Not a
  /// CHECK in schema.dart: a higher stored count stays until "−" lowers it.
  static const maxCountPerDay = 42;
}

/// A category template: name, possible unit sizes, default limit, info text.
class TallyPreset {
  final String key;
  final String name;

  /// Unit choices; the first one is the default.
  final List<String> units;

  /// Default daily limit, `null` = just count.
  final int? defaultLimit;

  /// Short info text: what one tally is worth and/or why the limit.
  final String info;

  const TallyPreset({
    required this.key,
    required this.name,
    required this.units,
    required this.defaultLimit,
    required this.info,
  });

  String get defaultUnit => units.first;
}

/// The three fixed categories seeded into a fresh / migrated database.
///
/// Default limits 3 / 1 / 1 are what the suggested-limits formula gives for a
/// typical target of about 1900–2300 kcal; they apply until the user presses
/// "Use these limits" on the Suggested limits page.
const fixedTallyPresets = <TallyPreset>[
  TallyPreset(
    key: TallyPresetKey.oil,
    name: 'Oil and spreads',
    units: ['1 tbsp'],
    defaultLimit: 3,
    info: '1 tally ≈ 10 g oil ≈ 90 kcal.',
  ),
  TallyPreset(
    key: TallyPresetKey.nuts,
    name: 'Nuts and nut butter',
    units: ['25 g'],
    defaultLimit: 1,
    info: '1 tally = 25 g ≈ 150 kcal.',
  ),
  TallyPreset(
    key: TallyPresetKey.snacks,
    name: 'Sweets and snacks',
    units: ['150 kcal'],
    defaultLimit: 1,
    info: '1 tally = 150 kcal. Kcal on the pack ÷ 150 = tallies.',
  ),
];

/// What 150 kcal of sweets and snacks look like (owner decision E24, v0.6.1):
/// pieces first, grams in brackets, no brand names. Shown in the category's
/// info view (opened by tapping its name on Today or in the List's day
/// sheet): the first [sweetsHintCount] as the lines of one hint box, with
/// [sweetsPackLine] as the info paragraph. The rest of the list is reference
/// only (design review v0.6.1 round 2: the box keeps 3–4 lines, no extra
/// "Also 1 tally" line).
///
/// One butter biscuit (Leibniz type) is about 8.3 g ≈ 36 kcal, so 150 kcal
/// ≈ 4 biscuits.
///
/// Not stored in the database: the built-in categories carry no `note`, the
/// info view builds its text from this file at render time. Existing installs
/// therefore get the examples too, while a user's own note (custom
/// categories) is never touched.
const sweetsExamples = <String>[
  '≈ 1 handful of chips (28 g)',
  '≈ 20 gummy bears',
  '≈ 4–5 squares of chocolate',
  '≈ 4 butter biscuits',
  '≈ 3 sandwich cookies',
  '1 slice of cake ≈ 2–3 tallies',
];

/// How many [sweetsExamples] the hint box shows (one per line).
const int sweetsHintCount = 4;

/// The hint box text: one example per line, no "·" chains.
String get sweetsHintLines => sweetsExamples.take(sweetsHintCount).join('\n');

/// The one muted line under the hint box.
const sweetsPackLine = 'Pack says kcal? Divide by 150.';

/// Suggestions offered when the user adds a category. All of them rest on WHO
/// advice, as the heading in the sheet says.
const suggestedTallyPresets = <TallyPreset>[
  TallyPreset(
    key: TallyPresetKey.sugaryDrinks,
    name: 'Sugary drinks',
    units: ['250 ml', '350 ml', '500 ml'],
    defaultLimit: 1,
    info: '350 ml ≈ 150 kcal. '
        'WHO: keep free sugars below 10% of your energy.',
  ),
  TallyPreset(
    key: TallyPresetKey.alcohol,
    name: 'Alcohol',
    units: ['500 ml beer', '200 ml wine', '40 ml liquor'],
    defaultLimit: 0,
    info: '500 ml beer ≈ 210 kcal, 200 ml wine ≈ 165 kcal, '
        '40 ml liquor ≈ 90 kcal. WHO: there is no safe level of alcohol.',
  ),
];

/// Suggestions of earlier versions. No longer offered, but a category made from
/// one keeps its key and with it its info text.
const retiredTallyPresets = <TallyPreset>[
  // Offered in v0.7.0 and v0.7.1.
  // About 61 kcal per 100 ml with barista oat milk and 53–56 kcal per 100 g
  // with whole milk, so roughly 80–90 kcal per cup. No WHO advice behind it.
  TallyPreset(
    key: TallyPresetKey.cappuccino,
    name: 'Cappuccino',
    units: ['150 ml'],
    defaultLimit: 1,
    info: '150 ml ≈ 80 kcal with barista oat milk or whole milk, no sugar.',
  ),
];

/// Every preset a stored category can point to.
const allTallyPresets = <TallyPreset>[
  ...fixedTallyPresets,
  ...suggestedTallyPresets,
  ...retiredTallyPresets,
];

/// Info text for a category with this preset key, or `null` for custom ones
/// (those may carry their own `note`).
String? presetInfo(String? key) {
  for (final p in allTallyPresets) {
    if (p.key == key) return p.info;
  }
  return null;
}

/// Kcal per tally for the fixed categories (used by the "Why" page / limits).
abstract final class KcalPerTally {
  static const oil = 90;
  static const nuts = 150;
  static const snacks = 150;
  static const sugaryDrink350ml = 150;
  static const beer500ml = 210;
  static const wine200ml = 165;
  static const liquor40ml = 90;
}

/// Hint for custom categories without a note.
const customCategoryHint = 'Not sure? Just count for a week first.';
