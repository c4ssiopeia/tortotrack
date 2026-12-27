## MODIFIED Requirements

### Requirement: Goal and deficit
The page SHALL NOT offer a choice of Lose, Maintain or Gain and SHALL NOT write it; it SHALL follow the value from Settings live. Lose SHALL show "Eat less by", Gain "Eat more by", Maintain neither. Title and button SHALL always read "Suggested limits" and "Use these limits".

#### Scenario: Setting changed
- **WHEN** Settings change from Lose to Gain
- **THEN** the page shows the higher target and no category changes

### Requirement: Explicit apply
Only "Use these limits" SHALL change categories. With Gain, Oil and Nuts SHALL become goals and Sweets a limit; otherwise all three SHALL become limits. This includes a category set to "just count". Archived categories SHALL be skipped: their number, kind and today's entry stay as they are. Tallies SHALL NOT be deleted or changed, and past days SHALL keep their stored number and kind.

#### Scenario: Apply with Gain
- **WHEN** the user taps "Use these limits" with Gain
- **THEN** Oil and Nuts are goals and Sweets is a limit

#### Scenario: Apply to a just count category
- **WHEN** Oil is set to "just count", has 4 tallies today and on a past day, and the user applies a limit of 3
- **THEN** Oil is a limit of 3, today shows 4 of 3, and the past day still has 4 tallies without a limit

#### Scenario: Apply with an archived category
- **WHEN** Nuts is archived as "just count" and the user taps "Use these limits"
- **THEN** Nuts is still archived and "just count", and the active categories have the new limits

## ADDED Requirements

### Requirement: Saving typed numbers
A typed number SHALL be saved when it is submitted, when its field loses the focus or leaves the screen (page closed, tab switched, other energy source), when the app goes to the background, or with "Use these limits", not while typing. A stepper or pill SHALL save only what it changes. The steppers SHALL change the requested deficit or surplus; the energy use SHALL limit only the calculation and the number shown, never the stored value.

#### Scenario: Half-typed number
- **WHEN** the user has typed "24" on the way to "2500" and the field still has the focus
- **THEN** the stored daily use is unchanged

#### Scenario: Stepper while typing
- **WHEN** the deficit is 400, "24" is typed on the way to "2500" and the user taps − at "Eat less by"
- **THEN** the stored deficit is 350 and the stored daily use is unchanged

#### Scenario: Leaving while typing
- **WHEN** "2500" is typed and the user taps "Back to today" or another tab
- **THEN** 2500 is stored

#### Scenario: App goes to the background while typing
- **WHEN** "2500" is typed, the field still has the focus and the user switches to another app
- **THEN** 2500 is stored, even if the app is closed in the background

#### Scenario: Keyboard opens
- **WHEN** the on-screen keyboard opens or closes while a number is being typed
- **THEN** nothing is stored by that

### Requirement: Exact stored weight
"Weight back then" SHALL be shown rounded to 0.1 kg or lbs. The calculation SHALL use the exact stored weight, and the stored weight SHALL NOT change until the user changes the text of that field.

#### Scenario: Other inputs changed with lbs
- **WHEN** 80 kg are stored, the page shows 176.4 lbs, and the user taps a stepper, edits the daily use or taps "Use these limits"
- **THEN** exactly 80 kg are still stored

#### Scenario: Weight edited with lbs
- **WHEN** the user changes the weight to 180 lbs
- **THEN** 180 lbs converted to kg are stored

### Requirement: Touch areas
Pills and stepper buttons SHALL have a touch area of at least 48 × 48 dp.

#### Scenario: Narrow screen, large text
- **WHEN** the page is shown at 320 dp with text at 200 %
- **THEN** every pill and stepper button is still at least 48 × 48 dp to tap
