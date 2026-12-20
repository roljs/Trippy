## ADDED Requirements

### Requirement: Imported copies get their own invite code
The system SHALL import a trip that belongs to somebody else as a new trip owned by the importing user, with a new id and a new invite code.

#### Scenario: Import a trip shared as a file
- **WHEN** a user imports a JSON file of a trip that exists and belongs to another user
- **THEN** a copy is created, its invite code differs from the original's, and the original trip is unchanged
