# Spec Delta

## Purpose

Lets users find their way around Trippy through a small set of main destinations, a trip header and one add action that behave the same on phones, tablets and desktops.

## ADDED Requirements

### Requirement: Four main destinations
The system SHALL offer four labeled main destinations, `Day`, `Itinerary`, `Plans` and `Trips`, with the current one clearly marked, and SHALL open on `Day`.

#### Scenario: Move between destinations
- **WHEN** a user leaves a destination and returns to it in the same session
- **THEN** its selected day, view mode, section, filters and scroll position are as they were

#### Scenario: No trip yet
- **WHEN** a user without any trip opens `Day`, `Itinerary` or `Plans`
- **THEN** the screen offers to create or join a trip

### Requirement: Flights, Stays and Activities together under Plans
The system SHALL present Flights, Stays and Activities as three labeled sections of `Plans`, each one tap away from the others, with all abilities the separate tabs had. It SHALL reopen the section used last in the session.

#### Scenario: Reach stays on a phone
- **WHEN** a user on a viewport under 600dp opens `Plans` and taps `Stays`
- **THEN** the stays of the active trip are shown and all three section labels are readable without scrolling sideways

#### Scenario: Follow a link to an item
- **WHEN** a user opens a flight, stay or activity from another screen
- **THEN** the item opens and closing it returns to the screen the user came from

### Requirement: Navigation adapts to the window
The system SHALL show the main destinations in a bottom bar on viewports under 600dp and in a side rail on wider ones, and SHALL limit the width of lists, cards and forms on wide windows.

#### Scenario: Open Trippy in a desktop browser
- **WHEN** a user opens Trippy in a window 1280 pixels wide
- **THEN** destinations are in a side rail, there is no bottom bar, and list cards do not stretch across the whole window

#### Scenario: Resize the window
- **WHEN** a user resizes the window across 600dp or rotates a tablet
- **THEN** the navigation changes form while the destination, selected day and unsaved entries are kept

### Requirement: Switch trips from the header
The system SHALL let users switch the active trip from the trip name in the header, listing current and upcoming trips first, with a way to see all trips.

#### Scenario: Switch to another trip
- **WHEN** a user taps the trip name and picks another trip
- **THEN** that trip becomes the active one and the user stays on the same destination

#### Scenario: Header on a narrow phone
- **WHEN** a trip with a long name is open on a viewport 360dp wide
- **THEN** the name is shortened, and the Travel Wallet button, the 3-dots menu and the account button are fully visible

#### Scenario: See the role in a shared trip
- **WHEN** an Editor or Viewer opens a shared trip
- **THEN** the header shows that role, and a Viewer sees no add, edit or delete actions

### Requirement: Trip picture in the header
The system SHALL show the trip's picture and a title for the screen above the trip name on `Day`, `Itinerary` and `Plans`, folding both away while the user scrolls. The folded header SHALL look the same as one without a picture. There SHALL be no control on top of the picture.

#### Scenario: Scroll the content
- **WHEN** a user scrolls down and later back to the top
- **THEN** the picture folds away with the scrolling and opens again at the top

#### Scenario: Hide the picture
- **WHEN** a user double-taps an empty part of the header, pushes the header up, or chooses `Hide picture` in the 3-dots menu
- **THEN** the picture stays hidden on all three destinations and after a restart on that device, and the content below keeps its place

#### Scenario: Show the picture again
- **WHEN** a user whose picture is hidden double-taps an empty part of the header, pulls it down, or chooses `Show picture` in the 3-dots menu
- **THEN** the picture opens, also when the content is scrolled

#### Scenario: Keyboard or screen reader
- **WHEN** a user cannot use gestures
- **THEN** `Hide picture` and `Show picture` in the 3-dots menu do the same

#### Scenario: Open today during a trip
- **WHEN** `Day` opens on today and scrolls to the current time
- **THEN** the picture starts folded

### Requirement: One add action for the trip
The system SHALL show one add button with the same look and position on `Day`, `Itinerary` and `Plans` to Owners and Editors. It SHALL offer Activity, Flight and Stay, with the kind and date that fit the current screen preselected or listed first.

#### Scenario: Add from the Day tab
- **WHEN** an Editor viewing Day 3 taps the add button and chooses Activity
- **THEN** the activity editor opens with Day 3 filled in

#### Scenario: Add from the Stays section
- **WHEN** an Owner taps the add button in the `Stays` section of `Plans`
- **THEN** Stay is the first choice, and Activity and Flight are also offered

#### Scenario: Viewer or peeked trip
- **WHEN** a Viewer opens the trip, or a user looks at only another party's plans
- **THEN** there is no add button

### Requirement: Predictable back behavior
The system SHALL close the topmost sheet or dialog on back, then return to the previous screen, then to `Day`, before leaving the app.

#### Scenario: Press back on Android
- **WHEN** a user on Android with an open sheet on `Plans` presses back three times
- **THEN** the sheet closes, then `Day` is shown, then the app is left
