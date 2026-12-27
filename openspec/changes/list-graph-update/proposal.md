## Why

v0.6.0 moves weight entry to the new Today tab and adds daily tallies. The List
and Graph tabs must show the tallies and help the user judge progress
(`docs/v0.6/Lastenheft.md`, "List, Graph, Settings"; mockups
`docs/v0.6/mockup/List*.dc.html`, `Graph*.dc.html`). The chart keeps its layout and colours; only the drop
lines move behind the weight dots.

## What Changes

- List: each day shows its tallies as text ("Oil 2 · Nuts 1", short names,
  over-limit parts marked ", over" and coloured), "No tallies" otherwise.
  The "+" icon on empty rows and the floating add button are removed; editing
  (tap) and deleting (swipe) existing weights stay. Rows restyled to the mockup
  with theme colours (`TortoColors`).
- Month header restyled to the mockup (52 px row, 44 px arrows, Bricolage title).
- Graph: drop lines (trend → weight) are painted before the trend line and the
  weight dots, so the dots are no longer crossed. Chart colours unchanged.
- Graph: trend hint card (still falling / rising / steady / not enough data /
  3-week plateau < 0.2 kg with a 100 kcal suggestion and a link to Settings,
  where "Suggested limits" lives).
- Graph: "Days within limit, last 7 days" card, one row per active category
  with a limit (7 marks + "x of 7"); just-count categories are left out.

## Impact

- Code: `lib/pages/table_screen.dart`, `lib/pages/graph_screen.dart`,
  `lib/src/month_header.dart`. Both screens accept an optional database and
  clock for tests; pure views `MonthDayList` / `GraphBody` render the data.
- Tests: `test/list_graph_logic_test.dart`, `test/goldens/list_graph_test.dart`
  (+ six golden PNGs).
- No new dependencies, no schema change.
