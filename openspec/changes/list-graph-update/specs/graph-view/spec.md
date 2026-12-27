## ADDED Requirements

### Requirement: Drop lines behind weight dots
The Graph SHALL paint the vertical drop lines (trend → weight) before the trend line and the weight dots, so no drop line is drawn over a dot. Chart layout and colours SHALL stay as in v0.5.4.

#### Scenario: Paint order
- **WHEN** the chart shows weights with drop lines
- **THEN** every drop-line bar precedes the trend bars and the weight-dot bar in paint order

### Requirement: Trend hint
Below the chart the Graph SHALL show one hint: "not enough data" with fewer than 8 trend days; a plateau suggestion (about 100 kcal less a day for Lose, more for Gain, with a link to Suggested limits) when the trend changed less than 0.2 kg in 21 days and the goal is not Maintain; otherwise the one-week direction relative to the goal ("Your trend is still falling. Nothing to change right now." when losing).

#### Scenario: Plateau
- **WHEN** the goal is Lose and the trend moved 0.15 kg in the last 3 weeks
- **THEN** the hint suggests eating about 100 kcal less a day and links to Suggested limits

### Requirement: Days within limit, last 7 days
The Graph SHALL show for each active category with a daily limit the last 7 days (ending today) as marks and "x of 7". A day is logged if it has a weight or any tally; on a logged day a category without tallies is within limit; unlogged days SHALL NOT count. Over-limit uses the limit snapshot of that day. "Just count" categories SHALL NOT be listed.

#### Scenario: Unlogged day
- **WHEN** a day in the window has neither weight nor tally
- **THEN** it does not count as within limit for any category
