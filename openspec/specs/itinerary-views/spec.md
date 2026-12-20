# Itinerary Views

## Purpose

Delivers four synchronized multi-day visualizations inside the Itinerary tab—Full Board, Compact Table, Monthly Calendar, and Interactive Route Map—giving travelers high-level spatial, temporal, and lodging visibility across the entire trip.

## Requirements

### Requirement: Itinerary tab header and view mode switching
The system SHALL provide four view modes (Full, Compact, Calendar, Map) inside the Itinerary tab, with a mobile-optimized header placing the day picker dropdown immediately left of the right-aligned view mode icons and exposing a quick-add `+` floating action button exclusive to this tab.

#### Scenario: View Itinerary header on mobile
- **WHEN** a user opens the Itinerary tab on a mobile viewport (< 600dp)
- **THEN** the header omits the static `ITINERARY` text and chevron buttons, displays `Day N` in the day picker left of the 4 right-aligned mode icons, and avoids horizontal overflow

### Requirement: Full Itinerary horizontal board and stay bridges
The system SHALL render consecutive days as horizontally scrollable columns (supporting mouse/touch drag, draggable scrollbar, and mouse-wheel-to-horizontal scrolling) topped by Start and Finish gray endcap bridges and center-to-center continuous stay bridges with outside floating night badges and city-based color coding.

#### Scenario: Continuous stay spanning with outside night labels
- **WHEN** a stay spans multiple consecutive days in Full Itinerary View
- **THEN** its bridge spans from check-in day center to check-out day center with interior vertical dividers, continuous sequential night badges including the stay city floating above the bridge, no redundant `hotel - XN` corner badge, and consistent city color coding

#### Scenario: Multi-day versus single-day flights in Full View
- **WHEN** a trip contains single-day and multi-day flights
- **THEN** every flight renders as a clickable flight card inside its day column(s), and ONLY flights spanning two or more calendar days also appear as horizontal bridges in the top stay lane

#### Scenario: Start and Finish endcap bridges
- **WHEN** a trip is displayed in Full Itinerary View
- **THEN** gray endcap bridges frame the entry into Day 1 center (starting location) and exit from the final day center (finishing location)

#### Scenario: Per-day location inference and customization
- **WHEN** a user views or edits location tags on a day column header
- **THEN** the system infers default destination countries from prior flights or trip destination and persists user-edited per-day location lists in `dayLocations`

### Requirement: Compact Itinerary tabular view
The system SHALL display a vertical one-row-per-day summary table defaulting to English text, with consolidated Date and Day-of-Week in the first column, Sleep At in the second column, followed by Places to Visit and Notes, with pastel row color coding driven by the Sleep At city.

#### Scenario: Inspect Sleep At and row tinting in Compact View
- **WHEN** a user switches to Compact View
- **THEN** each row displays Date with Day-of-Week underneath, Sleep At immediately next to Date, pastel row tint matching the Sleep At city color, and hover/tap hotel details

### Requirement: Monthly Calendar itinerary view
The system SHALL render a traditional monthly calendar with a month navigator showing day-of-week labels, a vertically centered main Sleep At city rectangle tinted by city color, secondary cities above it in muted text, bottom-aligned stay bridges, bottom-left activity count (without `acts` suffix), and bottom-right clickable flight icons.

#### Scenario: Navigate from Calendar day to Day Planner
- **WHEN** a user taps the day navigation icon on a calendar day square
- **THEN** the app switches to the Day Planner focused on that exact date

#### Scenario: Centering main city when secondary cities exist
- **WHEN** a calendar day has both a primary Sleep At city and additional visited cities
- **THEN** the primary city rectangle stays vertically centered with additional cities above it and the stay bridge positioned toward the bottom without overlapping the city label, activity count, or flight icons

### Requirement: Interactive Route Map itinerary view
The system SHALL display an interactive light-default Google Map plotting visited cities as non-scaling circular pins (without cluttering box rectangles), connected by chronological transitions labeled with sequence numbers and flight monikers, with callouts for revisited cities and an itinerary statistics dialog.

#### Scenario: Zooming keeps pins and labels readable
- **WHEN** a user zooms in or out on the Itinerary Map View
- **THEN** the map renders sharper underlying map tiles while keeping city pins, transition labels, and flight badges at a consistent readable size without overlapping

#### Scenario: View itinerary statistics summary
- **WHEN** a user taps the stats button in the Map View controls
- **THEN** the system displays a summary dialog containing total flights, total flight hours, total destinations visited, and number of stays

### Requirement: Multi-participant overlays and union date ranges across Itinerary views
The system SHALL adapt Full, Compact, Calendar, and Map Itinerary views to the active Participant Lens selection, spanning the union of selected participants' date ranges in Combine/All mode and attributing stays, flights, and activities with participant color badges.

#### Scenario: Full View displays shared Group Stays and separate participant hotels
- **WHEN** a user views Full Itinerary in Combine or All mode where three parties share a Group Airbnb and one party booked a separate hotel
- **THEN** the Group Airbnb spans once with participating party avatars and the separate hotel renders in an adjacent labeled stay lane without duplicating the shared Airbnb

### Requirement: Visual distinction for expanded Group Days in Itinerary views
The system SHALL visually distinguish dates extended beyond the user's personal Party Trip due to Group Items (using muted tinting, dashed borders, and a `[Group]` badge) across Full Itinerary columns and Calendar day squares.

#### Scenario: View expanded Group Days on Calendar and Full Itinerary
- **WHEN** a trip has active Group Items outside the party's personal `startDate..endDate`
- **THEN** those extra days appear automatically with muted tint, dashed borders, and a `[Group]` indicator distinguishing them from the party's core travel dates
