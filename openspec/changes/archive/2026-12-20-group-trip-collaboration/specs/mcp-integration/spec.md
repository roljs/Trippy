# Spec Delta: MCP Server Integration

## ADDED Requirements

### Requirement: Group Trip awareness and ownership enforcement in MCP tools
The system SHALL include active opted-in Group Items (tagged with group ownership and read-only status when owned by another party) in MCP trip detail reads and SHALL reject MCP mutations targeting Group Items not owned by the authenticated user's Party Trip.

#### Scenario: AI assistant reads a trip participating in a Group Trip
- **WHEN** an authenticated MCP client invokes `trippy_get_trip_details` for a Party Trip linked to a Group Trip
- **THEN** the response includes the party's personal items plus all opted-in Group Items annotated with `isGroupItem`, `ownerPartyName`, and `canEdit` so the AI avoids double-booking over shared group plans

#### Scenario: AI assistant attempts to modify another party's Group Item
- **WHEN** an authenticated MCP client invokes an update or delete tool against a Group Item owned by a different party
- **THEN** the MCP server rejects the write with a clear ownership permission error
