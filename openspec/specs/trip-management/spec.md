# Trip Management

## Purpose

Manages the lifecycle of travel trips in Trippy, including creating, editing, switching, and deleting trips, configuring origin and return locations, storing trip-level notes and attachments, and providing pre-seeded sample itineraries.

## Requirements

### Requirement: Multi-trip dashboard and active trip selection
The system SHALL display all trips accessible to the signed-in user in the Trips dashboard, showing each trip's title, destination, date range, duration in days, member role, active status indicator, and summary badges for notes, links, attachments, and offline readiness.

#### Scenario: Switch active trip from dashboard
- **WHEN** a user selects a trip card on the Trips dashboard
- **THEN** the system sets that trip as the active trip and navigates to the Day Planner tab

#### Scenario: Responsive card action layout on mobile
- **WHEN** the Trips dashboard is viewed on a mobile viewport under 600dp wide
- **THEN** each trip card places its action buttons (Invite, Export, Edit, Delete) on a dedicated bottom row without overflowing the card bounds

### Requirement: Trip creation with origin and return locations
The system SHALL allow authenticated users to create a new trip with a title, destination, start and end dates, starting location, finishing location, default invite role, and optional trip-level notes, links, and attachments.

#### Scenario: Create trip using floating action button
- **WHEN** a user taps the bottom-right floating action button on the Trips dashboard and submits valid trip details
- **THEN** the system creates the trip with a unique alphanumeric invite code, assigns the creator as Owner, and adds the trip to the user's trip list

#### Scenario: Default start and finish locations from Home setting
- **WHEN** a user has configured a Home location in Settings and opens the Create Trip dialog
- **THEN** the system prepopulates both the starting location and finishing location fields with the moniker `Home`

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

### Requirement: Trip deletion restricted to owners
The system SHALL allow only the trip Owner to delete a trip after confirming the action, permanently removing the trip and its associated itinerary data.

#### Scenario: Owner deletes a trip
- **WHEN** a trip Owner initiates trip deletion and confirms the confirmation dialog
- **THEN** the system deletes the trip and removes it from the Trips dashboard

#### Scenario: Non-owner cannot delete a trip
- **WHEN** an Editor or Viewer views a shared trip
- **THEN** the system prevents deleting the trip in both the UI and backend security rules

### Requirement: Dashboard top bar actions consolidation
The system SHALL consolidate secondary Trips dashboard actions (Import trip(s) from JSON and Join a Trip) into a top-right 3-dots popup menu rather than separate header buttons.

#### Scenario: Access Import and Join actions on Trips tab
- **WHEN** a user opens the 3-dots menu in the Trips dashboard top bar
- **THEN** the system presents options to Import trip(s) from JSON and Join a Trip

### Requirement: Pre-seeded sample trips
The system SHALL provide realistic pre-seeded sample itineraries in local/mock and sandbox modes so users can immediately explore multi-day stays, flights, and daily activities.

#### Scenario: Explore sample itineraries in mock or sandbox mode
- **WHEN** the application or MCP server runs without live user trips in sandbox/mock mode
- **THEN** the system seeds sample multi-day trips containing stays, flights, and categorized activities

### Requirement: Stage-aware active trip header affordances
The system SHALL show the Travel Wallet button at every stage of the active trip and add the shortcut that fits its current stage without exceeding AppBar space constraints.

#### Scenario: Active trip header adapts cleanly on narrow mobile viewports
- **WHEN** an active trip is shown in any stage on a mobile screen (< 600dp)
- **THEN** the AppBar displays the trip name, the Travel Wallet button, the 3-dots menu and the user account avatar without horizontal overflow

### Requirement: Post-Trip automatic Photo Hub AppBar prominence
The system SHALL automatically surface a 1-tap Photo Hub icon in the active trip's top AppBar when the trip enters the `Post-Trip` stage (after `endDate`), while keeping Photo Hub accessible inside the top-right 3-dots menu during `Planning` and `In-Trip` stages so it never crowds the `In-Trip` Doc Wallet.

#### Scenario: Open a completed trip after its end date
- **WHEN** a user opens a trip whose `endDate` is in the past (`Post-Trip` stage) on mobile (< 600dp) or desktop
- **THEN** the top AppBar replaces the `In-Trip` Doc Wallet slot with the 1-tap Photo Hub button showing the count of linked albums without horizontal overflow
