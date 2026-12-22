# Spec Delta

## ADDED Requirements

### Requirement: Itinerary opens on the relevant day
The system SHALL open the Itinerary views at today during the trip and at the first day otherwise, using the full width of the screen.

#### Scenario: Open the board on a phone
- **WHEN** a user opens the Full view on a viewport under 600dp
- **THEN** the relevant day's column is fully visible, with no empty area before the first day taking up a large part of the screen, and the edge of the next day shows that there is more

## MODIFIED Requirements

### Requirement: Itinerary tab header and view mode switching
The system SHALL provide four view modes (Full, Compact, Calendar, Map) inside the Itinerary tab, chosen from one control in the header that names all four in text at every width. In Full and Compact, a bar under the header SHALL show the selected day as `Day N` with its date, open the list of days, and offer the trip statistics. The shared add button SHALL be available.

#### Scenario: View Itinerary header on mobile
- **WHEN** a user opens the Itinerary tab on a mobile viewport (< 600dp)
- **THEN** the header omits the static `ITINERARY` text and chevron buttons, shows all four view modes with the current one marked, displays `Day N` and its date in the bar below, and avoids horizontal overflow

#### Scenario: Choose a view mode on mobile
- **WHEN** a user on a mobile viewport (< 600dp) uses the view mode control
- **THEN** one tap on a mode's name opens it on the same day
