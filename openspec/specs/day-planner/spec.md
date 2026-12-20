# Day Planner

## Purpose

Provides Trippy's default single-day planning workspace with a proportional 24-hour timeline, interactive drag-and-drop and resize scheduling, collapsible header ergonomics, wake-up and sleep-at anchors, and automated planning suggestions.

## Requirements

### Requirement: Default Day tab and initial day selection
The system SHALL present the Day Planner as the first and default top-level tab labeled `Day`, automatically focusing on today's date when within the trip date range or Day 1 otherwise.

#### Scenario: Open trip before or after trip dates
- **WHEN** a user opens a trip whose date range does not include the current date
- **THEN** the Day Planner opens on Day 1 of the trip

#### Scenario: Open trip during active travel dates
- **WHEN** a user opens a trip whose date range includes the current date
- **THEN** the Day Planner opens on the trip day matching the current date

### Requirement: Proportional 24-hour timeline with exact alignment
The system SHALL render a scrollable 24-hour timeline where hourly grid lines align exactly with activity start and end hour boundaries, cards have a minimum visual height equivalent to 30 minutes, overlapping cards split into side-by-side lanes, and initial scroll focuses on the day's active hours.

#### Scenario: Short activity card remains legible
- **WHEN** an activity lasts 15 minutes and is adjacent to another activity
- **THEN** the timeline renders the short activity at a 30-minute minimum card height and splits overlapping lanes so its title and time remain readable without occlusion

#### Scenario: Activity starts and ends on exact hours
- **WHEN** an activity is scheduled from 09:00 to 11:00
- **THEN** its top edge aligns pixel-accurately with the 09:00 horizontal grid line and its bottom edge aligns with the 11:00 horizontal grid line

#### Scenario: Adaptive multi-location display on activity cards
- **WHEN** an activity has multiple locations
- **THEN** the timeline card displays `Multiple Locations` if only one location line fits, or displays as many individual locations as fit when vertical space allows two or more lines

### Requirement: Collapsible day header with default compact mode
The system SHALL default the Day Planner header to a single-line compact mode showing the date, item count badge, Itinerary shortcut, and a subtle zero-height expand arrow under the date, hiding Wake-up and Sleep-at panels until expanded.

#### Scenario: Toggle compact and expanded header while preserving scroll position
- **WHEN** a user taps or double-taps the Day Planner header after scrolling mid-day
- **THEN** the header toggles between compact and expanded modes (revealing or hiding Start/End summary times, Wake-up subheader, and Sleep-at footer) while preserving the current vertical scroll offset

### Requirement: Wake-up and Sleep-at anchors
The system SHALL display Wake-up and Sleep-at anchors in expanded Day Planner mode linking to the governing stay, overnight flight, or trip start/finish location, flagging missing anchors with clickable creation actions.

#### Scenario: Flight-backed Wake-up or Sleep-at anchor
- **WHEN** a day's Wake-up or Sleep-at anchor is backed by a flight
- **THEN** the anchor displays the title formatted as `Flight: <Airline> <FlightNumber>` with direct access to edit the flight

#### Scenario: Home location displayed as moniker
- **WHEN** a day's Wake-up or Sleep-at location matches the user's configured Home location
- **THEN** the anchor displays `Home` rather than the raw street address

### Requirement: Day navigation and cross-view linking
The system SHALL provide centered day navigation controls (previous day, next day, jump-to-day selector), left/right swipe navigation on mobile, and a button to jump to the same day in the Itinerary Full View.

#### Scenario: Swipe between days on mobile
- **WHEN** a user swipes left or right across the Day Planner pane on a mobile device
- **THEN** the Day Planner advances to the next day or returns to the previous day

#### Scenario: Day navigation remains functional after visiting Calendar view
- **WHEN** a user switches from Calendar view back to Day Planner and taps next, previous, or jump-to-day controls
- **THEN** the Day Planner reliably updates the focused day

### Requirement: Direct timeline activity creation, drag-and-drop, and resizing
The system SHALL allow Editors and Owners to add activities via double-tapping an empty timeline slot or tapping the bottom-right icon-only mobile FAB, drag activities to reschedule in 15-minute increments with a ghost card showing live target time, and drag bottom edges to resize duration in 15-minute increments.

#### Scenario: Reschedule activity via drag-and-drop
- **WHEN** a user drags an activity card vertically along the timeline
- **THEN** a ghost preview highlights the target 15-minute slot with a live target time badge, and releasing updates start and end times while preserving duration

#### Scenario: Mobile long-press arming prevents accidental edits during scrolling
- **WHEN** a mobile user performs a normal vertical drag across an activity card or its bottom edge
- **THEN** the timeline scrolls normally, requiring a deliberate long-press hold to arm drag reordering or duration resizing

### Requirement: Flight rendering across spanned days in Day Planner
The system SHALL render flights directly inside the Day Planner timeline with departure-to-arrival duration visuals, spanning all active hours on every calendar day crossed by multi-day flights.

#### Scenario: Overnight flight crosses two days
- **WHEN** a flight departs on Day 1 evening and arrives on Day 2 morning
- **THEN** the Day Planner renders the flight occupying its departure-to-midnight hours on Day 1 and midnight-to-arrival hours on Day 2

### Requirement: Smart planning suggestions panel
The system SHALL analyze the focused day and surface actionable suggestions in a side panel on desktop/web or a top-bar bulb toggle overlay on mobile, automatically clearing suggestions as issues are resolved.

#### Scenario: Missing meal suggestions with one-click creation
- **WHEN** a day lacks an activity tagged as Breakfast, Lunch, or Dinner
- **THEN** the suggestions panel proposes adding each missing meal and opens a prefilled activity sheet at a standard meal time when tapped

#### Scenario: Overlap, missing end time, transport route, and city checks
- **WHEN** a day has overlapping activities, an activity missing an end time, a transport activity missing From/To locations, missing Wake-up/Sleep-at anchors, or an activity city absent from day locations
- **THEN** the suggestions panel flags each condition (suggesting only cities for missing day locations) and allows tapping individual items to resolve them

### Requirement: Group Item rendering and peer overlays in Day Planner
The system SHALL render active Group Items alongside personal items in the Day Planner timeline (including resolving Group Stays and Group Flights for Wake-up and Sleep-at anchors) and SHALL render peer items with participant color accents and initials in Peek and Combine lens modes using dynamic overlap lanes.

#### Scenario: Combined Day Planner displays overlapping peer and group activities
- **WHEN** a user selects `You` and `Maya` in the Participant Lens Bar on Day Planner
- **THEN** personal cards remain editable, Maya's visible cards render read-only with her color accent and initials in side-by-side lanes when overlapping, and shared Group Items render once with a Group badge

### Requirement: Visually indicated expanded group dates in Day Planner
The system SHALL automatically extend the Day Planner navigable date range to include dates outside the user's own Party Trip whenever active Group Items occur on those dates, displaying a clear `[Group Day]` badge and explanation banner while viewing an expanded date.

#### Scenario: Navigate to a Group Day outside personal trip dates
- **WHEN** a participant whose Party Trip spans Oct 4–10 navigates to a Group Welcome Dinner scheduled on Oct 2
- **THEN** Day Planner allows viewing Oct 2, displays a `[Group Day]` header pill and notice explaining the date is extended by Group plans, and shows the Oct 2 Group Items
