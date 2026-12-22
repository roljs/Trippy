# Spec Delta

## MODIFIED Requirements

### Requirement: Collapsible activity editor with fullscreen notes and fast save
The system SHALL show Category, Date and Time and Locations openly on the `Details` tab of the Add/Edit Activity sheet, Booking Status collapsed with a summary, and summaries of the notes and of the documents and links that open their tabs. It SHALL render a single-line category dropdown on mobile, include a Day Planner jump icon, apply Android safe-area bottom padding, and parallelize save writes.

#### Scenario: Add an activity with only the essentials
- **WHEN** a user adds an activity and fills in only the title
- **THEN** the activity can be saved with the preselected category, day and time, without opening any other section

#### Scenario: Collapsed section with content
- **WHEN** a user opens an activity that has a confirmation code and notes
- **THEN** the collapsed Booking Status section and the notes summary show the beginning of that content

#### Scenario: Expand Notes and Tips to fullscreen editor
- **WHEN** an Editor or Owner taps the notes summary on the `Details` tab and chooses to edit the notes
- **THEN** the `Notes` tab opens and then the full-screen notes editor, and values entered on `Details` are kept

#### Scenario: Save activity with new city prompts day location update
- **WHEN** a user saves an activity via the UI whose extracted city is not yet listed in that day's `dayLocations`
- **THEN** the system prompts the user to optionally add that city to the day's locations, allowing acceptance or rejection without auto-adding silently

#### Scenario: Open activity directly in Day Planner
- **WHEN** a user taps the open-in-Day-Planner icon in the Activity edit sheet header
- **THEN** the app navigates to the Day Planner focused on that activity's date and scrolled to its start time

### Requirement: Transport activities and flight transfer linking
The system SHALL support dual From and To locations on `Transport` activities, fill them from a linked stay or flight while keeping them editable, and offer to link the transport to a flight. Once a flight is linked, the user SHALL choose between `To the airport` and `From the airport`, and the choice SHALL be stored.

#### Scenario: Link a transport activity as a flight transfer
- **WHEN** a user links a flight on a Transport activity and selects `To the airport` or `From the airport`
- **THEN** the To or From field is filled with the departure or arrival airport of the flight, the direction is stored, and the transport appears with the flight's linked transfers

#### Scenario: Type over a linked place
- **WHEN** a user types another place into a field that was filled from a stay or flight
- **THEN** the typed place is kept and the field is no longer tied to the stay or flight

#### Scenario: Unlink a flight
- **WHEN** a user removes the flight from a transport and saves
- **THEN** the transport is no longer shown with the flight
