## MODIFIED Requirements

### Requirement: Trip editing and trip-level notes access
The system SHALL allow trip Owners and Editors to edit trip metadata (title, destination, dates, start/finish locations) and notes on a `Details` tab, and links and attachments on a `Docs & Links (N)` tab, from both the Trips dashboard and the active trip header menu.

#### Scenario: Open trip details and notes from active trip header
- **WHEN** a user opens the top-right 3-dots menu on any trip view and selects Trip Details & Notes
- **THEN** the system opens the Edit Trip Details & Notes dialog with standardized mobile width (12dp horizontal inset) and unobstructed top field padding

#### Scenario: Open trip documents on a phone
- **WHEN** a user taps `Docs & Links` in that dialog on a mobile viewport (< 600dp)
- **THEN** links and document cards with type and pin are shown without scrolling past the trip fields, and text typed on `Details` is kept

#### Scenario: Remove the trip notes
- **WHEN** an Owner or Editor empties the notes and saves
- **THEN** the trip has no notes any more

#### Scenario: Trip notes indicator badge
- **WHEN** the active trip contains notes, links, or attachments
- **THEN** the system displays an indicator badge on the top-right 3-dots menu and summary count badges on the trip card

### Requirement: Stage-aware active trip header affordances
The system SHALL show the Travel Wallet button at every stage of the active trip and add the shortcut that fits its current stage without exceeding AppBar space constraints.

#### Scenario: Active trip header adapts cleanly on narrow mobile viewports
- **WHEN** an active trip is shown in any stage on a mobile screen (< 600dp)
- **THEN** the AppBar displays the trip name, the Travel Wallet button, the 3-dots menu and the user account avatar without horizontal overflow
