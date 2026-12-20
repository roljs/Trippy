# Tasks: Trippy MCP Server, Modification Provenance, Self-Serve PATs, and Trip-Level Notes (Iterations #22–#24)

## 1. MCP Server, Provenance Tracking, and Deduplication (Iterations #22–#23)

- [x] 1.1 Build `bin/trippy_mcp_server.dart`, `lib/mcp/` (stdio, HTTP `/mcp`, SSE `/sse`, Firestore REST client, 17 tools including `trippy_apply_suggested_itinerary` deduplication and link/attachment support), and deploy via `Dockerfile` to Cloud Run; verify `test/mcp/trippy_mcp_server_test.dart`
- [x] 1.2 Add `lastModifiedAt` / `lastModifiedSource` across all models, repositories, and `firestore.rules`, render icon-only MCP robot badge, and add live target time badge during Day Planner drag; verify `test/views/iteration_22_enhancements_test.dart`

## 2. Self-Serve PATs, Timeline Alignment, and Trip-Level Notes (Iteration #24)

- [x] 2.1 Implement `SettingsScreen` with self-serve PAT creation, one-time URL reveal, real-time revocation, and `/mcp_api_keys` Firestore rules; verify `test/views/iteration_24_enhancements_test.dart`
- [x] 2.2 Fix Day Planner exact hourly line alignment and minimum short-activity height, and add trip-level notes/links/attachments across models, UI, and MCP tools; verify `test/views/iteration_24_enhancements_test.dart`
