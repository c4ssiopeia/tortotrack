## ADDED Requirements

### Requirement: Four-tab app shell
The app SHALL show a dark app bar titled "tortotrack" and four tabs in the order
Today, List, Graph, Settings. Each tab SHALL show an icon and a text label. The app
SHALL open on the Today tab. The selected tab SHALL be marked by a 3 px #E0B75C
underline in light and dark mode.

#### Scenario: App start
- **WHEN** the app starts
- **THEN** the Today tab is selected and its screen is shown

#### Scenario: Tabs are labelled
- **WHEN** the shell is displayed
- **THEN** the texts "Today", "List", "Graph" and "Settings" are visible, each with an icon

### Requirement: Themed colours and fonts
The app SHALL use the colour table of the v0.6 Lastenheft for light and dark mode and
expose the semantic colours through a `TortoColors` theme extension. Body text SHALL
use the bundled Figtree font and headings the bundled Bricolage Grotesque font. The
user's theme choice (Light, Dark, System) SHALL keep working.

#### Scenario: Dark mode colours
- **WHEN** the theme is Dark
- **THEN** the background is #161514, cards are #22201E and the app bar is #22201E

#### Scenario: Light mode colours
- **WHEN** the theme is Light
- **THEN** the background is #F3F3F1, cards are #FFFFFF and the app bar is #2E2A26

### Requirement: Goal direction colours
Trend values outside the graph SHALL be coloured with the "toward goal" colour
(#226A3D light / #7CCB97 dark) when the trend moves toward the goal and the "away
from goal" colour (#A3341F / #F09A86) when it moves away; otherwise a neutral colour.
The graph chart SHALL keep its existing colours.

#### Scenario: Losing weight with goal Lose
- **WHEN** the goal is Lose and today's trend is lower than yesterday's
- **THEN** the trend value uses the "toward goal" colour
