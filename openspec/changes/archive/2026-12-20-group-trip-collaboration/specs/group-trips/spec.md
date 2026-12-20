# Spec Delta: Group Trips

## Purpose

Enables multiple independent travelers, couples, and families to link their Party Trips into a shared Group Trip, control item-level privacy, switch or combine participant views via a Participant Lens Bar, promote Activities/Stays/Flights into single-owner Group Items with opt-in/out, and attach private or shared personal details.

## ADDED Requirements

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
