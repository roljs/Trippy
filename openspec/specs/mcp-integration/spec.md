# MCP Server Integration

## Purpose

Exposes Trippy trips and itinerary operations to conversational AI clients (Claude, Gemini, ChatGPT, Antigravity, Cursor, and mobile/web MCP apps) via a secured Model Context Protocol server with self-serve Personal Access Tokens.

## Requirements

### Requirement: Multi-transport JSON-RPC 2.0 MCP server
The system SHALL provide a Model Context Protocol server supporting standard I/O (local CLI/IDEs), Streamable HTTP (`POST /mcp`), Server-Sent Events (`GET /sse`), and health checks (`GET /health`), deployable to Google Cloud Run.

#### Scenario: Connect AI client over Streamable HTTP or SSE
- **WHEN** an AI client connects to `/mcp` or `/sse` with valid authentication credentials
- **THEN** the server responds to JSON-RPC 2.0 tool discovery and tool invocation requests against the user's live Firestore trips

### Requirement: Self-serve Personal Access Tokens (PAT) management
The system SHALL allow authenticated users in Settings to generate cryptographically secure `trippy_pat_*` tokens (storing only SHA-256 hashes and metadata in `/mcp_api_keys/{keyHash}`), reveal the token and pre-configured HTTP/SSE endpoint URLs once upon creation, list active tokens in real time, and revoke tokens immediately.

#### Scenario: Generate and revoke a Personal Access Token
- **WHEN** a user creates a named PAT in Settings and later revokes it
- **THEN** the system shows the raw token and copyable MCP URLs once at creation, lists the token by prefix and description, and permanently invalidates MCP access upon revocation

#### Scenario: Mobile layout for PAT Settings section
- **WHEN** the PAT management section renders on a mobile viewport (< 600dp)
- **THEN** the title and description stack vertically above a full-width Generate Token button without awkward multi-line text compression

### Requirement: Multi-layer MCP authentication and sandbox isolation
The system SHALL authenticate remote MCP callers via Personal Access Tokens, pre-shared API keys, or verified Firebase ID tokens, strictly rejecting unverified email-only logins on public HTTP endpoints and quarantining unauthenticated sessions in an isolated in-memory sample sandbox.

#### Scenario: Unauthenticated or forged request hits hosted MCP endpoint
- **WHEN** a remote client calls `/mcp` without a valid PAT, API key, or verified Firebase ID token
- **THEN** the server blocks access to private Cloud Firestore trips and restricts the session to the isolated sample sandbox

### Requirement: Full itinerary CRUD and link/attachment MCP tools
The system SHALL expose MCP tools for reading and mutating trips, day locations, activities, stays, flights, links, and attachments, stamping every MCP write with `lastModifiedSource: "mcp"` and `lastModifiedAt`, and supporting both full replacement and incremental appending (`addLinks`, `addAttachments`) across raw URLs, `Label|URL` strings, and structured objects.

#### Scenario: AI assistant adds a reference link and updates an activity
- **WHEN** an authenticated MCP client invokes `trippy_update_activity` or `trippy_add_link` with a friendly label and URL
- **THEN** the system persists the change in Cloud Firestore, preserves existing links when appending, and stamps `lastModifiedSource: "mcp"`

### Requirement: Smart deduplicated itinerary application via MCP
The system SHALL provide `trippy_apply_suggested_itinerary` to translate an approved single-day or multi-day AI itinerary into activities, stays, and flights, matching existing records by ID, normalized title, substring containment, or time/location overlap to update them in place without duplicating entries or clobbering existing links and notes.

#### Scenario: Apply revised AI itinerary for a day with existing activities
- **WHEN** an MCP client invokes `trippy_apply_suggested_itinerary` containing an updated activity that matches an existing activity on that date
- **THEN** the system merges notes, links, attachments, and updated fields into the existing record in place and reports separate created and updated counts

### Requirement: Group Trip awareness and ownership enforcement in MCP tools
The system SHALL include active opted-in Group Items (tagged with group ownership and read-only status when owned by another party) in MCP trip detail reads and SHALL reject MCP mutations targeting Group Items not owned by the authenticated user's Party Trip.

#### Scenario: AI assistant reads a trip participating in a Group Trip
- **WHEN** an authenticated MCP client invokes `trippy_get_trip_details` for a Party Trip linked to a Group Trip
- **THEN** the response includes the party's personal items plus all opted-in Group Items annotated with `isGroupItem`, `ownerPartyName`, and `canEdit` so the AI avoids double-booking over shared group plans

#### Scenario: AI assistant attempts to modify another party's Group Item
- **WHEN** an authenticated MCP client invokes an update or delete tool against a Group Item owned by a different party
- **THEN** the MCP server rejects the write with a clear ownership permission error

### Requirement: Real-time PAT usage tracking for live connection verification
The system SHALL record a `lastUsedAt` timestamp on `/mcp_api_keys/{keyHash}` whenever the Trippy MCP Server authenticates a request with a Personal Access Token so client onboarding wizards can verify live assistant connectivity in real time.

#### Scenario: First authenticated MCP call verifies a newly generated PAT
- **WHEN** a user's AI assistant invokes an MCP tool (such as `trippy_list_trips`) using a newly generated PAT from the Setup Wizard
- **THEN** the MCP server updates `lastUsedAt` on that token's `/mcp_api_keys/{keyHash}` document without adding perceptible request latency, enabling the Trippy client to confirm connectivity immediately

### Requirement: MCP updates leave sharing settings alone
The system SHALL limit MCP updates of an existing trip to itinerary details, and SHALL NOT change its owner, members, invite code, default invite role or group link, even if the server holds an older copy of the trip. Trips created through MCP SHALL be joinable with their invite code.

#### Scenario: Assistant edits a trip somebody just joined
- **WHEN** an assistant updates a trip after a person joined or the code was replaced, and the server loaded the trip before that
- **THEN** the itinerary change is saved, the person stays a member and the new code stays valid
