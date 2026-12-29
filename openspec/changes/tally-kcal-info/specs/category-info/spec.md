## ADDED Requirements

### Requirement: What one tally is
Tapping the name of an active category on Today or in the day sheet SHALL open "Edit category", which SHALL show what one tally is. The names of archived categories SHALL NOT be tappable. For built-in categories the text SHALL come from the app, also after the category was renamed, and SHALL NOT be stored in the database.

#### Scenario: Open from Today
- **WHEN** the user taps "Oil and spreads" on Today
- **THEN** "Edit category" opens and shows "1 tally ≈ 10 g oil ≈ 90 kcal." with examples

#### Scenario: Renamed category
- **WHEN** "Oil and spreads" was renamed to "Butter" and the user taps "Butter"
- **THEN** the same text about 10 g oil and 90 kcal is shown

#### Scenario: Archived category
- **WHEN** the day sheet shows an archived category
- **THEN** its name cannot be tapped

### Requirement: Approximate kcal
"Edit category" SHALL show these approximate values: oil 90 kcal (10 g), nuts 150 kcal (25 g), sweets 150 kcal, sugary drinks 150 kcal (350 ml), beer 210 kcal (500 ml), wine 165 kcal (200 ml), liquor 90 kcal (40 ml). A category made from the former suggestion Cappuccino SHALL keep its value: 80 kcal (150 ml, barista oat milk or whole milk, no sugar). The text SHALL NOT depend on the chosen size.

#### Scenario: Alcohol
- **WHEN** the user taps the category "Alcohol" with the unit "200 ml wine"
- **THEN** the text lists beer ≈ 210 kcal, wine ≈ 165 kcal and liquor ≈ 90 kcal

#### Scenario: Other drink size
- **WHEN** "Sugary drinks" has the unit "500 ml" and the user taps its name
- **THEN** the text still says "350 ml ≈ 150 kcal"

### Requirement: Pack rule for sweets
"Edit category" of "Sweets and snacks" SHALL show the rule kcal on the pack ÷ 150 = tallies, worded "Pack says kcal? Divide by 150."

#### Scenario: Open sweets
- **WHEN** the user taps "Sweets and snacks"
- **THEN** "Pack says kcal? Divide by 150." is shown below the examples

### Requirement: Info while adding a category
The add sheet SHALL show only the WHO line for the suggestions Sugary drinks and Alcohol. It SHALL NOT suggest Cappuccino.

#### Scenario: Sugary drinks picked
- **WHEN** the user picks "Sugary drinks" in the add sheet
- **THEN** "WHO: keep free sugars below 10% of your energy." is shown without kcal

#### Scenario: Suggestions
- **WHEN** the user opens the add sheet
- **THEN** Sugary drinks and Alcohol are suggested, Cappuccino is not

### Requirement: Info field of own categories
Own categories SHALL have the optional field "What 1 tally is (optional)" with at most 200 characters, when adding and when editing. An empty field SHALL be stored as no info. Built-in categories SHALL NOT show the field. The hint "Not sure? Just count for a week first." SHALL be shown for own categories, whether or not the field is filled.

#### Scenario: Info entered
- **WHEN** the user adds "Bread" with the info "1 slice ≈ 100 kcal"
- **THEN** the info is stored and is in the field when "Bread" is tapped

#### Scenario: Info left empty
- **WHEN** the user saves an own category without info
- **THEN** it is saved without an error

#### Scenario: Too long
- **WHEN** the user types more than 200 characters
- **THEN** the field accepts no more, and the database refuses a longer text
