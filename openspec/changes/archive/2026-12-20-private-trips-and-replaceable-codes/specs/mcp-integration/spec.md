## ADDED Requirements

### Requirement: MCP updates leave sharing settings alone
The system SHALL limit MCP updates of an existing trip to itinerary details, and SHALL NOT change its owner, members, invite code, default invite role or group link, even if the server holds an older copy of the trip. Trips created through MCP SHALL be joinable with their invite code.

#### Scenario: Assistant edits a trip somebody just joined
- **WHEN** an assistant updates a trip after a person joined or the code was replaced, and the server loaded the trip before that
- **THEN** the itinerary change is saved, the person stays a member and the new code stays valid
