# Tasks: MVP Foundation and Core Views (Phases 1–9)

## 1. Foundation, Models, and Repository (Phases 1–2)

- [x] 1.1 Configure Flutter project, Material 3 theme, and Riverpod providers; verify `flutter analyze` passes
- [x] 1.2 Implement `Trip`, `Stay`, `Flight`, `Activity`, and `MemberRole` models with JSON serialization and verify unit tests in `test/models/trip_model_test.dart`
- [x] 1.3 Implement `TripRepository` interface and `MockTripRepository` with dual seeded trips (Japan Odyssey & Italian Dolce Vita) and verify `test/repositories/mock_trip_repository_test.dart`

## 2. Itinerary Visualization and Travel Views (Phases 3–4, 7–9)

- [x] 2.1 Implement `LogisticsView` horizontal canvas with center-to-center stay spanning, continuous outside top night labels, Arrival/Departure threshold headers, and per-day `dayLocations` inference; verify widget tests
- [x] 2.2 Implement `StaysView`, `FlightsView`, `AttractionsView` (Activities), and `TripDashboardScreen` with standardized tap-to-edit cards, 3-dots menus, delete confirmations, and FABs; verify `test/views/card_standardization_and_delete_test.dart`
- [x] 2.3 Fix flight-backed overnight stay deletion consistency and enforce flight role mutual exclusivity; verify `test/views/flights_management_test.dart`

## 3. Collaboration and JSON Data Portability (Phases 5–6)

- [x] 3.1 Implement invite code generation, Join Trip dialog, Share modal, and Viewer/Editor/Owner guards
- [x] 3.2 Implement `TripExportService` (`TripBundle` and `TripDatabaseBundle`) with Web/IO download and import helpers; verify `test/services/export_import_test.dart`
