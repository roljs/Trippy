# trip-coordination Specification

## ADDED Requirements

### Requirement: Choosing who plans the individual trips
The system SHALL ask the creator of a Group Trip whether each traveler plans their own trip or the creator plans them as Trip Coordinator. Choosing each traveler SHALL continue with the existing flow.

#### Scenario: Self-managed group
- **WHEN** the creator chooses `Each traveler`
- **THEN** the group is created as before, and no trips are created for others

#### Scenario: Coordinated group
- **WHEN** the creator chooses `I do, as Trip Coordinator` and continues
- **THEN** the system asks for the travelers

#### Scenario: Guest
- **WHEN** a guest without an account chooses to be Trip Coordinator
- **THEN** they are asked to sign in first, and keep what they entered

#### Scenario: Adding travelers to a self-managed group
- **WHEN** the owner of a self-managed group adds a traveler
- **THEN** a coordinated trip is created for them and all other trips stay as they are

### Requirement: Coordinator who travels too
The system SHALL ask whoever creates a coordinated Group Trip whether they travel too, without assuming an answer, and let them choose a new trip, one of their own trips that is in no group, or no trip. Their trip SHALL be created or linked together with the group. It SHALL stay theirs: co-managers see only what it shares with the group.

#### Scenario: New trip
- **WHEN** the coordinator chooses `Yes, with a new trip`
- **THEN** the group starts with a trip of theirs that has the group's name, destination and dates

#### Scenario: Existing trip
- **WHEN** the coordinator chooses `Yes, with one of my trips` and picks one
- **THEN** that trip is in the group with its own dates and plans, and the group's dates that were entered stay

#### Scenario: Only planning
- **WHEN** the coordinator chooses `No, I only plan`
- **THEN** the group has only the trips of the travelers, and they can add their own later

#### Scenario: No answer
- **WHEN** the coordinator continues without an answer, or without picking the trip
- **THEN** the system asks for it and creates nothing

#### Scenario: No trip to choose from
- **WHEN** the coordinator has no trip that can join the group
- **THEN** only a new trip and no trip are offered

### Requirement: Trips created from traveler names
The system SHALL create one trip in the group for each traveler or set of travelers who share a trip, with the group's destination and dates. A name SHALL be enough; emails SHALL be optional and can be added later. The group owner SHALL own these trips, also when a co-manager adds them, and their plans SHALL start as Private.

#### Scenario: Names without emails
- **WHEN** the coordinator adds `Kim & Jo` as one trip, `Maya` and `Leo` without any email, and confirms
- **THEN** three trips are created that the coordinator can plan at once, and nobody is contacted

#### Scenario: Pasting a list
- **WHEN** the coordinator pastes one traveler per line, some with an email
- **THEN** the system shows the travelers it found before adding them, and marks lines it could not read

#### Scenario: A trip could not be created
- **WHEN** the connection is lost while the trips are being created
- **THEN** the group keeps the trips that exist, shows which are missing, and trying again creates no duplicates

#### Scenario: Phone
- **WHEN** the coordinator adds travelers on a viewport narrower than 600dp
- **THEN** all fields and the confirm action are reachable without horizontal scrolling

### Requirement: Inviting travelers is separate and optional
The system SHALL let coordinators invite a traveler at any time, by a prepared email in their own mail app, a link, or a code for that trip only. The system SHALL show for each traveler whether they are not invited, invited, or joined. Emails SHALL be visible to coordinators only.

#### Scenario: Invite later
- **WHEN** the coordinator adds an email to Leo and chooses to invite
- **THEN** their mail app opens with a message that holds the link and code of Leo's trip, and Leo is shown as invited

#### Scenario: Another traveler looks for emails
- **WHEN** a traveler of the group reads the group or any trip
- **THEN** no email that a coordinator entered is available to them

### Requirement: Personal invitations
Invitations to a coordinated trip SHALL work once, for 30 days, and SHALL be cancelable. The trip's general invite code SHALL NOT work while the trip is coordinated.

#### Scenario: Code is forwarded
- **WHEN** Leo has joined and someone else uses the same link
- **THEN** it is refused, and the page suggests asking the coordinator for a new one

#### Scenario: Wrong person joined
- **WHEN** a coordinator sees under the traveler that the wrong account joined and removes it
- **THEN** that account loses access at once and the coordinator can send a new invitation

### Requirement: Accepting a prepared trip
The system SHALL show an invited traveler the trip, and that its coordinators can see and change everything in it, before they join. On joining, the traveler SHALL become an Editor of that trip.

#### Scenario: Traveler joins
- **WHEN** Leo opens the invitation and joins
- **THEN** Leo can see and change the trip that was planned for them, and the coordinator remains its owner

#### Scenario: Trip for two people
- **WHEN** a coordinator invites Kim and Jo, who share a trip
- **THEN** each gets an invitation of their own, and joins as that traveler

### Requirement: Making a traveler the owner
The system SHALL let the coordinator make a traveler who has joined the owner of their trip, after a confirmation. Coordinators SHALL keep managing the trip until its owner ends that.

#### Scenario: Handover
- **WHEN** the coordinator makes Kim the owner of a trip
- **THEN** only Kim can delete it or end its coordination, and the coordinators can still change its plans

#### Scenario: Traveler leaves
- **WHEN** Leo leaves the trip that was planned for them
- **THEN** they lose access, the trip and its plans stay with the coordinators, and Leo is shown as not joined

#### Scenario: Traveler has not joined
- **WHEN** nobody has joined a trip
- **THEN** making a traveler the owner is not offered

### Requirement: Opting in with one's own trip
The system SHALL let the owner of a trip in the group allow its coordinators to manage it, when joining or later, and end this at any time. It SHALL be off by default, and the system SHALL say that it covers co-managers and private plans and documents.

#### Scenario: Joining without a choice
- **WHEN** a user joins with their own trip and does not turn it on
- **THEN** the coordinators see only the plans shared with the group

#### Scenario: Ending it
- **WHEN** the trip's owner turns it off
- **THEN** all coordinators lose access to the trip at once, and plans they added stay

#### Scenario: Editor or Viewer of the trip
- **WHEN** a member who is not the trip's owner opens the group
- **THEN** they see whether the trip is coordinated but cannot change it

### Requirement: Co-managers
The system SHALL let the group owner appoint and remove co-managers. Co-managers SHALL be able to see and change all coordinated trips, see Logistics, and add and invite travelers. They SHALL NOT delete or hand over the group or a trip, or appoint others.

#### Scenario: Co-manager joins
- **WHEN** a person accepts a co-manager invitation
- **THEN** they can plan every coordinated trip of the group, including ones added later

#### Scenario: Co-manager is removed
- **WHEN** the group owner removes a co-manager
- **THEN** that person can no longer read the coordinated trips or Logistics

#### Scenario: Removed co-manager knows codes
- **WHEN** a removed co-manager uses any code or link they saw before
- **THEN** it is refused

#### Scenario: Co-manager travels too
- **WHEN** a removed co-manager is also the traveler of one trip
- **THEN** they stay on that trip and lose the others

#### Scenario: Added after travelers joined
- **WHEN** a co-manager is added after Leo joined
- **THEN** Leo's trip shows once that this person can now see and change it

#### Scenario: Invitation used twice
- **WHEN** a co-manager invitation was used or is older than 14 days
- **THEN** it is refused

### Requirement: Always clear whose trip is open
The system SHALL name the traveler wherever a coordinated trip is open or listed, and SHALL list coordinated trips apart from the user's own. A trip the user coordinates SHALL NOT open by default while they have one of their own.

#### Scenario: Planning for Leo
- **WHEN** a coordinator opens Leo's trip on any tab
- **THEN** the header names Leo and says that the user coordinates it, and Leo's plans are not labeled as `You`

#### Scenario: My Trips
- **WHEN** a coordinator with one trip of their own and four coordinated trips opens My Trips
- **THEN** the coordinated trips are in a section of their own, under their group

### Requirement: Adding one plan to several trips
The system SHALL let coordinators add one flight, stay or activity to several coordinated trips at once, as a copy for each trip or as one shared plan, and SHALL show who has other plans at that time.

#### Scenario: Dinner for three of four
- **WHEN** the coordinator adds a dinner as copies and picks three trips
- **THEN** each of the three trips has the dinner, and changing it in one trip leaves the others unchanged

### Requirement: Shared plans of the coordinators
The system SHALL let coordinators create shared group plans that belong to the coordinators and to no traveler's trip. Every coordinator SHALL be able to change them. Travelers SHALL be able to see them, add personal details and opt out, but not change them for others.

#### Scenario: Coordinator who does not travel
- **WHEN** a coordinator without a trip of their own adds a shared welcome dinner for everybody
- **THEN** it appears in every trip of the group as a plan of the Trip Coordinator

#### Scenario: Time changes
- **WHEN** a co-manager moves the shared dinner to 8:00 PM
- **THEN** it moves in every trip that takes part

#### Scenario: Group is deleted
- **WHEN** the group is deleted
- **THEN** every trip that took part keeps its own copy of the dinner

### Requirement: Sharing lists as text
The system SHALL let coordinators copy or share arrivals, rooms, or a day-by-day list of the group as text, after a preview.

#### Scenario: Arrivals for a driver
- **WHEN** the coordinator shares arrivals
- **THEN** the text has date, time, flight and names, sorted by time, and no private notes, codes or documents
