# Spec Delta: Group Trips

## Purpose

Lets travelers create, find, link, edit, hand off, and delete Group Trips from a dedicated Group Trips view, independent of whether any Party Trip is currently linked, so no group is ever lost or left unmanageable.

## ADDED Requirements

### Requirement: Group Trips tab in the Trips section
The system SHALL present the Trips section as two tabs, `My Trips` (the existing trip dashboard, unchanged) and `Group Trips`. The `Group Trips` tab SHALL list every active Group Trip the signed-in user is a member of, including groups with no linked Party Trips.

#### Scenario: Member sees all of their groups including empty ones
- **WHEN** a signed-in user who owns one empty group and belongs to two other groups opens the `Group Trips` tab
- **THEN** all three groups are listed, each showing title, destination, date window, party count, the user's own linked trip (or `No trip linked`), and an `Owner` badge on the group the user owns

#### Scenario: Mobile layout of the Group Trips tab
- **WHEN** the user opens the `Group Trips` tab on a viewport narrower than 600dp
- **THEN** groups render as full-width stacked cards with no horizontal overflow, and the tabs remain reachable at the top of the Trips section

#### Scenario: No groups yet
- **WHEN** a user who belongs to no Group Trip opens the `Group Trips` tab
- **THEN** an empty state explains Group Trips and offers `Create Group Trip` and `Join Group Trip` actions

### Requirement: Invite code always retrievable from the Group Trips tab
The system SHALL display each listed group's invite code with copy and share actions in the Group Trips tab and the group detail view, whether or not the viewer has a linked trip.

#### Scenario: Recover a forgotten invite code
- **WHEN** a group owner whose group has no linked trips taps the copy action on that group's card
- **THEN** the group's invite code is copied to the clipboard and a confirmation is shown

### Requirement: Standalone Group Trip creation
The system SHALL allow a signed-in user to create a Group Trip by providing a title, destination, and start and end dates without linking any trip. Linking one of the user's trips during creation SHALL be optional, and the creator SHALL become the group owner and a member.

#### Scenario: Organizer creates a group before planning any trip
- **WHEN** a user opens `Create Group Trip`, enters title `Lisbon 2027`, destination `Lisbon`, and a date window, leaves `Link a trip` empty, and confirms
- **THEN** an empty Group Trip is created with a unique invite code, the user is its owner, and it appears in the user's `Group Trips` tab with `No trip linked`

#### Scenario: Creator optionally links a trip during creation
- **WHEN** a user creates a Group Trip and selects one of their existing trips under `Link a trip`
- **THEN** the group is created and that trip is linked as the creator's party, exactly as when joining with that trip

#### Scenario: End date before start date is rejected
- **WHEN** a user tries to create or edit a Group Trip whose end date is earlier than its start date
- **THEN** the system blocks submission and shows a validation message

### Requirement: Linking and unlinking trips after group creation
The system SHALL let any group member link one of their trips that is not already in a group, either an existing trip or a new trip created in the same flow, to a Group Trip from the group detail view. A member SHALL be able to unlink their own linked trip, which follows the existing leave-group safeguards for owned Group Items.

#### Scenario: Owner links an existing trip to their empty group
- **WHEN** the owner of an empty group opens it, chooses `Link a trip`, selects one of their trips that is not in a group, sets a party name and color, and confirms
- **THEN** that trip becomes the owner's party in the group, and its travel tabs show the Participant Lens Bar

#### Scenario: Member creates a new trip for the group
- **WHEN** a group member chooses `Link a trip`, then `Create new trip`
- **THEN** a new trip prefilled with the group's title, destination, and dates is created and linked as that member's party in one step

#### Scenario: Trips already in another group are not offered
- **WHEN** a member opens `Link a trip`
- **THEN** trips already linked to any Group Trip are excluded from the selectable list

#### Scenario: Unlinking keeps the group for its owner
- **WHEN** the owner unlinks the last linked trip from their group
- **THEN** the group remains in the owner's `Group Trips` tab as an empty group that can still be edited, re-linked, or deleted

### Requirement: Group owner edits group details
The system SHALL allow only the group owner to edit a Group Trip's title, destination, and date window. All members SHALL see the updated details, including in the invite preview shown to joining users.

#### Scenario: Owner updates the date window
- **WHEN** the group owner edits the group's dates and saves
- **THEN** the new dates appear for all members in the `Group Trips` tab and in the invite preview, and linked Party Trips keep their own dates unchanged

#### Scenario: Non-owner cannot edit group details
- **WHEN** a member who is not the group owner opens the group detail view
- **THEN** edit, transfer ownership, and delete actions are not shown, and any direct attempt to change group metadata is rejected by the backend

### Requirement: Group ownership transfer
The system SHALL allow the group owner to transfer group ownership to the trip owner of any other linked party. Afterwards the new owner SHALL hold all owner-only management actions and the previous owner SHALL remain a member while they have a linked trip.

#### Scenario: Owner hands off a group before stepping back
- **WHEN** the group owner chooses `Transfer ownership`, selects party `Maya`, and confirms
- **THEN** Maya's trip owner becomes the group owner and sees the `Owner` badge and management actions, and the previous owner loses edit and delete actions

#### Scenario: Transfer requires another linked party
- **WHEN** the group owner opens `Transfer ownership` and no other party is linked
- **THEN** the system explains that ownership can only be transferred to a linked party and offers no transfer target

### Requirement: Deleting an empty Group Trip
The system SHALL allow the group owner to delete a Group Trip that has no linked parties and no Group Items after confirmation. Deletion SHALL remove the group and revoke its invite code.

#### Scenario: Owner deletes an empty group
- **WHEN** the owner of an empty group chooses `Delete group` and confirms
- **THEN** the group disappears from the `Group Trips` tab, and joining with its invite code reports that the group no longer exists

### Requirement: Deleting a Group Trip that still has linked parties
The system SHALL allow the group owner to delete a Group Trip with linked parties at any time after a confirmation listing the affected parties. The group SHALL become dissolved and its invite revoked, every linked trip SHALL be unlinked, and every Group Item SHALL return to its owning party's trip as a personal item.

#### Scenario: Owner deletes a group with three linked parties
- **WHEN** the owner deletes a group linked to their own trip and two other parties' trips, one of which owns a Group Stay
- **THEN** the owner's trip is unlinked immediately, the group no longer appears in anyone's `Group Trips` tab or can be joined, and each other party's trip is unlinked with its owned Group Items restored as personal items

#### Scenario: Party cleanup happens when that party next opens Trippy
- **WHEN** a member of a dissolved group opens Trippy while their trip is still linked to it
- **THEN** their trip is unlinked, Group Items owned by their party become personal items on their trip, peer and Group Items from that group stop appearing, and they see a notice that the group was deleted by its owner

#### Scenario: Personal details on dissolved Group Items are not lost for their author
- **WHEN** a Group Item owned by a party is restored to that party's trip during dissolution
- **THEN** the item keeps its core details, attachments, and links, while other parties' personal detail overlays on that item are no longer shown to anyone

### Requirement: Group membership and role permissions
The system SHALL keep the group owner as a member even when they have no linked trip. Other users SHALL remain members only while they belong to a linked party, and only members SHALL see a group's details, parties, and linked trips.

#### Scenario: Non-owner leaves and loses access
- **WHEN** a non-owner member's only linked trip is unlinked from a group
- **THEN** that group no longer appears in their `Group Trips` tab and its details are no longer readable by them

#### Scenario: Trip Editors and Viewers in a party
- **WHEN** a user is an Editor or Viewer on a Party Trip linked to a group
- **THEN** they see the group in their `Group Trips` tab as a member, Editors can unlink that party trip, and Viewers can only view the group and its invite code
