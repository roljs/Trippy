# Spec Delta: Day Planner

## ADDED Requirements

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
