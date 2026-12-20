# Authentication and Collaboration

## Purpose

Controls user identity via Firebase Authentication, enforces role-based access control across trips, enables joining shared trips via invite codes, and tracks modification provenance between the Trippy UI and the MCP server.

## Requirements

### Requirement: Authenticated app entry via AuthGate
The system SHALL require users to authenticate using Google Sign-In or Guest (Anonymous) Sign-In before accessing trip data, and SHALL suppress trip queries when unauthenticated.

#### Scenario: Unauthenticated user launches app
- **WHEN** an unauthenticated user opens Trippy
- **THEN** the system presents the branded Sign-In screen offering Sign in with Google and Continue as Guest without firing unauthenticated Firestore queries

#### Scenario: Guest upgrades account to Google
- **WHEN** a Guest user opens the account dialog from the top bar avatar and selects Google Sign-In
- **THEN** the system links or signs into the Google account and updates the user's profile status

#### Scenario: Permission error recovery on dashboard
- **WHEN** a permission or authentication error occurs while loading trips
- **THEN** the system displays an informative error card with Retry and Manage Account actions

### Requirement: Role-based trip access control
The system SHALL enforce three trip membership roles—Owner, Editor, and Viewer—in both the client UI and Cloud Firestore security rules.

#### Scenario: Viewer has read-only access
- **WHEN** a user with the Viewer role opens a trip
- **THEN** the system hides editing controls, add buttons, and delete options, and backend rules reject any write attempts

#### Scenario: Editor modifies trip itinerary
- **WHEN** a user with the Editor role adds, edits, or deletes activities, stays, flights, or trip itinerary details
- **THEN** the system persists the changes while preventing modifications to ownership, membership roles, invite codes, or trip deletion

#### Scenario: Owner manages trip membership and deletion
- **WHEN** a user with the Owner role updates invite settings, member roles, or deletes the trip
- **THEN** the system permits and persists those administrative changes

### Requirement: Single-code invite sharing and joining
The system SHALL generate an invite code with eight random alphanumeric characters per trip, with an owner-configurable default joining role (`editor` or `viewer`), allowing co-travelers to join the trip using the code. Codes of existing trips SHALL keep working once the Owner has opened version 1.0.1+27 or later.

#### Scenario: Co-traveler joins a trip by code
- **WHEN** an authenticated non-member submits a valid trip invite code in the Join a Trip dialog
- **THEN** the system adds the user's UID to the trip's member map with the trip's default invite role and makes the trip visible on their dashboard

#### Scenario: Code does not work
- **WHEN** a user submits a code that leads to no trip
- **THEN** the dialog says that the code does not work and suggests checking it or asking the trip owner to open Trippy and send it again

#### Scenario: Joining without a connection
- **WHEN** joining fails or gets no answer within 20 seconds
- **THEN** the dialog stops loading, asks the user to check their connection, and lets them try again

#### Scenario: Responsive visibility of trip sharing chip
- **WHEN** a trip is viewed on Web or Desktop versus a mobile viewport (< 600dp)
- **THEN** the system displays the trip sharing chip on the left next to the trip title on Web/Desktop and hides it on mobile to avoid truncating the trip title

### Requirement: Modification provenance tracking and MCP indicator
The system SHALL record `lastModifiedAt` and `lastModifiedSource` (`ui` or `mcp`) on every Trip, Stay, Flight, and Activity write, and SHALL indicate MCP-originated changes with an icon-only purple robot badge.

#### Scenario: Item modified via MCP server
- **WHEN** an activity, stay, or flight was last created or updated through the Trippy MCP server
- **THEN** the UI displays an icon-only purple robot badge with a timestamp tooltip and no text label

#### Scenario: Item modified via Trippy UI
- **WHEN** an activity, stay, or flight was last created or updated directly in the Trippy UI
- **THEN** the UI displays no modification source icon or badge

### Requirement: Trips are visible only to their participants
The system SHALL let only a trip's Owner, Editors and Viewers, and members of the Group Trip it is linked to, read the trip. Backend rules SHALL refuse every other read, including listing trips, searching them by invite code and listing invites.

#### Scenario: Signed-in user browses for trips of others
- **WHEN** a signed-in user who is not a participant requests a trip, a list of trips or a list of invites directly from the backend
- **THEN** the request is refused and no trip title, member, note or invite code is revealed

#### Scenario: Member of the linked group
- **WHEN** a member of a Group Trip opens a Party Trip linked to that group
- **THEN** the system shows it read-only

### Requirement: Replaceable trip invite code
The system SHALL let only the trip Owner replace the trip's invite code after a confirmation. The old code and links with it SHALL stop working at once, and existing members SHALL stay. Saving an older copy of the trip SHALL NOT bring the old code back.

#### Scenario: Owner replaces the code on a phone
- **WHEN** the Owner chooses `Replace this code` in the share sheet on a mobile viewport (< 600dp) and confirms
- **THEN** the sheet shows a new code that can be copied, the old code no longer lets anyone join, and no member is removed

#### Scenario: Editor or Viewer opens the share sheet
- **WHEN** an Editor or Viewer opens the share sheet
- **THEN** the option to replace the code is not offered, and backend rules refuse the change
