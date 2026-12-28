# mcp-integration Specification

## ADDED Requirements

### Requirement: Assistants can create and change group trips
The system SHALL let an MCP client with write access list the user's groups, read one, create a self-managed or coordinated group, and change its title, destination and dates, with the same limits and permissions as in the app.

#### Scenario: Coordinated group in one request
- **WHEN** a user asks their assistant to create `Lisbon in May` for Kim & Jo, Maya and Leo, planned by the user
- **THEN** the group and three trips that the user coordinates are created, nobody is contacted, and the answer lists the ID of the group and of each trip

#### Scenario: The user travels too
- **WHEN** the assistant creates a group with a new trip for the user, or with one they have
- **THEN** that trip is in the group and stays the user's own, and repeating the request adds no second one

#### Scenario: Request is repeated
- **WHEN** the assistant sends the same request again because it got no answer
- **THEN** no second group, traveler or trip is created

#### Scenario: Not a coordinator
- **WHEN** the user is a member of a group but not its owner and the assistant tries to change the group's dates
- **THEN** nothing changes and the answer says who can

### Requirement: Assistants can manage travelers
The system SHALL let assistants of coordinators add travelers to a coordinated group, change their names, colors and emails, see who has joined, take a trip out of the group, and get the link, code and prepared message of an invitation. The system SHALL NOT send invitations itself. Emails SHALL be returned to coordinators only.

#### Scenario: Adding a traveler later
- **WHEN** an assistant adds Priya without an email to an existing coordinated group
- **THEN** Priya has a trip with the group's destination and dates that the coordinators can plan

#### Scenario: Preparing an invitation
- **WHEN** an assistant asks for Leo's invitation
- **THEN** it gets the link, code and message of a personal invitation that works once, and is told that nothing was sent

#### Scenario: Some travelers could not be added
- **WHEN** two of five travelers cannot be created
- **THEN** the answer names those two and why, and the other three exist

### Requirement: Assistants can plan coordinated trips
The system SHALL let assistants of coordinators read and change flights, stays, activities, notes, links and files of every coordinated trip with the existing tools. Each answer SHALL name the travelers of the trip. A coordinated trip SHALL NOT be chosen by default.

#### Scenario: Flight for one traveler
- **WHEN** a coordinator's assistant adds a flight to Leo's trip
- **THEN** it appears in Leo's trip only, and the answer says that it was added for Leo

#### Scenario: No trip named
- **WHEN** an assistant adds a plan without naming a trip, and the user coordinates trips and has one of their own
- **THEN** no coordinated trip is changed

#### Scenario: Trip that is not coordinated
- **WHEN** an assistant tries to change the trip of a party that has not opted in
- **THEN** the request is refused, and only shared plans of that trip can be read

### Requirement: Assistants can add plans for several travelers
The system SHALL let assistants of coordinators add one flight, stay or activity for several travelers at once, as a copy for each trip or as one shared group plan, and SHALL report who has other plans at that time.

#### Scenario: Copies
- **WHEN** an assistant adds a dinner as copies to three trips
- **THEN** each trip has its own dinner, and the answer lists the three item IDs

#### Scenario: Traveler has other plans
- **WHEN** Priya already has a plan at that time
- **THEN** the dinner is added as asked and the answer names Priya and the other plan

### Requirement: Assistants can manage shared group plans
The system SHALL let assistants create, change and delete shared group plans that the user's party or, for coordinators, the coordinators own, choose who takes part, turn a plan of a trip into a shared plan and back, and set whether a plan is private or visible to the group.

#### Scenario: Shared activity for everybody
- **WHEN** a coordinator without a trip of their own asks for a shared welcome dinner
- **THEN** one shared plan owned by the coordinators appears in every trip of the group

#### Scenario: Changing who takes part
- **WHEN** an assistant takes Leo out of the shared dinner
- **THEN** it disappears from Leo's trip only

#### Scenario: Plan of another party
- **WHEN** an assistant tries to change a shared plan owned by a party that is not coordinated
- **THEN** the request is refused with the name of that party

### Requirement: Assistants can read Logistics
The system SHALL give assistants of coordinators the same results as Logistics in the app for what is missing, travel, stays and days, with trip and item IDs, and SHALL let them correct the sorting of travel and mark a missing way as not needed.

#### Scenario: What is still missing
- **WHEN** a coordinator asks their assistant what is still missing
- **THEN** the answer lists the same gaps as Overview, with the trip to fix each in

#### Scenario: Large group
- **WHEN** the group has 50 trips
- **THEN** the answer is limited to the view, travelers or dates asked for, and says if there is more

### Requirement: Changes to access are confirmed in Trippy
The system SHALL let assistants prepare appointing a co-manager, letting coordinators manage the user's own trip, making a traveler the owner, handing over a group, and deleting a group or a traveler's trip. These SHALL take effect only after the user confirms them in the app. Removing a co-manager and ending coordination SHALL take effect at once.

#### Scenario: Making Kim the owner
- **WHEN** an assistant asks to make Kim the owner of a trip
- **THEN** nothing changes yet, and the user gets a link that opens this confirmation in Trippy

#### Scenario: Someone else opens the link
- **WHEN** another user opens that link, or it is older than one hour
- **THEN** nothing can be confirmed with it

### Requirement: MCP follows the app's permissions
The system SHALL check on every MCP request, against current data, that the user has the role the app would need, and SHALL refuse changes from read-only connections. Changes made by assistants SHALL be marked as such.

#### Scenario: Co-manager was removed
- **WHEN** a co-manager was removed and their assistant then reads or changes a coordinated trip
- **THEN** the request is refused, also if the server had loaded the trip before

#### Scenario: Co-manager's assistant
- **WHEN** a co-manager's assistant asks to delete the group
- **THEN** the request is refused as only the group owner can do this

## MODIFIED Requirements

### Requirement: Group Trip awareness and ownership enforcement in MCP tools
The system SHALL include active opted-in Group Items (tagged with group ownership and read-only status when the user cannot change them) in MCP trip detail reads. It SHALL reject MCP mutations targeting Group Items owned neither by a Party Trip that the user can edit nor by the coordinators of a group the user coordinates.

#### Scenario: AI assistant reads a trip participating in a Group Trip
- **WHEN** an authenticated MCP client invokes `trippy_get_trip_details` for a Party Trip linked to a Group Trip
- **THEN** the response includes the party's personal items plus all opted-in Group Items annotated with `isGroupItem`, `ownerPartyName`, and `canEdit` so the AI avoids double-booking over shared group plans

#### Scenario: AI assistant attempts to modify another party's Group Item
- **WHEN** an authenticated MCP client invokes an update or delete tool against a Group Item owned by a party whose trip the user cannot edit
- **THEN** the MCP server rejects the write with a clear ownership permission error

### Requirement: MCP updates leave sharing settings alone
The system SHALL limit MCP updates of an existing trip to itinerary details, and SHALL NOT change its owner, members, invite code, default invite role or group link, even if the server holds an older copy of the trip. Only the tools for groups and travelers SHALL change group links, always on current data. Trips created through MCP SHALL be joinable with their invite code.

#### Scenario: Assistant edits a trip somebody just joined
- **WHEN** an assistant updates a trip after a person joined or the code was replaced, and the server loaded the trip before that
- **THEN** the itinerary change is saved, the person stays a member and the new code stays valid
