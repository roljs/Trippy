# auth-and-collaboration Specification

## MODIFIED Requirements

### Requirement: Trips are visible only to their participants
The system SHALL let only a trip's Owner, Editors and Viewers read the trip. Members of the Group Trip it is linked to SHALL read only a summary with title, destination, dates and places, and the plans shared with the group. Backend rules SHALL refuse every other read, including listing trips, searching them by invite code and listing invites.

#### Scenario: Signed-in user browses for trips of others
- **WHEN** a signed-in user who is not a participant requests a trip, a list of trips or a list of invites directly from the backend
- **THEN** the request is refused and no trip title, member, note or invite code is revealed

#### Scenario: Member of the linked group
- **WHEN** a member of a Group Trip opens a Party Trip linked to that group
- **THEN** the system shows its summary and shared plans read-only

#### Scenario: Group member asks the backend for the trip
- **WHEN** a member of the group who is not on a trip requests that trip directly
- **THEN** the request is refused, and its invite code, notes and files are not revealed

## ADDED Requirements

### Requirement: Only the Owner changes who is on a trip
Backend rules SHALL refuse every change to who can read or edit a trip unless it comes from the Owner, from a person joining with a valid invitation, or from a person leaving. Saving an older copy of a trip SHALL NOT bring back someone who left.

#### Scenario: Editor adds a person
- **WHEN** an Editor writes another user into any list of people on the trip
- **THEN** the change is refused and that user cannot read the trip

#### Scenario: Stale copy
- **WHEN** an Owner's device that was offline saves a trip after a person left it
- **THEN** the edit is saved and that person stays out
