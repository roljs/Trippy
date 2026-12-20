# Proposal: MVP Foundation, Core Travel Views, and JSON Portability (Phases 1–9)

## Why

Multi-destination travel planning across spreadsheets and scattered confirmation emails makes overnight transit, hotel check-in/out bridges, and shared itineraries hard to follow. Trippy was created as a cross-platform Flutter application with a visual-first itinerary board, dedicated travel leg views, single-code role sharing, and lossless JSON portability.

## What Changes

- **Project Foundation & Core Models (Phase 1)**: Established Flutter + Riverpod + Material 3 foundation and core domain models (`Trip`, `Stay`, `Flight`, `Activity`, `MemberRole`) with JSON serialization.
- **Repository & Sample Data (Phase 2)**: Defined `TripRepository` contract and `MockTripRepository` seeded with two realistic multi-day trips (*Japan Odyssey: Tokyo & Kyoto* and *Italian Dolce Vita: Rome, Florence & Amalfi*).
- **Custom Day-by-Day Itinerary Visualization (Phases 3, 7, 8, 9)**: Built horizontal day columns with center-to-center continuous stay bridges, outside floating night badges with continuous sequential night numbering, interior night dividers, symmetrical Day 1 Arrival and Final Day Departure headers, per-day location inference and customization (`Trip.dayLocations`), and enhanced desktop/touch horizontal scrolling.
- **Dedicated Travel Views & Standardized Cards (Phases 4, 8, 9)**: Implemented `StaysView`, `FlightsView`, `AttractionsView` (renamed to Activities), and `TripDashboardScreen` with standardized tap-to-edit cards, 3-dots Edit/Delete menus with confirmation dialogs, and FABs.
- **Collaboration & JSON Export/Import (Phase 5)**: Added 6-character trip invite codes with configurable default role (`editor` / `viewer`) and cross-platform single-trip (`TripBundle`) and database (`TripDatabaseBundle`) JSON export/import.

## Capabilities

### New Capabilities
- `trip-management`: Multi-trip dashboard, creation, active trip switching, and dual seeded test trips.
- `auth-and-collaboration`: Single-code trip invite sharing and Owner/Editor/Viewer role permissions.
- `itinerary-views`: Custom horizontal day-by-day itinerary board with center-to-center stay bridges and day locations.
- `activities-management`: Categorized daily activities list and add/edit bottom sheets.
- `stays-management`: Chronological accommodation cards, overnight flight stay synthesis, and deletion consistency.
- `flights-management`: Chronological flight cards, CRUD sheets, and initial itinerary role flags (later superseded in Iteration #12).
- `data-portability`: Cross-platform `TripBundle` and `TripDatabaseBundle` JSON export and import.

### Modified Capabilities
<!-- Initial baseline MVP -->

## Impact

- Established initial Flutter codebase (`lib/models/`, `lib/data/repositories/`, `lib/state/`, `lib/services/export_import/`, `lib/services/ingestion/`, `lib/views/`) and automated unit/widget test suite (`test/`).
- Historical sources migrated from `original_implementation_plan.md`, `SPEC.md`, and `implementation_plan.md` (Phases 1–9).
