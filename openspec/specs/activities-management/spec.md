# Activities Management

## Purpose

Manages daily travel activities across categories, multi-location stops, meal tagging, bidirectional links to stays and flights, collapsible editing ergonomics, and filtered listing in the Activities tab.

## Requirements

### Requirement: Activities tab filtering, grouping, and standardized cards
The system SHALL list only real activities in the Activities tab (excluding flights and stays), supporting grouping by day or category, filtering by category and date range (defaulting to all dates), standardized card actions (tap-to-edit, 3-dots Edit/Delete menu with confirmation), icon-only mobile FAB, and compact icon-only badges for linked flights and stays without Done checkboxes.

#### Scenario: Filter and group activities
- **WHEN** a user selects a date range, category filter, and grouping mode (by Day or by Category) in the Activities tab
- **THEN** the list updates to display only matching real activities grouped accordingly

#### Scenario: Linked flight or stay activity on narrow mobile screen
- **WHEN** a flight transfer or hotel check-in/out activity renders on a mobile viewport
- **THEN** the linked flight or stay displays as a compact icon-only badge so the activity title renders cleanly without vertical character wrapping

### Requirement: Activity categories and meal tagging
The system SHALL support six activity categories (`Attraction`, `Food & Dining`, `Transport`, `Entertainment`, `Hotel & Stay`, `Other`, without a legacy `Flight` category), booking statuses (`Planned`, `Booked`, `Ticketed`), and optional meal tags (`Breakfast`, `Lunch`, `Dinner`) on dining activities.

#### Scenario: Tag a dining activity as a meal
- **WHEN** a user creates or edits a Food & Dining activity and tags it as Breakfast, Lunch, or Dinner
- **THEN** the system saves the meal tag and uses it to satisfy meal checks in the Day Planner suggestions panel

### Requirement: Collapsible activity editor with fullscreen notes and fast save
The system SHALL organize the Add/Edit Activity sheet into six collapsible sections (Category, Date and Time, Locations, Booking Status, Notes and Tips, Links and Attachments), provide a fullscreen Notes & Tips toggle, render a single-line category dropdown on mobile, include a Day Planner jump icon, apply Android safe-area bottom padding, and parallelize save writes.

#### Scenario: Expand Notes and Tips to fullscreen editor
- **WHEN** a user taps the expand toggle in the Notes and Tips section of the Activity editor
- **THEN** the dialog transitions to a dedicated fullscreen multiline notes editor with a Done Editing Notes button to return

#### Scenario: Save activity with new city prompts day location update
- **WHEN** a user saves an activity via the UI whose extracted city is not yet listed in that day's `dayLocations`
- **THEN** the system prompts the user to optionally add that city to the day's locations, allowing acceptance or rejection without auto-adding silently

#### Scenario: Open activity directly in Day Planner
- **WHEN** a user taps the open-in-Day-Planner icon in the Activity edit sheet header
- **THEN** the app navigates to the Day Planner focused on that activity's date and scrolled to its start time

### Requirement: Multi-location support for Attraction and Other activities
The system SHALL allow adding, editing, picking, and removing multiple locations on activities categorized as `Attraction` or `Other`, while keeping other single-location categories unchanged.

#### Scenario: Add multiple locations to an Attraction activity
- **WHEN** a user adds multiple locations to an Attraction or Other activity
- **THEN** the system persists all locations in order, uses the primary (first) location where a single location is required, and expands all locations in Day Route Directions and Location Picker dialogs

### Requirement: Linked Hotel and Stay activities
The system SHALL allow linking `Hotel & Stay` activities to an existing Stay, hiding redundant Booking Status, Confirmation Reference, and Linked Stay Address fields while linked, and allowing navigation, unlinking, or deletion.

#### Scenario: Unlink or delete a stay-linked activity
- **WHEN** a user unlinks a stay-linked activity
- **THEN** the system clears `stayId` (including deleting the field in Firestore) and updates the stay's linked activity references without leaving stale links

### Requirement: Transport activities and flight transfer linking
The system SHALL support dual From and To locations on `Transport` activities, allow stay-backed read-only endpoints, and provide a Flight Transfer toggle (positioned after times and before Route Locations) that reveals flight linking and persistent mutually exclusive `To Airport` / `From Airport` direction state.

#### Scenario: Link a transport activity as a flight transfer
- **WHEN** a user enables the Flight Transfer toggle on a Transport activity, links a flight, and selects `To Airport` or `From Airport`
- **THEN** the corresponding To or From endpoint binds to the linked flight's departure or arrival airport, persists the direction attribute, and appears in the flight's linked transfers section
