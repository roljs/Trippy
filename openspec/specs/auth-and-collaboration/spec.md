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
The system SHALL generate a 6-to-8 character alphanumeric invite code per trip with an owner-configurable default joining role (`editor` or `viewer`), allowing co-travelers to join the trip using the code.

#### Scenario: Co-traveler joins a trip by code
- **WHEN** an authenticated non-member submits a valid trip invite code in the Join a Trip dialog
- **THEN** the system adds the user's UID to the trip's member map with the trip's default invite role and makes the trip visible on their dashboard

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
