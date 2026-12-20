# Proposal: Trippy MCP Server, Modification Provenance, Self-Serve PATs, and Trip-Level Notes (Iterations #22–#24)

## Why

Travelers frequently brainstorm itineraries with conversational AI assistants (Claude, Gemini, ChatGPT, Antigravity, Cursor) and wanted those approved plans translated directly into live Trippy itineraries with secure self-serve authentication, clear provenance tracking for AI-made edits, and trip-level notes/attachments.

## What Changes

- **Iteration #22**: Built the Dart **Trippy MCP Server** (`bin/trippy_mcp_server.dart`, `lib/mcp/`) supporting stdio, Streamable HTTP (`/mcp`), SSE (`/sse`), and Cloud Run hosting with full trip/activity/stay/flight CRUD and `trippy_apply_suggested_itinerary`; added `lastModifiedAt` and `lastModifiedSource` (`ui` | `mcp`) provenance fields across all models and `firestore.rules`; added live target time badge on Day Planner drag feedback and ghost cards.
- **Iteration #23**: Simplified MCP provenance badges to an icon-only purple robot icon (hiding badges completely for UI edits); extended MCP tools to support `ticketUrl`, `links`, `addLinks`, `attachments`, and `addAttachments` across all entity types; upgraded `trippy_apply_suggested_itinerary` with smart deduplication and in-place merging; documented Web, Mobile, and Desktop MCP client configurations in `README.md` and `README_MCP.md`.
- **Iteration #24**: Built app-level **Settings Screen** with self-serve **Personal Access Token (PAT)** generation (`trippy_pat_*`, SHA-256 hashed in `/mcp_api_keys/{keyHash}`, one-time reveal with pre-configured HTTP/SSE URLs, real-time list & revoke, AI setup guides) and deployed Firestore rules for `/mcp_api_keys`; fixed Day Planner exact hourly grid line alignment and enforced minimum card height for short activities; added **trip-level Notes, Links, and Attachments** across `Trip` model, `firestore.rules`, MCP tools (`trippy_create_trip`, `trippy_update_trip`), dashboard cards, `EditTripDialog`, and active trip AppBar access.

## Capabilities

### New Capabilities
- `mcp-integration`: Multi-transport MCP server, Cloud Run deployment, self-serve PAT management, multi-layer auth gates, and deduplicated AI itinerary application.
- `onboarding-and-settings`: App-level Settings screen foundation (profile, PAT management, setup guides).

### Modified Capabilities
- `auth-and-collaboration`: Added `lastModifiedAt`/`lastModifiedSource` provenance tracking and icon-only MCP robot indicator.
- `day-planner`: Added live target time display during drag-and-drop, exact pixel hourly grid line alignment, and minimum short-activity card height.
- `trip-management`: Added trip-level notes, links, and attachments with dashboard badges and active-trip header access.
- `notes-and-attachments`: Extended Notes/Links/Attachments to Trip entities and MCP tool mutations.

## Impact

- Added `bin/trippy_mcp_server.dart`, `Dockerfile`, `lib/mcp/`, `lib/views/settings/settings_screen.dart`, `lib/views/common/modification_source_badge.dart`, `README_MCP.md`, `Step-by-Step Guide - Hosting Trippy MCP in Google Cloud.md`, and `test/mcp/trippy_mcp_server_test.dart`.
- Deployed `trippy-mcp-server` to Google Cloud Run (`us-central1`) and updated `firestore.rules` with `/mcp_api_keys/{keyHash}` and provenance validation.
- Historical source migrated from `Iterations.md` (#22–#24).
