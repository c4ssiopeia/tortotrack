// "New category" / "Edit category" bottom sheet of the Today screen
// (docs/v0.6/mockup/TodayAdd.dc.html, TodayAddDark.dc.html).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../database/database.dart';
import '../src/tally_presets.dart';
import '../src/theme.dart';
import 'step_button.dart';
import 'today_palette.dart';

/// Everyday examples of what one tally is, by preset key. Shown in the sheet
/// together with the approximate kcal from `presetInfo` so a tally is easy to
/// picture without weighing food.
final tallyExamples = <String, String>{
  TallyPresetKey.oil: 'Examples: 1 tbsp oil, butter, margarine or mayonnaise.',
  TallyPresetKey.nuts:
      'Examples: a small handful of nuts or seeds, 1 heaped tbsp peanut butter.',
  // Sweets: see sweetsExamples (E24); built in [_infoText] instead, because
  // the first three examples are the hint box above the paragraph.
  TallyPresetKey.sugaryDrinks:
      'Examples: cola, lemonade, iced tea, sweetened juice drinks.',
};

/// The single WHO line the add sheet shows under a picked suggestion
/// (mockup TodayAdd, decision E16). A suggestion without WHO advice
/// (cappuccino) shows its kcal info there. The full "what 1 tally is" text with
/// kcal and examples is shown in the edit/info view instead.
const suggestionWhoLines = <String, String>{
  TallyPresetKey.sugaryDrinks:
      'WHO: keep free sugars below 10% of your energy.',
  TallyPresetKey.alcohol: 'WHO: there is no safe level of alcohol.',
};

/// Unit chosen when a suggestion chip is tapped. Mockup TodayAdd pre-selects
/// "350 ml" for sugary drinks (the size the kcal info refers to), while
/// `TallyPreset.units` lists sizes in ascending order.
String suggestionDefaultUnit(TallyPreset p) =>
    p.key == TallyPresetKey.sugaryDrinks && p.units.contains('350 ml')
        ? '350 ml'
        : p.defaultUnit;

/// All presets (fixed + suggested) by key.
TallyPreset? presetByKey(String? key) {
  for (final p in [...fixedTallyPresets, ...suggestedTallyPresets]) {
    if (p.key == key) return p;
  }
  return null;
}

/// Opens the sheet. With [existing] it edits that category (rename, limit or
/// goal, archive); without it adds a new one. Writes go straight to [database];
/// the Today screen refreshes through its watch streams.
Future<void> showCategorySheet(
  BuildContext context, {
  required AppDatabase database,
  TallyCategory? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: TortoColors.of(context).background,
    // Mockup overlay: rgba(20, 18, 16, 0.55).
    barrierColor: const Color(0x8C141210),
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => CategorySheet(database: database, existing: existing),
  );
}

/// Padding of the add AND the edit sheet (mockup: `padding: 22px 20px 24px`).
const EdgeInsets sheetPadding = EdgeInsets.fromLTRB(20, 22, 20, 24);

/// Sheet content; public so tests and goldens can pump it directly.
class CategorySheet extends StatefulWidget {
  const CategorySheet({super.key, required this.database, this.existing});

  final AppDatabase database;
  final TallyCategory? existing;

  @override
  State<CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<CategorySheet> {
  late final TextEditingController _name;
  late final TextEditingController _unit;
  late final TextEditingController _note;
  late TallyKind _kind;
  late int _limit;
  bool _nameMissing = false;
  String? _error;
  bool _busy = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _unit = TextEditingController(text: e?.unit ?? '');
    _note = TextEditingController(text: e?.note ?? '');
    _kind = e?.kind ?? TallyKind.limit;
    // Mockup default for a new category: "At most 1 a day".
    _limit = e?.dailyLimit ?? 1;
  }

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    _note.dispose();
    super.dispose();
  }

  /// The preset this sheet is about: the stored key when editing (survives
  /// renames), otherwise the suggestion whose name is typed / picked.
  TallyPreset? get _preset {
    if (_isEdit) return presetByKey(widget.existing!.presetKey);
    final n = _name.text.trim();
    for (final p in suggestedTallyPresets) {
      if (p.name == n) return p;
    }
    return null;
  }

  void _pickPreset(TallyPreset p) => setState(() {
        _name.text = p.name;
        _unit.text = suggestionDefaultUnit(p);
        _kind = p.defaultLimit == null ? TallyKind.count : TallyKind.limit;
        _limit = p.defaultLimit ?? 1;
        _nameMissing = false;
        _error = null;
      });

  int get _minNumber =>
      _kind == TallyKind.goal ? TallyRules.minGoal : TallyRules.minLimit;

  /// The number for the chosen kind. A limit of 0 shows as 1 while "Goal" is
  /// selected and is 0 again after switching back.
  int get _number => _limit < _minNumber ? _minNumber : _limit;

  // Clamped here as well: several taps can arrive before the next rebuild
  // disables the button.
  void _stepLimit(int delta) => setState(() =>
      _limit = (_number + delta).clamp(_minNumber, TallyRules.maxLimit));

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _nameMissing = true);
      return;
    }
    final preset = _preset;
    final limit = _kind == TallyKind.count ? null : _number;
    // Free-text info only for custom categories; presets bring their own.
    final note = preset == null ? _note.text : widget.existing?.note;
    setState(() => _busy = true);
    try {
      if (_isEdit) {
        await widget.database.updateCategory(widget.existing!.id,
            name: _name.text,
            unit: _unit.text,
            dailyLimit: limit,
            kind: _kind,
            note: note);
      } else {
        await widget.database.addCategory(
            name: _name.text,
            unit: _unit.text,
            dailyLimit: limit,
            kind: _kind,
            note: note,
            presetKey: preset?.key);
      }
      if (mounted) Navigator.of(context).pop();
    } on TallyValidationException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _archive() async {
    final name = widget.existing!.name;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Archive $name?'),
        content: const Text('Past tallies stay.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel')),
          TextButton(
              key: const Key('categoryArchiveConfirm'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Archive')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _busy = true);
    try {
      await widget.database.archiveCategory(widget.existing!.id);
      messenger?.showSnackBar(const SnackBar(
          content: Text('Category archived. Its tallies stay in your history.')));
      if (mounted) Navigator.of(context).pop();
    } on TallyValidationException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _choice(TallyKind kind, String text) => _Choice(
        text: text,
        selected: _kind == kind,
        onTap: () => setState(() => _kind = kind),
      );

  /// Paragraph under the limit / goal controls. Add sheet: only the WHO line of a
  /// picked suggestion (E16). Edit/info view: what one tally is (kcal and
  /// examples). Custom categories: a gentle hint.
  String get _infoText {
    final p = _preset;
    if (p == null) return customCategoryHint;
    if (!_isEdit) return suggestionWhoLines[p.key] ?? p.info;
    // Sweets: the field already says "150 kcal" and the hint box shows the
    // examples, so the paragraph is only the pack rule (design review
    // v0.6.1: no help text repeated, no extra "Also 1 tally" line).
    if (p.key == TallyPresetKey.snacks) return sweetsPackLine;
    final ex = tallyExamples[p.key];
    return ex == null ? p.info : '${p.info} $ex';
  }

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final pal = TodayPalette.of(context);
    final preset = _preset;
    final sizes = preset != null && preset.units.length > 1
        ? preset.units
        : const <String>[];
    final title = _isEdit ? 'Edit category' : 'New category';
    final goal = _kind == TallyKind.goal;
    final labelStyle =
        TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.text);
    const gap = SizedBox(height: 16);

    return Padding(
      // Keeps the fields above the on-screen keyboard.
      padding:
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: sheetPadding,
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          label: title,
          explicitChildNodes: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(title,
                    style: TextStyle(
                        fontFamily: TortoFonts.heading,
                        fontWeight: FontWeight.w700,
                        fontSize: 22,
                        color: c.text)),
              ),
              if (!_isEdit) ...[
                gap,
                // Not "based on WHO advice": cappuccino is not (v0.7). The WHO
                // line shows under the suggestions it applies to.
                Text('Suggestions',
                    style: TextStyle(fontSize: 14, color: c.textMuted)),
                // 6 + 2 px chip tap margin = mockup gap 8.
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final p in suggestedTallyPresets)
                      _Chip(
                        text: p.name,
                        selected: preset?.key == p.key,
                        onTap: () => _pickPreset(p),
                        fontSize: 15,
                        hPad: 14,
                      ),
                  ],
                ),
              ],
              gap,
              Text('Name', style: labelStyle),
              const SizedBox(height: 6),
              _Field(
                fieldKey: const Key('categoryName'),
                controller: _name,
                hint: 'Bread',
                maxLength: TallyRules.maxNameLength,
                semanticLabel: 'Name',
                onChanged: (_) => setState(() {
                  _nameMissing = false;
                  _error = null;
                }),
              ),
              if (_nameMissing) ...[
                const SizedBox(height: 6),
                Semantics(
                  liveRegion: true,
                  child: Text('Please enter a name.',
                      style: TextStyle(fontSize: 14, color: c.link)),
                ),
              ],
              gap,
              Text('One tally is', style: labelStyle),
              const SizedBox(height: 6),
              _Field(
                fieldKey: const Key('categoryUnit'),
                controller: _unit,
                hint: '50 g',
                maxLength: TallyRules.maxUnitLength,
                semanticLabel: 'One tally is',
                onChanged: (_) => setState(() {}),
              ),
              if (sizes.isNotEmpty) ...[
                // 6 + 2 px chip tap margin = mockup gap 6 + margin 2.
                const SizedBox(height: 6),
                Semantics(
                  label: 'Common sizes',
                  explicitChildNodes: true,
                  child: Wrap(
                    spacing: 6,
                    children: [
                      for (final s in sizes)
                        _Chip(
                          text: s,
                          selected: _unit.text.trim() == s,
                          onTap: () => setState(() => _unit.text = s),
                          fontSize: 14,
                          hPad: 12,
                        ),
                    ],
                  ),
                ),
              ],
              gap,
              Row(
                children: [
                  Expanded(child: _choice(TallyKind.limit, 'Limit (at most)')),
                  const SizedBox(width: 6),
                  Expanded(child: _choice(TallyKind.goal, 'Goal (at least)')),
                ],
              ),
              const SizedBox(height: 6),
              _choice(TallyKind.count, 'Just count'),
              if (_kind != TallyKind.count) ...[
                gap,
                Row(
                  children: [
                    Expanded(
                      child: Text(
                          '${goal ? 'At least' : 'At most'} $_number a day',
                          key: const Key('categoryLimitText'),
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: c.text)),
                    ),
                    StepButton(
                      glyph: '−',
                      semanticLabel: 'Lower daily ${goal ? 'goal' : 'limit'}',
                      onPressed: _number > _minNumber
                          ? () => _stepLimit(-1)
                          : null,
                      background: pal.sheetControl,
                      foreground: c.text,
                    ),
                    const SizedBox(width: 6),
                    StepButton(
                      glyph: '+',
                      semanticLabel: 'Raise daily ${goal ? 'goal' : 'limit'}',
                      onPressed: _number < TallyRules.maxLimit
                          ? () => _stepLimit(1)
                          : null,
                      background: pal.sheetControl,
                      foreground: c.text,
                    ),
                  ],
                ),
              ],
              if (preset == null) ...[
                gap,
                Text('What 1 tally is (optional)', style: labelStyle),
                const SizedBox(height: 6),
                _Field(
                  fieldKey: const Key('categoryNote'),
                  controller: _note,
                  hint: 'e.g. 1 slice ≈ 100 kcal',
                  maxLength: TallyRules.maxNoteLength,
                  semanticLabel: 'What 1 tally is, optional',
                ),
              ],
              gap,
              if (_isEdit && preset?.key == TallyPresetKey.snacks) ...[
                // E24: what 150 kcal look like, one example per line.
                Container(
                  key: const Key('sweetsHint'),
                  decoration: BoxDecoration(
                      color: c.hint, borderRadius: BorderRadius.circular(12)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Text(sweetsHintLines,
                      style: TextStyle(
                          fontSize: 14, height: 20 / 14, color: c.hintOn)),
                ),
                const SizedBox(height: 8),
              ],
              Text(_infoText,
                  style: TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      color: c.textMuted)),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(_error!,
                      key: const Key('categoryError'),
                      style: TextStyle(fontSize: 14, color: c.link)),
                ),
              ],
              gap,
              Row(
                children: [
                  Expanded(
                    child: _Button(
                      text: 'Cancel',
                      background: pal.sheetControl,
                      foreground: c.text,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Button(
                      key: const Key('categorySave'),
                      text: _isEdit ? 'Save' : 'Add category',
                      background: c.selection,
                      foreground: c.onSelection,
                      fontWeight: pal.selectedLabelWeight,
                      onTap: _busy ? null : _save,
                    ),
                  ),
                ],
              ),
              if (_isEdit) ...[
                // 16 px like the other sections. Colour c.link has 7.4 : 1
                // (light, on #F3F3F1) and 8.8 : 1 (dark, on #161514).
                const SizedBox(height: 16),
                SizedBox(
                  height: 48,
                  child: TextButton(
                    key: const Key('categoryArchive'),
                    onPressed: _busy ? null : _archive,
                    style: TextButton.styleFrom(
                      foregroundColor: c.link,
                      // ButtonStyle.textStyle replaces (not merges) the
                      // theme style, so the family must be named here.
                      textStyle: const TextStyle(
                          fontFamily: TortoFonts.body,
                          fontSize: 15,
                          fontWeight: FontWeight.w600),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Archive category'),
                  ),
                ),
                Text('Archived categories disappear from Today; '
                    'their past tallies are kept.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: c.textMuted)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Text field in the mockup style (48 px, 12 px radius, 1 px outline).
class _Field extends StatelessWidget {
  const _Field({
    required this.fieldKey,
    required this.controller,
    required this.hint,
    required this.maxLength,
    required this.semanticLabel,
    this.onChanged,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String hint;
  final int maxLength;
  final String semanticLabel;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    OutlineInputBorder border(Color color, double w) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: w));
    return SizedBox(
      height: 48,
      child: Semantics(
        label: semanticLabel,
        child: TextField(
          key: fieldKey,
          controller: controller,
          onChanged: onChanged,
          // Hard cap while typing; the database re-validates (rune count,
          // control characters) and its message is shown if it still fails.
          inputFormatters: [
            LengthLimitingTextInputFormatter(maxLength),
            FilteringTextInputFormatter.deny(RegExp(r'[\x00-\x1F\x7F]')),
          ],
          textAlignVertical: TextAlignVertical.center,
          // Fill the 48 px box like the mockup input.
          expands: true,
          maxLines: null,
          style: TextStyle(fontSize: 16, color: c.text),
          cursorColor: c.text,
          decoration: InputDecoration(
            isDense: true,
            hintText: hint,
            hintStyle: TextStyle(fontSize: 16, color: c.textMuted),
            filled: true,
            fillColor: c.card,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14),
            enabledBorder: border(c.outline, 1),
            focusedBorder: border(c.focus, 2),
          ),
        ),
      ),
    );
  }
}

/// Toggle chip (suggestions and common sizes): 44 px visible, 48 px to tap.
class _Chip extends StatelessWidget {
  const _Chip({
    required this.text,
    required this.selected,
    required this.onTap,
    required this.fontSize,
    required this.hPad,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;
  final double fontSize;
  final double hPad;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final pal = TodayPalette.of(context);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        // 2 px transparent margin above and below: 44 px visible, 48 px tap.
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Material(
              color: selected ? c.selection : pal.sheetControl,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Container(
                  height: 44,
                  padding: EdgeInsets.symmetric(horizontal: hPad),
                  // widthFactor 1: shrink-wrap the label (a plain alignment
                  // would stretch the chip to the full Wrap width).
                  child: Center(
                    widthFactor: 1,
                    child: Text(text,
                      style: TextStyle(
                          fontSize: fontSize,
                          fontWeight: selected
                              ? pal.selectedLabelWeight
                              : FontWeight.w600,
                          color: selected ? c.onSelection : c.text)),
                  ),
                ),
              ),
            ),
        ),
      ),
    );
  }
}

/// "Limit" / "Goal" / "Just count" segment (48 px, the touch minimum).
class _Choice extends StatelessWidget {
  const _Choice(
      {required this.text, required this.selected, required this.onTap});

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return Semantics(
      selected: selected,
      child: _Button(
        text: text,
        height: 48,
        fontSize: 15,
        background: selected ? c.selection : TodayPalette.of(context).sheetControl,
        foreground: selected ? c.onSelection : c.text,
        fontWeight: selected
            ? TodayPalette.of(context).selectedLabelWeight
            : FontWeight.w600,
        onTap: onTap,
      ),
    );
  }
}

/// Filled rounded button (Cancel / Save / segments).
class _Button extends StatelessWidget {
  const _Button({
    super.key,
    required this.text,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.height = 50,
    this.fontSize = 16,
    this.fontWeight = FontWeight.w600,
  });

  final String text;
  final Color background;
  final Color foreground;
  final VoidCallback? onTap;
  final double height;
  final double fontSize;
  final FontWeight fontWeight;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: height,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          // One line: with a large system font the label shrinks instead of
          // being cut off.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(text,
                style: TextStyle(
                    fontSize: fontSize,
                    fontWeight: fontWeight,
                    color: foreground)),
          ),
        ),
      ),
    );
  }
}
