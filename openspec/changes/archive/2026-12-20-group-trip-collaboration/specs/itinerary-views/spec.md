# Spec Delta: Itinerary Views

## ADDED Requirements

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
