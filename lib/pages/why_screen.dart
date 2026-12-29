import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../src/theme.dart';

// "Why it works this way" info page (Lastenheft: "Infoseite mit Texten,
// Quellen und Gesundheitshinweis laut Mockup"). Texts and links are taken
// verbatim from docs/v0.6/mockup/Why.dc.html.
//
// This file also holds the small building blocks shared by the info-style
// pages (Why, About, Suggested limits): the external-link helper, the
// "Back to settings" link and the page heading. They live here instead of
// lib/widgets/ because that folder belongs to another package (C).

// ---------------------------------------------------------------------------
// External links
// ---------------------------------------------------------------------------

/// Opens a URL; returns false if no app could handle it.
typedef LinkLauncher = Future<bool> Function(Uri uri);

/// How every link is opened. `externalApplication` hands the link to the
/// user's browser — the app never renders web content itself (Lastenheft,
/// Sicherheit: "Links nur im Browser öffnen"). The one place this is
/// decided; covered by a test.
const LaunchMode linkLaunchMode = LaunchMode.externalApplication;

/// Signature of url_launcher's `launchUrl`, reduced to what we use.
typedef UrlLaunchFn = Future<bool> Function(Uri url, {LaunchMode mode});

/// Production launcher: [launch] (default `launchUrl`) with
/// [linkLaunchMode]. [launch] is only replaced in tests.
Future<bool> launchInBrowser(Uri uri, {UrlLaunchFn launch = launchUrl}) =>
    launch(uri, mode: linkLaunchMode);

/// Swappable for tests (the url_launcher plugin has no implementation in
/// `flutter test`). Production code never reassigns it.
LinkLauncher linkLauncher = launchInBrowser;

/// Opens [url] in the external browser. Only `https` links are accepted, so
/// a typo or a future data-driven link can never trigger another scheme
/// (`intent:`, `file:`, `javascript:` ...). Shows a snackbar on failure.
Future<bool> openExternalLink(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  var ok = false;
  if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
    try {
      ok = await linkLauncher(uri);
    } on Exception {
      ok = false;
    }
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(const SnackBar(content: Text('Could not open the link.')));
  }
  return ok;
}

/// Underlined text link that opens [url] in the browser.
/// Mockup: 15 px, line height 28 px, link colour #A84A28 / #F0A17E.
class ExternalLink extends StatelessWidget {
  const ExternalLink(
    this.label,
    this.url, {
    super.key,
    this.fontSize = 15,
    this.height = 28,
    this.color,
  });

  final String label;
  final String url;
  final double fontSize;
  final double height;

  /// Overrides the theme link colour (e.g. on the dark result card).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? TortoColors.of(context).link;
    return Semantics(
      link: true,
      child: InkWell(
        onTap: () => openExternalLink(context, url),
        child: Text(
          label,
          style: TextStyle(
            fontSize: fontSize,
            height: height / fontSize,
            color: c,
            decoration: TextDecoration.underline,
            decorationColor: c,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared page parts
// ---------------------------------------------------------------------------

/// "Back to settings" text link at the top of the pages opened from Settings.
/// Needed on Linux desktop, where there is no system back button.
class BackToSettingsLink extends StatelessWidget {
  const BackToSettingsLink({super.key, this.label = 'Back to settings'});

  /// Link text; pages opened from Today say "Back to today".
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context).link;
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        onTap: () => Navigator.of(context).maybePop(),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 15,
            height: 28 / 15,
            color: c,
            decoration: TextDecoration.underline,
            decorationColor: c,
          ),
        ),
      ),
    );
  }
}

/// Header of the pages opened from Settings (Why, About, Export) and of
/// Suggested limits, opened from Today: back link, 6 px gap, 24 px title. This
/// is the Why mockup spacing, so the link and title sit at the same height on
/// every sub-page.
class SubPageHeader extends StatelessWidget {
  const SubPageHeader(
    this.title, {
    super.key,
    this.backLabel = 'Back to settings',
  });
  final String title;

  /// Text of the back link (see [BackToSettingsLink.label]).
  final String backLabel;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      BackToSettingsLink(label: backLabel),
      const SizedBox(height: 6),
      PageHeading(title),
    ],
  );
}

/// Page title (mockup h1: Bricolage Grotesque 700).
class PageHeading extends StatelessWidget {
  const PageHeading(
    this.text, {
    super.key,
    this.fontSize = 24,
    this.height = 30,
  });
  final String text;
  final double fontSize;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: TextStyle(
        fontFamily: TortoFonts.heading,
        fontWeight: FontWeight.w700,
        fontSize: fontSize,
        height: height / fontSize,
        color: TortoColors.of(context).text,
      ),
    ),
  );
}

/// Background of notice boxes (health notice, new-limits hints). Kept as a
/// shortcut; the colour itself is [TortoColors.hint] (Lastenheft "Hinweis").
Color noticeColor(BuildContext context) => TortoColors.of(context).hint;

/// White/dark card with 16 px side padding (mockup Settings cards).
class InfoCard extends StatelessWidget {
  const InfoCard({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: TortoColors.of(context).card,
      borderRadius: BorderRadius.circular(18),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    child: Column(children: children),
  );
}

/// Tappable settings-style row (mockup Settings.dc.html).
///
/// Two looks from the mockup: with [subtitle] it is a 60 px "page" row with a
/// chevron; without, a 54 px row showing the current [value] on the right.
class NavRow extends StatelessWidget {
  const NavRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.titleColor,
    this.onTap,
  });
  final String title;
  final String? subtitle;
  final String? value;

  /// Overrides the title colour (destructive "Delete all data").
  final Color? titleColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final sub = subtitle;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: sub != null ? 60 : 54),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: titleColor ?? c.text,
                    ),
                  ),
                  if (sub != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      style: TextStyle(fontSize: 14, color: c.textMuted),
                    ),
                  ],
                ],
              ),
            ),
            if (value != null)
              Text(value!, style: TextStyle(fontSize: 15, color: c.textMuted)),
            if (sub != null)
              ExcludeSemantics(
                child: Text(
                  '›',
                  style: TextStyle(fontSize: 22, color: c.textMuted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Page content
// ---------------------------------------------------------------------------

typedef _Section = ({String title, String body, List<(String, String)> links});

/// Health notice shown at the end of the page (verbatim from the mockup).
const healthNotice =
    'These numbers are for healthy adults. If you are pregnant, '
    'breastfeeding, ill or have had an eating disorder, please ask a doctor '
    'first.';

const List<_Section> _sections = [
  (
    title: 'Why a trend line',
    body:
        'Your weight jumps from day to day because of water and food. The '
        'trend smooths that out, so one bad morning means nothing.',
    links: [("The Hacker's Diet", 'https://www.fourmilab.ch/hackdiet/')],
  ),
  (
    title: 'Why so few categories',
    body:
        'In a pilot study with 72 people, tracking only high-calorie foods '
        'worked about as well as counting every calorie: 43% in both groups '
        'lost at least 5% in 6 months. In another pilot, people kept up '
        'simple tracking on 97% of days, and detailed tracking on 49%.',
    links: [
      (
        'Study: simple or full tracking',
        'https://pmc.ncbi.nlm.nih.gov/articles/PMC9469733',
      ),
      (
        'Study: keeping it up',
        'https://www.ncbi.nlm.nih.gov/pmc/articles/PMC9795401/',
      ),
    ],
  ),
  (
    title: 'Why weigh in and tally',
    body:
        'Being told to step on the scale every day did not lead to clear '
        'weight loss in a trial with 183 people. Daily weighing plus feedback '
        'and tips did in another: about 6.5% in 6 months. So the scale shows '
        'you the direction, and the tally is where you change something.',
    links: [
      (
        'Study: daily weighing alone',
        'https://pmc.ncbi.nlm.nih.gov/articles/PMC4195875',
      ),
      (
        'Study: weighing with feedback',
        'https://pubmed.ncbi.nlm.nih.gov/23512320/',
      ),
    ],
  ),
  (
    // v0.6.1, decision E23 (see lib/src/logical_day.dart).
    title: 'Why a day starts at 3:00',
    body:
        'A day in tortotrack starts at 3:00, not at midnight, so a '
        'late-night snack still counts towards the evening it belongs to.',
    links: [],
  ),
  (
    title: 'Why no AI photo counting',
    body:
        'In one test, two AI models misjudged the calories in food photos '
        'by about 36% on average. Newer models may do better, but an error '
        'that size can hide your whole deficit.',
    links: [
      (
        'Study: AI and food photos',
        'https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12513282/',
      ),
    ],
  ),
  (
    title: 'Where the limits come from',
    body:
        'Oil and nuts are scaled from the EAT-Lancet diet: 40 g and 50 g a '
        'day at 2400 kcal. Snacks get 10% of your target, based on the WHO '
        'limit for free sugars. The scaling is our own estimate, not official '
        'advice. If you want to gain weight, the numbers for oil and nuts are '
        'goals to reach instead of limits.',
    links: [
      (
        'WHO: healthy diet',
        'https://www.who.int/europe/news-room/fact-sheets/item/nutrition---maintaining-a-healthy-lifestyle',
      ),
      (
        'EAT-Lancet 2025 summary (PDF)',
        'https://eatforum.org/wp-content/uploads/2026/04/EL_Summary-Report_2025_v1.pdf',
      ),
      ('FAO/WHO: energy needs', 'https://www.fao.org/4/Y5686e/y5686e07.htm'),
      (
        'DGE, Germany: guidelines in English',
        'https://www.dge.de/english/fbdg/',
      ),
    ],
  ),
];

/// All source links on the page (used by tests to check they are https).
List<String> get whyPageUrls => [
  for (final s in _sections)
    for (final (_, url) in s.links) url,
];

class WhyScreen extends StatelessWidget {
  const WhyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = TortoColors.of(context);
    final bodyStyle = TextStyle(fontSize: 16, height: 23 / 16, color: c.text);
    return SingleChildScrollView(
      // Mockup: padding 18 20 24, 20 px between blocks.
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SubPageHeader('Why it works this way'),
          for (final s in _sections) ...[
            const SizedBox(height: 20),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    s.title,
                    style: TextStyle(
                      fontFamily: TortoFonts.heading,
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                      height: 1.3,
                      color: c.text,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(s.body, style: bodyStyle),
                for (final (label, url) in s.links) ...[
                  const SizedBox(height: 4),
                  ExternalLink(label, url),
                ],
              ],
            ),
          ],
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(
              color: noticeColor(context),
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Text(
              healthNotice,
              style: TextStyle(fontSize: 15, height: 22 / 15, color: c.text),
            ),
          ),
        ],
      ),
    );
  }
}
