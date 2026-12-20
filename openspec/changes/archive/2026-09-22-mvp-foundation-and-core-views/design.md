# Design: MVP Foundation and Core Views (Phases 1–9)

## Context

Initial architectural baseline establishing Trippy's cross-platform Flutter client, state layer, repository abstraction, custom itinerary canvas geometry, and data portability contracts (see `proposal.md`).

## Goals / Non-Goals

**Goals:**
- Deliver a high-density horizontal day-by-day itinerary board where multi-night stays visibly bridge check-in and check-out day centers.
- Decouple UI and Riverpod state from storage via `TripRepository` to allow drop-in replacement of `MockTripRepository` with Cloud Firestore.
- Provide lossless JSON export/import (`TripBundle` and `TripDatabaseBundle`) and an extensible `ItineraryExtractor` ingestion contract.

**Non-Goals:**
- Live multi-device Firebase Auth and Cloud Firestore rules deployment (deferred to Iterations #15+).
- AI/MCP server integration and offline attachment file caching (deferred to Iterations #22–#25).

## Decisions

- **Flutter + Riverpod**: Selected for native Android, Web, and Desktop compilation with reactive unidirectional state and custom layout control.
- **Center-to-Center Stay Bridges**: Stay headers span from `columnCenter(startIndex)` to `columnCenter(startIndex + nights)` (`columnWidth = 290dp`, `stride = 310dp`) with floating outside top night labels (`Night N`) and 6dp separation so checkout and next check-in meet cleanly above a transition day.
- **Single Configurable Invite Code**: Each trip generates a 6-8 character code mapped to a single owner-configurable `defaultInviteRole` (`editor` or `viewer`) to keep onboarding frictionless.
- **Cross-Platform File Export/Import**: Conditional imports (`file_download_web.dart` / `file_download_io.dart`, `file_upload_web.dart` / `file_upload_io.dart`) support Web Blob downloads and Desktop Downloads saving with a clipboard JSON fallback.

## Risks / Trade-offs

- [Initial flight itinerary role flags (`isNightStay`, `isMainArrival`, `isMainDeparture`) coupled flight metadata to header rendering] → Later superseded and removed from UI in Iteration #12 in favor of automatic multi-day flight bridging and Start/Finish endcap stays (Iteration #6).
- [In-memory `MockTripRepository` did not persist across reloads] → Replaced in production by `FirestoreTripRepository` with local persistence in later iterations while retaining mock repository for fast unit/widget testing.
