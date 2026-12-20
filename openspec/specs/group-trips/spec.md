# group-trips Specification

## Purpose

Enables multiple independent travelers, couples, and families to link their Party Trips into a shared Group Trip, control item-level privacy, switch or combine participant views via a Participant Lens Bar, promote Activities/Stays/Flights into single-owner Group Items with opt-in/out, and attach private or shared personal details.

## Requirements

### Requirement: Group Trip creation and Party Trip linking
The system SHALL allow authenticated users to create a Group Trip with a title, date window, and unique alphanumeric Group Invite Code, and SHALL allow other users to join by linking an existing Party Trip or creating a new Party Trip with a customizable party display name and color.

#### Scenario: Couple links an existing shared Party Trip to a Group Trip
- **WHEN** a user enters a valid Group Invite Code in the Join Group Trip dialog, selects an existing couple-shared Trip, sets party display name `Alex & Sam` and color, and confirms
- **THEN** the system links that Party Trip as a single participant unit in the Group Trip without altering the couple's existing Trip co-editors or invite code

#### Scenario: Solo trips remain uncluttered
- **WHEN** a user views a Trip that is not linked to any Group Trip
- **THEN** the system hides the Participant Lens Bar and all group sharing controls so the UI remains identical to single-trip mode

### Requirement: Forward-only per-party privacy defaults and item visibility
The system SHALL let each party choose `Shared by default` (the recommended default) or `Private by default` when joining a Group Trip, stamp each new item's visibility from that default, allow toggling any personal item between Private and Visible to Group, and apply later default changes only to future items.

#### Scenario: Changing default privacy preserves existing items
- **WHEN** a party joins with `Shared by default`, creates items, and later switches their Group Settings default to `Private by default`
- **THEN** previously created items retain their existing visibility while newly created items default to Private

#### Scenario: Private items are strictly hidden from peers
- **WHEN** a party marks an activity, stay, or flight as Private and another group member switches to or combines that party's lens
- **THEN** the private item is excluded at both the Firestore query/rules layer and the UI layer

### Requirement: Participant Lens Bar for switching and combining views
The system SHALL display a compact, horizontally scrollable Participant Lens Bar below the active trip AppBar whenever the active trip belongs to a Group Trip, supporting Solo (`You`), single-peer Peek (read-only), multi-peer Combine (2+ selected parties), and `All` across Day, Itinerary, Flights, Stays, and Activities tabs.

#### Scenario: Switch to peek at a peer's itinerary
- **WHEN** a user taps another participant's pill in the Participant Lens Bar
- **THEN** all travel tabs switch to show that peer's visible items plus applicable Group Items in read-only mode with a clear banner identifying whose plan is shown and a quick return to `You`

#### Scenario: Combine multiple participants on mobile and desktop
- **WHEN** a user enables Combine mode and selects two or more participant pills (or `All`) on either a desktop or mobile (< 600dp) viewport
- **THEN** the active view merges selected participants' visible plans with distinct participant color badges and initials, rendering each Group Item only once without duplication

### Requirement: Group Item upgrade, downgrade, and party-level ownership transfer
The system SHALL allow Owners and Editors of a Party Trip to upgrade any personal Activity, Stay, or Flight into a Group Item that appears in participants' views with live updates, downgrade an owned Group Item back to their Party Trip, or transfer ownership to another participating Party Trip.

#### Scenario: Couple shares edit ownership of an upgraded Group Stay
- **WHEN** Alex (an Editor on the `Alex & Sam` Party Trip) upgrades an Airbnb Stay to a Group Stay
- **THEN** the Stay moves to the Group Trip with `Alex & Sam` as the owning party, allowing both Alex and Sam to edit, transfer, or downgrade it while other group parties see it read-only

#### Scenario: Downgrade a Group Item back to personal trip
- **WHEN** the owning party downgrades a Group Activity, Stay, or Flight
- **THEN** the item returns to the owning party's Trip as a personal Visible item (no longer auto-injected into other parties' Solo views, yet still viewable via the Lens Bar)

#### Scenario: Linked activities remain personal on Stay or Flight upgrade
- **WHEN** a party upgrades a Stay or Flight that has linked check-in/out or airport transfer activities
- **THEN** the linked activities remain personal to that party, while peers viewing the Group Stay or Group Flight see quick actions to add their own personal check-in/out or airport transfer and receive a sync prompt if the Group Stay/Flight time later changes

### Requirement: Group Item participation subset and opt-in or opt-out
The system SHALL assign upgraded Group Items to all group parties by default (or an owner-selected subset) and SHALL allow any non-owning party to opt out of or opt back into a Group Item so non-participating members avoid schedule or lodging conflicts.

#### Scenario: Non-owner opts out of a shared Airbnb stay
- **WHEN** a participant who booked a separate hotel taps `Opt out` on a Group Stay
- **THEN** the Group Stay disappears from their Solo Day Planner, Wake-up/Sleep-at anchors, Stays view, and Calendar view without affecting other group members, and remains re-joinable via Group/All lens

### Requirement: Pay-as-you-go shareable personal details on Group Items
The system SHALL provide a collapsible personal details section on every Group Item (hidden behind a single `+ Add my personal details` action when empty) allowing each party to store personal seat, booking reference, notes, links, and attachments with an always-visible `Private` or `Shared with Group` toggle and clickable peer chips for anyone who shared details.

#### Scenario: Attach and toggle visibility of personal flight PDF on a Group Flight
- **WHEN** a participant adds their seat and flight confirmation PDF to a Group Flight and toggles the status pill from `Private` to `Shared with Group`
- **THEN** the status pill visibly updates to `Shared with Group`, and other group members see a clickable chip for that party under `Shared by others` to view the shared seat, ref, notes, links, and PDF

#### Scenario: Keep personal details private on a Group Item
- **WHEN** a participant leaves their personal details set to `Private`
- **THEN** only editors of their own Party Trip can read or edit those details in both the UI and Firestore security rules, and their party is omitted from `Shared by others`

### Requirement: Leaving a Group Trip safeguards owned Group Items
The system SHALL require a party leaving a Group Trip to transfer ownership of or downgrade every Group Item owned by that party before detaching their Party Trip from the group.

#### Scenario: Attempt to leave group while owning a Group Stay
- **WHEN** a party initiates Leave Group while owning one or more active Group Items
- **THEN** the system lists the owned Group Items and prompts the user to transfer each to another party or downgrade it to their own Trip before completing removal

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

### Requirement: Shared group photo albums alongside party albums
The system SHALL allow Group Trip participants to designate a primary Group Photo Album accessible to all members and to add optional per-party albums visible inside the Group Photo Hub.

#### Scenario: Peer opens Group Photo Hub
- **WHEN** any member of a Group Trip opens the Photo Hub from the active trip
- **THEN** the hub displays the Group Trip's primary designated album and all group-visible participant albums regardless of which party linked them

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
