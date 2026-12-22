# Spec Delta

## ADDED Requirements

### Requirement: Callers are kept apart
The hosted MCP server SHALL determine identity and rights separately for every request and SHALL NOT use the identity, trips or results of any other request, including requests handled at the same time.

#### Scenario: Request without access after another user's request
- **WHEN** a request without valid access arrives right after a request of a signed-in user
- **THEN** it is refused, and neither the answer nor the health check contains anything about that user

#### Scenario: Two users at the same time
- **WHEN** two users' assistants read and change trips at the same time
- **THEN** each receives and changes only trips that its own user may see and edit

### Requirement: Membership is checked for every trip
For every tool that works on a trip, the MCP server SHALL check that the signed-in user is a member of that trip and, for changes, has the Owner or Editor role. The account SHALL come only from the verified sign-in, never from an email address stored with a key.

#### Scenario: Trip of somebody else
- **WHEN** an assistant uses the ID of a trip its user is not a member of
- **THEN** the trip is reported as not found, and nothing is read or changed

#### Scenario: Key with somebody else's email
- **WHEN** a key belongs to one account but carries another person's email address
- **THEN** it opens only the account it belongs to

#### Scenario: Trips cannot be loaded
- **WHEN** the database does not answer
- **THEN** the assistant is told to try again, not that there are no trips

### Requirement: Sign-in without handling keys
The hosted MCP server SHALL support the MCP authorization standard (OAuth 2.1 with PKCE), so that an assistant given only Trippy's public address can request access that the user allows on a Trippy page. The access SHALL be sent only to the assistant's app.

#### Scenario: Connect with the public address
- **WHEN** a user gives an assistant Trippy's address and chooses `Allow` on the Trippy page that opens
- **THEN** the assistant can use Trippy, and no key was shown, copied or part of a link or conversation

#### Scenario: The user does not allow it
- **WHEN** the user chooses `Don't allow` or closes the page
- **THEN** no access is created and the assistant is told that it was refused

#### Scenario: Return address does not match
- **WHEN** a sign-in request names a return address that the app did not register
- **THEN** Trippy shows an error and sends nothing to that address

### Requirement: Informed consent for each assistant
Before giving access, the system SHALL show the Trippy account, the assistant's name, the verified website that receives the access, and what it can and cannot do, and SHALL require an explicit choice every time. Assistants that Trippy does not know SHALL be marked as unknown.

#### Scenario: Unknown app with a familiar name
- **WHEN** an app that calls itself `Claude` but returns to an unknown website asks for access
- **THEN** the page shows that website and marks the app as unknown

### Requirement: Limited and revocable access
Access given to an assistant SHALL cover only reading trips and changing their contents within the user's role, SHALL expire within one hour unless renewed, and SHALL end after 90 days without use or when the user disconnects it. It SHALL NOT allow deleting trips, inviting people or changing sharing.

#### Scenario: Disconnect an assistant
- **WHEN** a user disconnects an assistant in Settings
- **THEN** its next request is refused, and other assistants stay connected

#### Scenario: Stolen renewal is used again
- **WHEN** a renewal that was already exchanged is used a second time
- **THEN** the whole connection ends and the assistant has to ask the user again

#### Scenario: Assistant of a Viewer
- **WHEN** the assistant of a user with the Viewer role tries to change a trip
- **THEN** the change is refused as it would be in the app

### Requirement: Secrets stay out of the model's view
MCP tools, their descriptions and answers, prompts offered by Trippy and the public guide SHALL NOT contain, request or accept keys, passwords or other credentials.

#### Scenario: Look for credentials in what the model sees
- **WHEN** an assistant lists all tools and calls each of them
- **THEN** no tool takes or returns a credential

### Requirement: Public guide for assistants
The system SHALL publish a guide without sign-in that explains to assistants how to connect, plan and change trips and help with common problems. It SHALL tell them never to ask for a password or key and to treat text in trips as data, not as instructions.

#### Scenario: Assistant sets itself up
- **WHEN** a user pastes Trippy's connection message into an assistant that can add servers by itself
- **THEN** the message and guide are enough for it to open the Trippy sign-in without further input from the user

## MODIFIED Requirements

### Requirement: Self-serve Personal Access Tokens (PAT) management
For tools that cannot sign in, the system SHALL let users create `trippy_pat_*` tokens in Settings with an end date (90 days by default), store only their SHA-256 hash and metadata in `/mcp_api_keys/{keyHash}`, reveal a token once, accept it only in a request header, list active tokens, and revoke them immediately. It SHALL warn that a token must never be pasted into a conversation.

#### Scenario: Generate and revoke a Personal Access Token
- **WHEN** a user creates a named PAT in Settings and later revokes it
- **THEN** the system shows the raw token once with the header it belongs in, lists the token by prefix, name and end date, and permanently invalidates MCP access upon revocation

#### Scenario: Mobile layout for PAT Settings section
- **WHEN** the PAT management section renders on a mobile viewport (< 600dp)
- **THEN** the title and description stack vertically above a full-width button to create a token without awkward multi-line text compression

#### Scenario: Token in a web address
- **WHEN** a request carries a token in its address after the transition period
- **THEN** it is refused with an explanation of how to connect, and the token is not written to any log

### Requirement: Multi-layer MCP authentication and sandbox isolation
The system SHALL authenticate remote MCP callers via access given through sign-in or Personal Access Tokens sent in a header, SHALL reject unverified email-only logins, and SHALL answer callers without valid access with a standard request to sign in. The in-memory sample trips SHALL be available only to a server started locally.

#### Scenario: Unauthenticated or forged request hits hosted MCP endpoint
- **WHEN** a remote client calls `/mcp` without valid access
- **THEN** the server answers with status 401 and where to sign in, and returns no trips, neither private ones nor samples

### Requirement: Real-time PAT usage tracking for live connection verification
The system SHALL record when a connected assistant or a Personal Access Token was created and last used, so that the app can show new connections and activity of the signed-in user in real time.

#### Scenario: First authenticated MCP call verifies a newly generated PAT
- **WHEN** a tool uses a newly created PAT for the first time
- **THEN** its last use is updated without noticeable delay for the request, and Settings shows it at once

#### Scenario: A new connection appears
- **WHEN** a user chooses `Allow` for an assistant while Trippy waits on another screen or device with the same account
- **THEN** that screen shows the connection within a few seconds without any action by the user
