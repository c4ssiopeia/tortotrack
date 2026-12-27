// Short tally labels shared by the List ("Oil 2 · Nuts 1") and the Graph's
// "Days on target" card, so both tabs name a category the same way.
import '../database/tally_models.dart';
import 'tally_presets.dart';

/// Short labels for the built-in categories, keyed by preset key. Used only
/// while the category still carries its default name — a renamed category
/// shows (a short form of) the user's own name instead.
const Map<String, String> _presetShortNames = {
  TallyPresetKey.oil: 'Oil',
  TallyPresetKey.nuts: 'Nuts',
  TallyPresetKey.snacks: 'Sweets',
  TallyPresetKey.sugaryDrinks: 'Drinks',
  TallyPresetKey.alcohol: 'Alcohol',
};

/// Names up to this length are shown in full in the List; longer ones are cut
/// to their first word so a day with several categories fits on one line.
const int tallyShortNameMaxLength = 12;

/// Short category label for the List ("Oil and spreads" → "Oil").
///
/// Rule: built-in categories with their default name use a fixed short label;
/// any other name is kept if it has at most [tallyShortNameMaxLength]
/// characters, otherwise its first word is used.
String tallyShortName(TallyCategory c) {
  final name = c.name.trim();
  final key = c.presetKey;
  if (key != null && _presetShortNames.containsKey(key)) {
    final preset = [...fixedTallyPresets, ...suggestedTallyPresets]
        .where((p) => p.key == key);
    if (preset.isNotEmpty && preset.first.name == name) {
      return _presetShortNames[key]!;
    }
  }
  if (name.length <= tallyShortNameMaxLength) return name;
  return name.split(RegExp(r'\s+')).first;
}

/// One "Oil 2" piece of a day's tally text.
class TallyTextPart {
  const TallyTextPart(this.label, {required this.overLimit});

  /// e.g. "Oil 2" or "Sweets 2, over".
  final String label;

  /// True when this category was above its daily limit on that day. Never for
  /// a goal: more than the goal is fine.
  final bool overLimit;
}

/// Text pieces for one day: categories with a count > 0, in category order.
/// An over-limit category gets ", over" appended (mockup "Sweets 2, over"),
/// so the state is readable without relying on colour alone.
/// Entries whose category is unknown (should not happen; foreign key) are
/// skipped rather than shown with a bogus name.
List<TallyTextPart> tallyTextParts(
  Iterable<TallyEntry> entriesOfDay,
  List<TallyCategory> categoriesInOrder,
) {
  final byCat = {for (final e in entriesOfDay) e.categoryId: e};
  return [
    for (final c in categoriesInOrder)
      if ((byCat[c.id]?.count ?? 0) > 0)
        TallyTextPart(
          '${tallyShortName(c)} ${byCat[c.id]!.count}'
          '${byCat[c.id]!.overLimit ? ', over' : ''}',
          overLimit: byCat[c.id]!.overLimit,
        ),
  ];
}

/// Text shown when a day has no tallies.
const String noTalliesText = 'No tallies';

/// Separator between categories (mockup: "Oil 2 · Nuts 1").
const String tallySeparator = ' · ';

/// Plain-text version of [tallyTextParts] (also used for semantics).
String tallySummary(List<TallyTextPart> parts) => parts.isEmpty
    ? noTalliesText
    : parts.map((p) => p.label).join(tallySeparator);
