# Spec Delta

## ADDED Requirements

### Requirement: Trips grouped by time
The system SHALL group the trips in `My Trips` into current, upcoming and past, in that order, with the soonest upcoming and the most recent past trip first. Groups without trips SHALL NOT be shown.

#### Scenario: Open the Trips tab during a trip
- **WHEN** a user with one current, two upcoming and three past trips opens `My Trips`
- **THEN** the current trip comes first and stands out, followed by the upcoming ones by start date and the past ones by most recent end date

### Requirement: Destination pictures on trips
The system SHALL show a picture on the current trip's card in `My Trips` and a small version on every other trip card. Without a photo of its own, a trip SHALL show one of six built-in drawings chosen from its destination, the same for every member and available offline. Decorative pictures SHALL be ignored by screen readers.

#### Scenario: Destination with a known kind of place
- **WHEN** a user opens `My Trips` with a trip to a destination known to be on a coast
- **THEN** the trip shows the coast picture, on every device and also offline

#### Scenario: Unknown or missing destination
- **WHEN** the destination is empty, unknown or names several places
- **THEN** the trip shows a neutral picture that suits any trip rather than a guess

#### Scenario: Dark theme
- **WHEN** the dark theme is active
- **THEN** the picture appears in its night colors, and no text is placed on top of it

### Requirement: Own photo for a trip
The system SHALL let Owners and Editors replace a trip's drawing with a photo, choose the visible part before uploading, and remove it to get the drawing back. Every member SHALL see the same photo. Location data in the photo SHALL be removed before upload.

#### Scenario: Use an own photo
- **WHEN** an Editor picks a photo for the trip, places it and confirms
- **THEN** it replaces the drawing wherever the trip's picture is shown, for every member

#### Scenario: Remove the photo
- **WHEN** an Owner or Editor removes the photo
- **THEN** the drawing for the destination is shown again

#### Scenario: Photo cannot be shown
- **WHEN** the photo is not saved on the device and cannot be loaded
- **THEN** the drawing is shown in its place, without an error

#### Scenario: Trip made available offline
- **WHEN** a user makes a trip with an own photo available offline
- **THEN** the photo is saved with it and shown without a connection

#### Scenario: Viewer
- **WHEN** a Viewer opens the trip's details on a viewport under 600dp
- **THEN** the photo is shown, without actions to change or remove it

## MODIFIED Requirements

### Requirement: Trip editing and trip-level notes access
The system SHALL allow trip Owners and Editors to edit trip metadata (title, destination, dates, start/finish locations, picture) on a `Details` tab, notes on a `Notes` tab, and links and attachments on a `Docs & Links (N)` tab, from both the Trips dashboard and the active trip header menu.

#### Scenario: Open trip details and notes from active trip header
- **WHEN** a user opens the top-right 3-dots menu on any trip view and selects Trip Details & Notes
- **THEN** the system opens the trip editor with standardized mobile width and unobstructed top field padding, with `Notes` one tap away

#### Scenario: Open trip documents on a phone
- **WHEN** a user taps `Docs & Links` in that editor on a mobile viewport (< 600dp)
- **THEN** links and document cards with type and pin are shown without scrolling past the trip fields, and text typed on `Details` is kept

#### Scenario: Remove the trip notes
- **WHEN** an Owner or Editor empties the notes and saves
- **THEN** the trip has no notes any more

#### Scenario: Trip notes indicator badge
- **WHEN** the active trip contains notes, links, or attachments
- **THEN** the system displays an indicator badge on the top-right 3-dots menu and summary count badges on the trip card

### Requirement: Multi-trip dashboard and active trip selection
The system SHALL display all trips accessible to the signed-in user in the Trips dashboard, showing each trip's title, destination, date range, duration in days, member role, active status indicator, and summary badges for notes, links, attachments, and offline readiness.

#### Scenario: Switch active trip from dashboard
- **WHEN** a user selects a trip card on the Trips dashboard
- **THEN** the system sets that trip as the active trip and navigates to the Day Planner tab

#### Scenario: Responsive card action layout on mobile
- **WHEN** the Trips dashboard is viewed on a mobile viewport under 600dp wide
- **THEN** each trip card shows Invite as a labeled action and puts the other actions the user's role allows (Edit, Group Trip Settings, Export, Offline, Delete) in a 3-dots menu with text labels, without overflowing the card bounds

#### Scenario: Delete is out of the way
- **WHEN** an Owner opens the 3-dots menu of a trip card
- **THEN** Delete is the last entry, set apart from the others and styled as destructive, and an Editor or Viewer does not see it
