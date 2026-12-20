# Flights Management

## Purpose

Manages airline flight legs with timezone-aware duration calculations, responsive route visualization, copyable flight details, and bidirectional linking to airport ground transfer activities.

## Requirements

### Requirement: Chronological Flights tab with responsive route cards
The system SHALL list airline flights in chronological order with responsive departure-to-arrival route visuals (preventing vertical stacking on mobile screens), timezone-aware duration calculation, clickable airport map icons, friendly browser links, standardized tap-to-edit and 3-dots Edit/Delete menu, and an icon-only FAB on mobile.

#### Scenario: Timezone-aware flight duration across time zones
- **WHEN** a flight crosses international time zones (such as SEA to HND)
- **THEN** the system calculates and displays the true elapsed flight duration accounting for departure and arrival airport time zones

#### Scenario: Copy flight metadata badges to clipboard
- **WHEN** a user taps a Terminal, Gate, Seat, or Booking Reference badge on a flight card
- **THEN** the system copies that value to the clipboard and displays a confirmation SnackBar

### Requirement: Streamlined flight editor with centered duration visual
The system SHALL display a centered flight duration graphic between editable departure and arrival date/time fields in the Flight edit dialog, without legacy Itinerary Role checkboxes (`isNightStay`, `isMainArrival`, `isMainDeparture`).

#### Scenario: Edit flight times and inspect duration visual
- **WHEN** a user opens the Flight edit dialog and updates departure or arrival timestamps
- **THEN** the visual plane and duration connector remains centered between the departure and arrival fields and recalculates immediately

### Requirement: Bidirectional linked airport ground transfer activities
The system SHALL offer optional automatic creation of airport ground transfer activities when creating a flight, allow linking existing Transport-category activities only, show To/From Airport direction on the flight card, support navigating to, unlinking, or deleting linked transfers, and remove linked transfers when the flight is deleted.

#### Scenario: Link an existing transport activity to a flight
- **WHEN** a user clicks Link Transfer in the Flight edit dialog
- **THEN** the selection list shows only Transport-category activities and establishes bidirectional links between the flight and selected activity

#### Scenario: Delete flight cleans up linked transfers
- **WHEN** a user confirms deleting a flight that has linked airport transfer activities
- **THEN** the system deletes the flight and its linked transfer activities consistently across all views
