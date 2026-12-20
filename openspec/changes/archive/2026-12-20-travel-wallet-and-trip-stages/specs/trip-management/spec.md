# Spec Delta: Trip Management

## ADDED Requirements

### Requirement: Stage-aware active trip header affordances
The system SHALL adapt the active trip's top AppBar actions automatically to the trip's current stage (`Planning`, `In-Trip`, `Post-Trip`), surfacing the most contextually relevant shortcut on mobile without exceeding AppBar space constraints.

#### Scenario: Active trip header adapts cleanly on narrow mobile viewports
- **WHEN** an active trip transitions into `In-Trip` on a mobile screen (< 600dp)
- **THEN** the AppBar displays the 1-tap Doc Wallet button alongside the 3-dots menu and user account avatar without truncating the trip title or causing horizontal overflow
