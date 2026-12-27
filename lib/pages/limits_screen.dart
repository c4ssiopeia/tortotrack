import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart';
import '../database/database.dart';
import '../database/weight_entry.dart';
import '../src/energy_prefs.dart';
import '../src/limits.dart';
import '../src/number_format.dart';
import '../src/theme.dart';
import '../widgets/step_button.dart';
import 'why_screen.dart';

// "Suggested limits" page (Lastenheft: "Suggested limits" + "Berechnung";
// look: docs/v0.6/mockup/Limits.dc.html).
//
// Split in two parts:
// * [LimitsForm] — pure, immutable state + validation + maths (unit-tested,
//   no Flutter widgets involved);
// * [LimitsScreen] — the widget, which only renders a LimitsForm and wires
//   the buttons. Its I/O (trend, saved inputs, applying limits) is injected
//   via [LimitsDeps] so widget tests run without a database.
//
// Nothing is applied before "Use these limits" is pressed. The limits stay
// freely editable on the Today screen afterwards.
//
// Lose / Maintain / Gain is set only in Settings; this page reads it live and
// never writes it.

/// Kilograms per pound (same factor as lib/src/number_format.dart).
const double kgPerLb = 1 / 2.20462;

/// Accepted input ranges. Outside these the page shows a message and the
/// "Use these limits" button stays disabled. The daily use has no range (owner
/// decision, v0.7): any number above 0 is accepted.
const double minWeightKg = 30;
const double maxWeightKg = 300;
const int maxAge = 100;

/// Step of the "Eat less by" / "Eat more by" stepper (mockup: 50 kcal).
const int kcalStep = 50;

/// Parses a user-typed number; accepts ',' or '.' as decimal separator.
/// Returns null for empty or malformed text.
double? parseUserNumber(String text) {
  final t = text.trim().replaceAll(',', '.');
  if (t.isEmpty || t.length > 8) return null;
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(t)) return null;
  return double.tryParse(t);
}

/// Latest value of the trend line (EMA) over all weight entries, or null
/// when there are no weights yet.
double? latestTrendKg(List<WeightEntry> entries) {
  if (entries.isEmpty) return null;
  final trend = calculateTrend({for (final e in entries) e.date: e.weightKg});
  if (trend.isEmpty) return null;
  final last = (trend.keys.toList()..sort()).last;
  return trend[last];
}

/// Immutable state of the Suggested limits form.
@immutable
class LimitsForm {
  const LimitsForm({
    required this.trendKg,
    this.source = EnergySource.myValue,
    this.kcalText = '',
    this.weightText = '',
    this.storedWeightKg,
    this.ageText = '',
    this.sex = Sex.female,
    this.activity = Activity.low,
    this.goal = WeightGoal.lose,
    this.deficitKcal = defaultDeficitKcal,
    this.surplusKcal = defaultSurplusKcal,
    this.useLbs = false,
  });

  /// Current trend weight in kg; null = no weights entered yet.
  final double? trendKg;
  final EnergySource source;

  /// Raw texts of the input fields (validated in [error]).
  final String kcalText;

  /// "Weight back then" in the display unit (kg or lbs, see [useLbs]).
  final String weightText;

  /// The saved "Weight back then". Its text is rounded to 0.1 kg or lbs, so
  /// [measuredWeightKg] uses this exact value as long as the text still is the
  /// one shown for it.
  final double? storedWeightKg;
  final String ageText;
  final Sex sex;
  final Activity activity;

  /// The app setting, passed in by the page; not an input of this form.
  final WeightGoal goal;

  /// Requested deficit; the effective one is [effectiveDeficit].
  final int deficitKcal;

  /// Requested surplus ("Eat more by"), used for Gain only.
  final int surplusKcal;
  final bool useLbs;

  static String _num(double? v, int decimals) {
    if (v == null) return '';
    final s = v.toStringAsFixed(decimals);
    // Drop a trailing ".0" so "2500" stays "2500".
    return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
  }

  /// Text of the weight field for a stored weight.
  static String _weightText(double? kg, bool useLbs) =>
      _num(kg == null || !useLbs ? kg : kg / kgPerLb, 1);

  /// Builds the form from saved inputs (EnergyPrefs). Weight is converted to
  /// the display unit; out-of-range stored values are kept as text and simply
  /// show the validation message.
  factory LimitsForm.fromInputs(
    EnergyInputs e, {
    required double? trendKg,
    required WeightGoal goal,
    required bool useLbs,
  }) {
    return LimitsForm(
      trendKg: trendKg,
      source: e.source ?? EnergySource.myValue,
      kcalText: _num(e.measuredKcal, 0),
      weightText: _weightText(e.measuredWeightKg, useLbs),
      storedWeightKg: e.measuredWeightKg,
      ageText: e.age?.toString() ?? '',
      sex: e.sex ?? Sex.female,
      activity: e.activity ?? Activity.low,
      goal: goal,
      deficitKcal: e.deficitKcal ?? defaultDeficitKcal,
      surplusKcal: clampSurplus(e.surplusKcal ?? defaultSurplusKcal),
      useLbs: useLbs,
    );
  }

  LimitsForm copyWith({
    EnergySource? source,
    String? kcalText,
    String? weightText,
    String? ageText,
    Sex? sex,
    Activity? activity,
    WeightGoal? goal,
    int? deficitKcal,
    int? surplusKcal,
  }) => LimitsForm(
    trendKg: trendKg,
    source: source ?? this.source,
    kcalText: kcalText ?? this.kcalText,
    weightText: weightText ?? this.weightText,
    storedWeightKg: storedWeightKg,
    ageText: ageText ?? this.ageText,
    sex: sex ?? this.sex,
    activity: activity ?? this.activity,
    goal: goal ?? this.goal,
    deficitKcal: deficitKcal ?? this.deficitKcal,
    surplusKcal: surplusKcal ?? this.surplusKcal,
    useLbs: useLbs,
  );

  bool get isEstimate => source == EnergySource.estimate;

  /// Measured energy use in kcal if valid.
  double? get measuredKcal {
    final v = parseUserNumber(kcalText);
    return v != null && v.isFinite && v > 0 ? v : null;
  }

  /// "Weight back then" in kg if valid: the exact stored value while the field
  /// still shows it, otherwise what was typed.
  double? get measuredWeightKg {
    final v = parseUserNumber(weightText);
    if (v == null) return null;
    final stored = storedWeightKg;
    final kg = stored != null && weightText == _weightText(stored, useLbs)
        ? stored
        : (useLbs ? v * kgPerLb : v);
    return kg >= minWeightKg && kg <= maxWeightKg ? kg : null;
  }

  /// Age in whole years if valid.
  int? get age {
    final t = ageText.trim();
    if (!RegExp(r'^\d{1,3}$').hasMatch(t)) return null;
    final a = int.parse(t);
    return a >= minEstimateAge && a <= maxAge ? a : null;
  }

  /// First problem that blocks a suggestion, as a user-facing sentence;
  /// null when the form is complete and valid.
  String? get error {
    if (trendKg == null) {
      return 'Enter a weight on Today first. The limits follow your trend.';
    }
    if (isEstimate) {
      if (age == null) return 'Enter an age from $minEstimateAge to $maxAge.';
    } else {
      if (measuredKcal == null) {
        return 'Enter your daily use, more than 0 kcal.';
      }
      if (measuredWeightKg == null) {
        final lo = useLbs
            ? (minWeightKg / kgPerLb).round()
            : minWeightKg.round();
        final hi = useLbs
            ? (maxWeightKg / kgPerLb).round()
            : maxWeightKg.round();
        return 'Enter your weight back then, from $lo to $hi ${useLbs ? 'lbs' : 'kg'}.';
      }
      final adjusted = myValueKcal(
        measuredKcal: measuredKcal!,
        weightAtMeasurementKg: measuredWeightKg!,
        trendKg: trendKg!,
      );
      // A small use measured at a much higher weight can end up at or below
      // 0 (15 kcal per kg of trend change): no basis for a target.
      if (!adjusted.isFinite || adjusted <= 0) {
        return 'Adjusted to your trend, your daily use would be 0 kcal or '
            'less. Please check both numbers.';
      }
    }
    return null;
  }

  /// Energy use in kcal/day at the current trend, or null while [error].
  double? get useKcal {
    if (error != null) return null;
    final trend = trendKg!;
    return isEstimate
        ? estimatedUseKcal(
            sex: sex,
            age: age!,
            weightKg: trend,
            activity: activity,
          )
        : myValueKcal(
            measuredKcal: measuredKcal!,
            weightAtMeasurementKg: measuredWeightKg!,
            trendKg: trend,
          );
  }

  /// Upper end of the stepper: the energy use itself (target 0).
  int? get maxDeficit {
    final use = useKcal;
    return use == null ? null : maxDeficitFor(use);
  }

  /// Deficit actually used: the requested one, but at most the energy use.
  int get effectiveDeficit {
    final use = useKcal;
    return use == null ? deficitKcal : clampDeficit(deficitKcal, use);
  }

  // The steppers change the REQUESTED deficit; the energy use only limits what
  // is calculated and shown. With "25" typed on the way to "2500", a tap on −
  // makes 350 out of 400, not 0.
  bool get canLowerDeficit => useKcal != null && effectiveDeficit > 0;
  bool get canRaiseDeficit => useKcal != null && effectiveDeficit < maxDeficit!;

  LimitsForm lowerDeficit() => canLowerDeficit
      ? copyWith(deficitKcal: math.max(0, deficitKcal - kcalStep))
      : this;

  LimitsForm raiseDeficit() => canRaiseDeficit
      ? copyWith(deficitKcal: deficitKcal + kcalStep)
      : this;

  bool get canLowerSurplus => useKcal != null && surplusKcal > 0;
  bool get canRaiseSurplus => useKcal != null && surplusKcal < maxSurplusKcal;

  LimitsForm lowerSurplus() => canLowerSurplus
      ? copyWith(surplusKcal: clampSurplus(surplusKcal - kcalStep))
      : this;

  LimitsForm raiseSurplus() => canRaiseSurplus
      ? copyWith(surplusKcal: clampSurplus(surplusKcal + kcalStep))
      : this;

  /// The suggestion, or null while the form has an [error].
  SuggestedLimits? get suggestion {
    final use = useKcal;
    if (use == null) return null;
    return suggestLimits(
      useKcal: use,
      goal: goal,
      deficitKcal: deficitKcal,
      surplusKcal: surplusKcal,
    );
  }

  /// Whether to show the neutral "very low target" note. Compared with the
  /// own basal metabolic rate where the page knows it (Estimate mode).
  bool get showLowTargetNote {
    final target = suggestion?.targetKcal;
    if (target == null) return false;
    return isLowTarget(
      target,
      bmrKcal: isEstimate
          ? basalMetabolicRate(sex: sex, age: age!, weightKg: trendKg!)
          : null,
    );
  }

  /// Inputs to store via EnergyPrefs. Only valid values are written, so an
  /// empty or invalid field never overwrites a saved value. [basisKg] is the
  /// trend the current limits are based on (kept unless limits are applied).
  /// [typing]: a number field is still being edited, so keep the typed numbers
  /// of [previous].
  EnergyInputs toInputs({
    required EnergyInputs previous,
    required double? basisKg,
    bool typing = false,
  }) => EnergyInputs(
    source: source,
    measuredKcal: (typing ? null : measuredKcal) ?? previous.measuredKcal,
    measuredWeightKg:
        (typing ? null : measuredWeightKg) ?? previous.measuredWeightKg,
    age: (typing ? null : age) ?? previous.age,
    sex: sex,
    activity: activity,
    // As requested, not [effectiveDeficit]: a half-typed daily use ("2" on
    // the way to "2500") must not shrink the saved deficit.
    deficitKcal: deficitKcal,
    surplusKcal: surplusKcal,
    limitsBasisKg: basisKg,
  );
}

/// I/O of the page; every field defaults to the real app implementation.
class LimitsDeps {
  const LimitsDeps({
    this.loadTrendKg,
    this.loadInputs,
    this.saveInputs,
    this.applyLimits,
  });

  final Future<double?> Function()? loadTrendKg;
  final Future<EnergyInputs> Function()? loadInputs;
  final Future<void> Function(EnergyInputs)? saveInputs;
  final Future<void> Function(SuggestedLimits)? applyLimits;

  Future<double?> trend() =>
      (loadTrendKg ?? () async => latestTrendKg(await db.getAllEntries()))();
  Future<EnergyInputs> inputs() => (loadInputs ?? EnergyPrefs.load)();
  Future<void> save(EnergyInputs e) => (saveInputs ?? EnergyPrefs.save)(e);
  Future<void> apply(SuggestedLimits s) =>
      (applyLimits ?? db.applySuggestedLimits)(s);
}

/// For the Today screen: true when the trend moved 5 kg or more away from
/// the weight the current limits were based on, so new limits should be
/// OFFERED (e.g. a hint linking to this page). Never changes anything.
Future<bool> shouldOfferNewLimits({
  LimitsDeps deps = const LimitsDeps(),
}) async {
  final trend = await deps.trend();
  if (trend == null) return false;
  final inputs = await deps.inputs();
  return needsNewLimits(trendKg: trend, basisKg: inputs.limitsBasisKg);
}

/// Opens the Suggested limits page from the Today tab (wired in
/// lib/main.dart). It is pushed on the app's root navigator, so it covers the
/// tab bar like a normal detail page; system back or "Back to today" return.
/// The future completes when the page is closed. [deps]: see [LimitsDeps].
Future<void> openSuggestedLimits(
  BuildContext context, {
  LimitsDeps deps = const LimitsDeps(),
}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => Scaffold(
          backgroundColor: TortoColors.of(ctx).background,
          body: SafeArea(
            child: LimitsScreen(deps: deps, backLabel: 'Back to today'),
          ),
        ),
      ),
    );

class LimitsScreen extends StatefulWidget {
  const LimitsScreen({
    super.key,
    this.deps = const LimitsDeps(),
    this.backLabel = 'Back to settings',
  });

  final LimitsDeps deps;

  /// Text of the back link at the top (opened from Settings or Today).
  final String backLabel;

  @override
  State<LimitsScreen> createState() => _LimitsScreenState();
}

class _LimitsScreenState extends State<LimitsScreen>
    with WidgetsBindingObserver {
  LimitsForm? _form;
  EnergyInputs _saved = const EnergyInputs();
  bool _applying = false;

  /// A number field is being edited and not saved yet, see [_type].
  bool _typing = false;

  final _kcal = TextEditingController();
  final _weight = TextEditingController();
  final _age = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    goalNotifier.addListener(_onGoalChanged);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    goalNotifier.removeListener(_onGoalChanged);
    _kcal.dispose();
    _weight.dispose();
    _age.dispose();
    super.dispose();
  }

  // Android may end the app in the background without another word, so typing is
  // over once the app is no longer visible. "hidden" is the first state that
  // says so and always comes before "paused". "inactive" would be too early: the
  // app is still visible then, e.g. behind a system dialog. The keyboard changes
  // none of these states.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden) _doneTyping();
  }

  // Settings changed while the page is open: show the new target. Category
  // limits only change through "Use these limits".
  void _onGoalChanged() {
    final form = _form;
    if (form == null) return; // _load reads the current value
    setState(() => _form = form.copyWith(goal: goalNotifier.value));
  }

  Future<void> _load() async {
    final trend = await widget.deps.trend();
    final saved = await widget.deps.inputs();
    if (!mounted) return;
    final form = LimitsForm.fromInputs(
      saved,
      trendKg: trend,
      goal: goalNotifier.value,
      useLbs: useLbsNotifier.value,
    );
    _kcal.text = form.kcalText;
    _weight.text = form.weightText;
    _age.text = form.ageText;
    setState(() {
      _saved = saved;
      _form = form;
    });
  }

  /// A stepper or pill: updates the form and stores what was tapped (never the
  /// limits themselves). A number still being typed stays unsaved.
  /// Takes a function of the CURRENT form, so two quick events before a
  /// rebuild cannot overwrite each other with a stale copy.
  void _update(LimitsForm Function(LimitsForm) change) {
    setState(() => _form = change(_form!));
    _saveInputs();
  }

  /// A number field changed: show the result at once, but save only when the
  /// user is done ([_doneTyping]), so "25" on the way to "2500" is not stored.
  void _type(LimitsForm Function(LimitsForm) change) {
    setState(() => _form = change(_form!));
    _typing = true;
  }

  /// A number field was submitted or lost the focus (also by leaving the page or
  /// switching tabs), or the app went to the background.
  void _doneTyping() {
    if (!_typing) return;
    _typing = false;
    _saveInputs();
  }

  void _saveInputs() {
    final inputs = _form!.toInputs(
      previous: _saved,
      basisKg: _saved.limitsBasisKg,
      typing: _typing,
    );
    _saved = inputs;
    widget.deps.save(inputs);
  }

  Future<void> _apply() async {
    final form = _form;
    final s = form?.suggestion;
    if (form == null || s == null || _applying) return;
    setState(() => _applying = true);
    try {
      await widget.deps.apply(s);
      final inputs = form.toInputs(previous: _saved, basisKg: form.trendKg);
      _saved = inputs;
      _typing = false;
      await widget.deps.save(inputs);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('Could not save the limits. Please try again.'),
          ),
        );
      }
      return;
    } finally {
      // Always re-enable the button, also after an error.
      if (mounted) setState(() => _applying = false);
    }
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(
        content: Text('New limits saved. You can still change each one.'),
      ),
    );
    // Mockup: the button leads to Today, where the new limits show up.
    final tabs = DefaultTabController.maybeOf(context);
    Navigator.of(context).maybePop();
    tabs?.animateTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final form = _form;
    final c = TortoColors.of(context);
    if (form == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final s = form.suggestion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            // Same top padding as the other sub-pages (shared header at the
            // same height); 12 px rhythm between blocks as in the mockup.
            // The button is pinned BELOW this scroll area (not on top of
            // it), so 24 px bottom padding is enough to end the note clear
            // of the button's top edge when scrolled to the end.
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SubPageHeader('Suggested limits', backLabel: widget.backLabel),
                if (form.trendKg != null &&
                    needsNewLimits(
                      trendKg: form.trendKg!,
                      basisKg: _saved.limitsBasisKg,
                    )) ...[
                  const SizedBox(height: 12),
                  _NewLimitsHint(
                    trendKg: form.trendKg!,
                    basisKg: _saved.limitsBasisKg!,
                    useLbs: form.useLbs,
                  ),
                ],
                const SizedBox(height: 12),
                _inputsCard(context, form),
                const SizedBox(height: 12),
                if (s != null)
                  _ResultCard(form: form, limits: s)
                else
                  _MessageCard(form.error!),
                if (s != null) ...[
                  if (form.showLowTargetNote) ...[
                    // Information, not a warning: muted, no icon, and the
                    // button below stays enabled (owner decision, v0.7).
                    const SizedBox(height: 12),
                    Text(
                      // Short enough for one line at 390 dp.
                      'This is a very low target. Many people need more.',
                      key: const Key('lowTargetNote'),
                      style: TextStyle(
                        fontSize: 14,
                        height: 20 / 14,
                        color: c.textMuted,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    _note(form),
                    style: TextStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      color: c.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: SizedBox(
            height: 50,
            child: FilledButton(
              key: const Key('useLimits'),
              onPressed: s == null || _applying ? null : _apply,
              style: FilledButton.styleFrom(
                // Mockup: gold button in both modes.
                backgroundColor: c.tabIndicator,
                foregroundColor: const Color(0xFF2E2A26),
                disabledBackgroundColor: c.control,
                disabledForegroundColor: c.textMuted,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontFamily: TortoFonts.body,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Use these limits'),
            ),
          ),
        ),
      ],
    );
  }

  String _note(LimitsForm form) {
    final use = form.useKcal!.round();
    final head = form.isEstimate
        ? 'Estimated use: '
        : 'Your use, adjusted to '
              '${formatWeight(form.trendKg!, form.useLbs, decimals: 1)}: ';
    // The button also changes what the numbers mean, so say it beforehand.
    final kinds = form.goal == WeightGoal.gain
        ? 'Oil and nuts become goals, sweets stay a limit. '
        : '';
    return '$head$use kcal. ${kinds}The numbers are a scaled starting point. '
        'You can change every one.';
  }

  Widget _inputsCard(BuildContext context, LimitsForm form) {
    final unit = form.useLbs ? 'lbs' : 'kg';
    return Container(
      decoration: BoxDecoration(
        color: TortoColors.of(context).card,
        borderRadius: BorderRadius.circular(18),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        children: [
          _LabelRow(
            height: 48,
            title: 'Current weight',
            subtitle: 'always from your trend',
            trailing: Text(
              form.trendKg == null
                  ? '—'
                  : formatWeight(form.trendKg!, form.useLbs, decimals: 1),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          _ChoiceRow<EnergySource>(
            label: 'Energy use',
            value: form.source,
            options: const {
              EnergySource.myValue: 'My value',
              EnergySource.estimate: 'Estimate',
            },
            onPick: (v) {
              // Another source takes the edited field away: typing is over.
              if (v != form.source) _doneTyping();
              _update((f) => f.copyWith(source: v));
            },
          ),
          if (!form.isEstimate) ...[
            _LabelRow(
              title: 'My daily use',
              subtitle: 'everything you burn',
              trailing: _NumberField(
                key: const Key('kcalField'),
                controller: _kcal,
                unit: 'kcal',
                invalid: form.measuredKcal == null,
                decimals: false,
                onChanged: (t) => _type((f) => f.copyWith(kcalText: t)),
                onDone: _doneTyping,
              ),
            ),
            _LabelRow(
              title: 'Weight back then',
              subtitle: 'when you measured it',
              trailing: _NumberField(
                key: const Key('weightField'),
                controller: _weight,
                unit: unit,
                invalid: form.measuredWeightKg == null,
                decimals: true,
                onChanged: (t) => _type((f) => f.copyWith(weightText: t)),
                onDone: _doneTyping,
              ),
            ),
          ] else ...[
            _LabelRow(
              title: 'Age',
              subtitle: 'from $minEstimateAge',
              trailing: _NumberField(
                key: const Key('ageField'),
                controller: _age,
                unit: '',
                invalid: form.age == null,
                decimals: false,
                onChanged: (t) => _type((f) => f.copyWith(ageText: t)),
                onDone: _doneTyping,
              ),
            ),
            _ChoiceRow<Sex>(
              label: 'Formula',
              value: form.sex,
              options: const {Sex.female: 'Women', Sex.male: 'Men'},
              onPick: (v) => _update((f) => f.copyWith(sex: v)),
            ),
            _ChoiceRow<Activity>(
              label: 'Activity',
              value: form.activity,
              options: const {
                Activity.low: 'Low',
                Activity.medium: 'Medium',
                Activity.high: 'High',
              },
              onPick: (v) => _update((f) => f.copyWith(activity: v)),
            ),
          ],
          ...switch (form.goal) {
            WeightGoal.lose => [
              _KcalStepper(
                title: 'Eat less by',
                name: 'deficit',
                value: form.effectiveDeficit,
                onLower: form.canLowerDeficit
                    ? () => _update((f) => f.lowerDeficit())
                    : null,
                onRaise: form.canRaiseDeficit
                    ? () => _update((f) => f.raiseDeficit())
                    : null,
              ),
            ],
            WeightGoal.gain => [
              _KcalStepper(
                title: 'Eat more by',
                name: 'surplus',
                value: form.surplusKcal,
                onLower: form.canLowerSurplus
                    ? () => _update((f) => f.lowerSurplus())
                    : null,
                onRaise: form.canRaiseSurplus
                    ? () => _update((f) => f.raiseSurplus())
                    : null,
              ),
            ],
            WeightGoal.maintain => const <Widget>[],
          },
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Building blocks (sizes from the mockup)
// ---------------------------------------------------------------------------

/// Title + muted subtitle left, [trailing] right.
class _LabelRow extends StatelessWidget {
  const _LabelRow({
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.height = 54,
  });
  final String title;
  final String subtitle;
  final Widget trailing;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    // Min height, not fixed: rows grow with the system font size.
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.text,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 13, color: c.textMuted),
                ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

/// "Eat less by" / "Eat more by": the kcal a day between − and +.
class _KcalStepper extends StatelessWidget {
  const _KcalStepper({
    required this.title,
    required this.name,
    required this.value,
    required this.onLower,
    required this.onRaise,
  });
  final String title;

  /// "deficit" or "surplus": button labels and the key of the number.
  final String name;
  final int value;
  final VoidCallback? onLower;
  final VoidCallback? onRaise;

  @override
  Widget build(BuildContext context) => _LabelRow(
    title: title,
    subtitle: 'kcal a day',
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _button(context, '−', 'Lower $name', Alignment.centerLeft, onLower),
        // 52 px between the visible squares, 4 px on each side are part of
        // the buttons' touch areas.
        SizedBox(
          width: 44,
          // Four digits fit; more, or a large system font, shrink instead of
          // wrapping.
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$value',
              key: Key('${name}Value'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
          ),
        ),
        _button(context, '+', 'Raise $name', Alignment.centerRight, onRaise),
      ],
    ),
  );

  /// 44 px visible, 48 px to tap; [alignment] puts the extra space inside, so
  /// that the squares line up with the rows above.
  Widget _button(
    BuildContext context,
    String glyph,
    String label,
    Alignment alignment,
    VoidCallback? onTap,
  ) {
    final c = TortoColors.of(context);
    return Tooltip(
      message: label,
      excludeFromSemantics: true, // the button has the same label
      child: StepButton(
        glyph: glyph,
        semanticLabel: label,
        onPressed: onTap,
        background: c.control,
        foreground: onTap != null
            ? c.text
            : c.textMuted.withValues(alpha: 0.5),
        size: 44,
        fontSize: 22,
        alignment: alignment,
      ),
    );
  }
}

/// Label left, a group of pill buttons right (mockup "Energy use" ...).
class _ChoiceRow<T> extends StatelessWidget {
  const _ChoiceRow({
    required this.label,
    required this.value,
    required this.options,
    required this.onPick,
  });
  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onPick;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c.text,
            ),
          ),
          const SizedBox(width: 10),
          // Wrap: with a large system font the pills move to a second line
          // instead of overflowing.
          Expanded(
            child: Padding(
              // Plus 2 px touch margin of the pills = 4 px, also between runs.
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                children: [
                  for (final MapEntry(key: v, value: text) in options.entries)
                    _Pill(
                      text: text,
                      selected: v == value,
                      onTap: () => onPick(v),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 44 px visible, 48 px to tap.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.selected,
    required this.onTap,
  });
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      // Makes the transparent margin tappable, too. The inner InkWell wins
      // when the pill itself is hit, so a tap never counts twice.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Material(
            color: selected ? c.selection : c.control,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              // One node for screen readers: the 48 px one above.
              excludeFromSemantics: true,
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                // widthFactor 1: as wide as its label, not the row.
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: selected ? c.onSelection : c.text,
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

/// 84×44 number box with the unit right of it (mockup inputs).
class _NumberField extends StatelessWidget {
  const _NumberField({
    super.key,
    required this.controller,
    required this.unit,
    required this.invalid,
    required this.decimals,
    required this.onChanged,
    required this.onDone,
  });
  final TextEditingController controller;
  final String unit;
  final bool invalid;
  final bool decimals;
  final ValueChanged<String> onChanged;

  /// Submitted or focus lost.
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
    );
    final edge = invalid ? c.awayFromGoal : c.outline;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 84,
          height: 44,
          child: Focus(
            // Only listens: the text field inside takes the focus.
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: (focused) {
              if (!focused) onDone();
            },
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: (_) => onDone(),
              textAlign: TextAlign.right,
              keyboardType: TextInputType.numberWithOptions(decimal: decimals),
              // Length and character whitelist: the value is checked in
              // LimitsForm, this only keeps garbage out of the field. Five
              // digits are far above any real daily use and stay readable.
              inputFormatters: [
                FilteringTextInputFormatter.allow(
                  decimals ? RegExp(r'[0-9.,]') : RegExp(r'[0-9]'),
                ),
                LengthLimitingTextInputFormatter(decimals ? 6 : 5),
              ],
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: c.text,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: c.card,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                enabledBorder: border(edge, invalid ? 2 : 1),
                focusedBorder: border(invalid ? c.awayFromGoal : c.focus, 2),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 32,
          child: Text(unit, style: TextStyle(fontSize: 15, color: c.text)),
        ),
      ],
    );
  }
}

/// Dark result card: daily target and one row per fixed category.
class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.form, required this.limits});
  final LimitsForm form;
  final SuggestedLimits limits;

  // Mockup colours of the result card (same in both modes, except the card).
  static const _muted = Color(0xFFD9D4CC);
  static const _link = Color(0xFFF0D497);

  static const _eatLancet =
      'https://eatforum.org/wp-content/uploads/2026/04/EL_Summary-Report_2025_v1.pdf';
  static const _who =
      'https://www.who.int/europe/news-room/fact-sheets/item/nutrition---maintaining-a-healthy-lifestyle';
  static const _fao = 'https://www.fao.org/4/Y5686e/y5686e07.htm';

  static String _tallies(int n) => n == 1 ? '1 tally' : '$n tallies';

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final use = form.useKcal!.round();
    final target = limits.targetKcal;
    final sum = switch (form.goal) {
      WeightGoal.lose => '$use − ${use - target}',
      WeightGoal.gain => '$use + ${target - use}',
      WeightGoal.maintain => 'same as your use',
    };
    const white = Color(0xFFFFFFFF);
    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF2C2925) : const Color(0xFF2E2A26),
        borderRadius: BorderRadius.circular(22),
      ),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: white),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Your daily target: $sum',
                        style: const TextStyle(fontSize: 14, color: _muted),
                      ),
                      Text(
                        '$target kcal',
                        key: const Key('targetKcal'),
                        style: const TextStyle(
                          fontFamily: TortoFonts.heading,
                          fontWeight: FontWeight.w700,
                          fontSize: 26,
                          color: white,
                        ),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(bottom: 4),
                  child: ExternalLink(
                    'FAO/WHO',
                    _fao,
                    fontSize: 14,
                    height: 20,
                    color: _link,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            _row(
              'Oil and spreads',
              '${limits.oilGrams.round()} g',
              'EAT-Lancet 2025',
              _eatLancet,
              _tallies(limits.oilTallies),
            ),
            _row(
              'Nuts and nut butter',
              '${limits.nutsGrams.round()} g',
              'EAT-Lancet 2025',
              _eatLancet,
              _tallies(limits.nutsTallies),
            ),
            _row(
              'Sweets and snacks',
              '${(limits.snackKcal / 10).round() * 10} kcal',
              'WHO healthy diet',
              _who,
              _tallies(limits.snackTallies),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(
    String name,
    String amount,
    String source,
    String url,
    String tallies,
  ) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 46),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Wrap(
                  children: [
                    Text(
                      '$amount · ',
                      style: const TextStyle(fontSize: 14, color: _muted),
                    ),
                    ExternalLink(
                      source,
                      url,
                      fontSize: 14,
                      height: 18,
                      color: _link,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Text(
            tallies,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Replaces the result card while the inputs are incomplete or invalid.
class _MessageCard extends StatelessWidget {
  const _MessageCard(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    return Container(
      key: const Key('limitsError'),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.awayFromGoal),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Text(
        message,
        style: TextStyle(fontSize: 15, height: 22 / 15, color: c.text),
      ),
    );
  }
}

/// Shown when the trend moved ≥ 5 kg from the weight the limits are based
/// on. Only informs — the new suggestion is applied by the button alone.
class _NewLimitsHint extends StatelessWidget {
  const _NewLimitsHint({
    required this.trendKg,
    required this.basisKg,
    required this.useLbs,
  });
  final double trendKg;
  final double basisKg;
  final bool useLbs;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final moved = formatWeight((trendKg - basisKg).abs(), useLbs, decimals: 1);
    final basis = formatWeight(basisKg, useLbs, decimals: 1);
    return Container(
      key: const Key('newLimitsHint'),
      decoration: BoxDecoration(
        color: noticeColor(context),
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Text(
        'Your trend has moved $moved since your limits were set at $basis. '
        'Time for new limits? Check the suggestion below. Nothing changes '
        'until you tap "Use these limits".',
        style: TextStyle(fontSize: 15, height: 22 / 15, color: c.text),
      ),
    );
  }
}
