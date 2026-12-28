# itinerary-views Specification

## MODIFIED Requirements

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
- **WHEN** a user views or edits the places of a day on its column header
- **THEN** the system shows its main country, inferred from stays and travel until someone sets it, followed by its other countries and places, and keeps what the user sets
