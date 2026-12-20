## ADDED Requirements

### Requirement: Replaceable group invite code
The system SHALL let only the group owner replace the group's invite code after a confirmation. The old code and links with it SHALL stop working at once, and linked parties SHALL stay.

#### Scenario: Owner replaces a group code
- **WHEN** the group owner chooses `Replace invite code` in the `Group Trips` tab or the group detail view and confirms
- **THEN** the group shows a new code, the old code no longer finds the group, and all parties stay linked

#### Scenario: Member looks at the code
- **WHEN** a group member who is not the owner views the group
- **THEN** they can copy and share the code but not replace it

### Requirement: Members without a party are protected
The system SHALL refuse a member who adds another group member that is in no party to their own party, unless that person is the group owner, so that nobody can remove others from the group this way.

#### Scenario: Member claims a person without a party
- **WHEN** a member who is not the group owner adds an existing group member without a party to their own party
- **THEN** backend rules refuse the change
