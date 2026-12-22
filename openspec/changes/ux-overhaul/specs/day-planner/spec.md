# Spec Delta

## ADDED Requirements

### Requirement: Timeline opens at what matters
The system SHALL open today's timeline at the current time, or at the next item if nothing is under way. Any other day SHALL open at its first item. The position SHALL be set once the day's flights, stays and activities are loaded, and SHALL NOT move after the user has scrolled.

#### Scenario: Only an evening flight today
- **WHEN** a user opens today's timeline at 4:50 PM and the only item is a flight at 7:50 PM
- **THEN** the flight is visible without scrolling

#### Scenario: Items load after the screen appears
- **WHEN** the items of the day arrive after the timeline is shown and the user has not scrolled
- **THEN** the timeline moves to the position it would have had with the items already loaded

#### Scenario: Day without items
- **WHEN** a user opens a day other than today that has no items
- **THEN** the timeline opens in the morning and says that nothing is planned, with an add action for Owners and Editors

### Requirement: Current time on the timeline
The system SHALL mark the current time on today's timeline and SHALL offer to return to today when another day is shown during the trip.

#### Scenario: Return to today
- **WHEN** a user viewing Day 5 while the trip is on Day 2 uses the today action
- **THEN** Day 2 is shown at the current time

## MODIFIED Requirements

### Requirement: Collapsible day header with default compact mode
The system SHALL show the trip name and the day strip in the folded Day Planner header, and SHALL open and close the Wake-up and Sleep-at panels together with the header, without an expand arrow.

#### Scenario: Toggle compact and expanded header while preserving scroll position
- **WHEN** a user double-taps an empty part of the Day Planner header after scrolling mid-day
- **THEN** the header toggles between folded and open (revealing or hiding Start/End summary times, Wake-up subheader, and Sleep-at footer) while preserving the current vertical scroll offset

#### Scenario: Hidden picture
- **WHEN** a user hid the picture and opens the header on `Day`
- **THEN** the picture opens together with the Wake-up and Sleep-at panels

### Requirement: Day navigation and cross-view linking
The system SHALL provide a day strip in the Day Planner header showing weekday and date of the trip's days with the focused day marked, left/right swipe navigation on mobile, and a slim bar under the header that stays in view with the focused date, which opens a list of all days, a button to jump to the same day in the Itinerary Full View, and buttons for directions and suggestions.

#### Scenario: Pick a nearby day
- **WHEN** a user on a viewport under 600dp taps a day in the strip
- **THEN** the Day Planner shows that day and the strip keeps it in view

#### Scenario: Long trip
- **WHEN** a trip has more days than fit in the strip
- **THEN** the strip scrolls sideways, opens with the focused day in view, and picking from the list reaches any day without scrolling the strip

#### Scenario: Swipe between days on mobile
- **WHEN** a user swipes left or right across the Day Planner pane on a mobile device
- **THEN** the Day Planner advances to the next day or returns to the previous day, and the strip follows

#### Scenario: Day navigation remains functional after visiting Calendar view
- **WHEN** a user switches from Calendar view back to Day Planner and picks another day from the strip or the list
- **THEN** the Day Planner reliably updates the focused day

### Requirement: Smart planning suggestions panel
The system SHALL analyze the focused day and surface actionable suggestions in a side panel on desktop/web or a top-bar bulb toggle overlay on mobile, automatically clearing suggestions as issues are resolved. Problems that break the plan SHALL be listed before optional ideas and look different from them.

#### Scenario: Missing meal suggestions with one-click creation
- **WHEN** a day lacks an activity tagged as Breakfast, Lunch, or Dinner
- **THEN** the suggestions panel proposes adding each missing meal as an optional idea and opens a prefilled activity sheet at a standard meal time when tapped

#### Scenario: Overlap, missing end time, transport route, and city checks
- **WHEN** a day has overlapping activities, an activity missing an end time, a transport activity missing From/To locations, missing Wake-up/Sleep-at anchors, or an activity city absent from day locations
- **THEN** the suggestions panel flags each condition (suggesting only cities for missing day locations) and allows tapping individual items to resolve them

#### Scenario: Problems and ideas on the same day
- **WHEN** a day has two overlapping activities and no lunch
- **THEN** the overlap is listed first as something to fix, the lunch follows as an idea, and the count on the mobile bulb counts only things to fix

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
- **THEN** the timeline card displays how many there are, such as `3 places`, if there is no room for all, or their names when they fit

### Requirement: Wake-up and Sleep-at anchors
The system SHALL display Wake-up and Sleep-at anchors in the opened Day Planner header linking to the governing stay, overnight flight, or trip start/finish location, flagging missing anchors with clickable creation actions.

#### Scenario: Flight-backed Wake-up or Sleep-at anchor
- **WHEN** a day's Wake-up or Sleep-at anchor is backed by a flight
- **THEN** the anchor displays the title formatted as `Flight: <FlightNumber>`, with the airline before a number that does not name it, with direct access to edit the flight

#### Scenario: Home location displayed as moniker
- **WHEN** a day's Wake-up or Sleep-at location matches the user's configured Home location
- **THEN** the anchor displays `Home` rather than the raw street address
