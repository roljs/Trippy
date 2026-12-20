# Locations and Directions

## Purpose

Provides unified location picking across trip entities, configurable Home location resolution, per-activity Google Maps directions, multi-stop Day Route planning, and cross-platform address map launching.

## Requirements

### Requirement: Configurable Home location and moniker resolution
The system SHALL let users configure an optional Home address in Settings (hiding the Save button when unchanged), display the moniker `Home` in Wake-up/Sleep-at anchors and location fields, and transparently expand `Home` to the full configured address when launching maps or directions.

#### Scenario: Save Home location button visibility
- **WHEN** a user opens Settings without modifying the Home location field or reverts edits back to the saved value
- **THEN** the Save Home Location button remains hidden until the text differs from the saved value

#### Scenario: Resolve Home moniker for Google Maps directions
- **WHEN** a user requests directions involving a location set to `Home`
- **THEN** the system substitutes the full configured Home address in the Google Maps URL while preserving `Home` in the activity or trip UI

### Requirement: Universal Select Location dialog with day filter
The system SHALL attach a `...` location picker button to every activity and directions location field, opening a Select Location dialog with a Day Planner-style day filter at the top (defaulting to the context day), a Quick Home option, and four day-filtered tabs (Stays, Activities with `i/N` multi-location rows, Airports, and Transport From/To rows).

#### Scenario: Pick a location from a different day or multi-location activity
- **WHEN** a user changes the day filter in the Select Location dialog and selects one location from a multi-location activity or a Transport From/To entry
- **THEN** the dialog filters all four tabs to the selected day, shows each location with its sequence index (e.g., `1/3`), and populates the target location field

#### Scenario: Mobile optimization of Select Location dialog
- **WHEN** the Select Location dialog opens on a mobile viewport (< 600dp)
- **THEN** the dialog uses standardized wide mobile padding (12dp horizontal inset), renders icon-only tabs for Stays, Activities, Airports, and Transport, and omits trailing chevron icons

### Requirement: Per-activity Get Directions dialog
The system SHALL display a Directions button on every activity (including Transport) that opens an intermediate Get Directions dialog featuring From and To inputs with `...` location pickers, a 1-tap Swap button, and a `Directions` action button that launches Google Maps.

#### Scenario: Inverted prefill for non-transport activities
- **WHEN** a user clicks Directions on a standard single-location activity
- **THEN** the Get Directions dialog prefills `To` with the current activity's location and `From` with the previous non-transport activity's location on that day (or empty if none)

#### Scenario: Transport activity opens intermediate Get Directions dialog
- **WHEN** a user clicks Directions on a Transport activity
- **THEN** the Get Directions dialog opens prefilled with the transport activity's From and To locations for confirmation or adjustment before launching Google Maps

### Requirement: Multi-stop Day Route Directions dialog
The system SHALL repurpose the Day Planner top-bar Map button (with stop count badge) to open a reorderable multi-stop Day Route Directions dialog covering Wake-up (arrival airport if flight), day activity stops (including multi-location expansion), optional Transport stops (hidden and unselected by default via a toggle), and Sleep-at (departure airport if flight), launching multi-stop Google Maps directions for up to 10 selected stops.

#### Scenario: Consecutive duplicate locations are suppressed during preselection
- **WHEN** the Day Route Directions dialog initializes with consecutive stops sharing the same normalized location
- **THEN** the system preselects only the first stop in the consecutive run, resumes preselecting when a different location appears, and caps preselection at 10 stops

#### Scenario: Reorder stops and save inline location edits
- **WHEN** a user drags a stop to reorder the route or edits a stop's location text field and taps its floppy-disk save icon
- **THEN** reordering affects only the generated Google Maps route without altering itinerary times, while tapping save persists the updated location to the underlying activity

#### Scenario: Mobile two-line layout in Day Route Directions dialog
- **WHEN** the Day Route Directions dialog opens on a mobile viewport (< 600dp)
- **THEN** controls (drag handle, checkbox, icon, badge, save button) appear on line 1 with full-width Activity Title and editable Location field on line 2, using `Directions` as the submit label

### Requirement: Cross-platform clickable address and airport map icons
The system SHALL render clickable map icons beside addresses and airport codes across edit sheets and cards, launching the native Maps app on mobile or Google Maps in the browser on desktop/web.

#### Scenario: Tap address map icon on mobile or web
- **WHEN** a user taps the map icon next to a stay address, activity location, or airport
- **THEN** the system opens the encoded address in the platform's default maps application on mobile or Google Maps web on desktop/web
