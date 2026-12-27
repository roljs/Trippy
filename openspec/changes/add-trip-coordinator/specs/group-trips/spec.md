# group-trips Specification

## MODIFIED Requirements

### Requirement: Group ownership transfer
The system SHALL allow the group owner to transfer group ownership to the trip owner of any other linked party or, if any trip is coordinated, only to a co-manager. Afterwards the new owner SHALL hold all owner-only management actions. The previous owner SHALL remain a member while they have a linked trip. Trips that the previous owner owns for travelers SHALL go to the new owner.

#### Scenario: Owner hands off a group before stepping back
- **WHEN** the group owner chooses `Transfer ownership`, selects party `Maya`, and confirms
- **THEN** Maya's trip owner becomes the group owner and sees the `Owner` badge and management actions, and the previous owner loses edit and delete actions

#### Scenario: Transfer requires another linked party
- **WHEN** the group owner opens `Transfer ownership` and there is no co-manager and no party with another owner
- **THEN** the system explains that ownership can only be transferred to a linked party or a co-manager and offers no transfer target

#### Scenario: Agency colleague takes over
- **WHEN** the coordinator transfers the group to a co-manager and confirms
- **THEN** the co-manager owns the group and the trips the coordinator owned for travelers, and trips owned by travelers keep their owner

### Requirement: Group membership and role permissions
The system SHALL keep the group owner as a member even when they have no linked trip, and co-managers until they are removed. Other users SHALL remain members only while they belong to a linked party, and only members SHALL see a group's details, parties, and linked trips.

#### Scenario: Non-owner leaves and loses access
- **WHEN** a non-owner member's only linked trip is unlinked from a group and they are not a co-manager
- **THEN** that group no longer appears in their `Group Trips` tab and its details are no longer readable by them

#### Scenario: Trip Editors and Viewers in a party
- **WHEN** a user is an Editor or Viewer on a Party Trip linked to a group
- **THEN** they see the group in their `Group Trips` tab as a member, Editors can unlink that party trip unless it is coordinated, and Viewers can only view the group and its invite code

#### Scenario: Coordinated group and a traveler
- **WHEN** the owner of a group with coordinated trips wants to transfer it to Maya, who is not a co-manager
- **THEN** the system explains that Maya must become a co-manager first

#### Scenario: Editor moves a coordinated trip
- **WHEN** an Editor who is neither its owner nor a coordinator tries to unlink a coordinated trip or link it to another group
- **THEN** it is refused, and nobody new gets access

#### Scenario: Coordinator deletes their account
- **WHEN** a coordinator with a co-manager deletes their account
- **THEN** the group and the trips made for travelers go to the co-manager, and no trip is lost

#### Scenario: Trip leaves the group
- **WHEN** a coordinated trip owned by its traveler is taken out of the group, or the group is deleted
- **THEN** its coordinators lose access to it, and a trip that the coordinator owns stays with the coordinator and the travelers who joined
