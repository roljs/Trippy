# Tasks: Group Trip Collaboration

## 1. Domain Models, Group Repository, and Firestore Security Rules

- [x] 1.1 Implement `TripGroup`, `GroupPartySummary`, `GroupInvitePreview`, `GroupPartyDetails`, and additive visibility/group fields on `Trip`, `Activity`, `Stay`, and `Flight` with backward-compatible JSON serialization; verify with unit tests in `test/models/group_trip_model_test.dart` and `flutter analyze`
- [x] 1.2 Extend `TripRepository`, `MockTripRepository`, and `FirestoreTripRepository` with Group Trip CRUD, `/group_invites/{code}` lookup, atomic Upgrade/Downgrade/Ownership Transfer batches, opt-in/opt-out updates, `party_details` CRUD, and leaving-group ownership checks; verify with repository unit tests in `test/repositories/group_trip_repository_test.dart`
- [x] 1.3 Author and validate `firestore.rules` (via `firestore-rules-author`) and `firestore.indexes.json` enforcing private item filtering (`isVisibleToGroup == true`), party-level Group Item ownership, constrained opt-out updates, and `party_details` privacy; verify rules compile and pass security test cases

## 2. Riverpod Lens State and Trips Dashboard Group Flows

- [x] 2.1 Implement `activeGroupProvider`, `participantLensModeProvider`, `selectedLensTripIdsProvider`, `ScopedItem<T>` merged providers (including union & expanded `[Group Day]` date ranges), and couple-member sync; verify with provider unit tests and `flutter analyze`
- [x] 2.2 Add `Create Group Trip`, `Join Group Trip` (code, link/create trip, party name/color, forward-only Shared/Private default), Group Settings modal, and `Leave Group` transfer/downgrade guard to `TripDashboardScreen`; verify with widget tests covering desktop and mobile (< 600dp) layouts

## 3. Participant Lens Bar and Multi-Participant Views

- [x] 3.1 Build responsive `ParticipantLensBar` widget (`You`, peer Peek, multi-select Combine, `All`) shown only for group-linked trips and integrate into `AppNavScaffold`; verify with widget tests on mobile (< 600dp) and desktop viewports
- [x] 3.2 Update `DayPlannerView` to render Group Items, peer overlay overlap lanes, Group Stay/Flight Wake-up/Sleep-at anchors, and `[Group Day]` expanded date headers; verify with widget tests in `test/views/group_day_planner_test.dart`
- [x] 3.3 Update `LogisticsView` (Full, Compact, Calendar, Map), `FlightsView`, `StaysView`, and `AttractionsView` for Peek/Combine overlays, stacked/shared Stay bridges, union date ranges, and `[Group Day]` visual indicators; verify with widget tests and `flutter analyze`

## 4. Item Editor Collaboration Controls and Shareable Personal Details

- [x] 4.1 Add pay-as-you-go Group Sharing controls to `AddActivitySheet`, `AddStaySheet`, and `AddFlightSheet` (visibility toggle, Upgrade/Downgrade, Transfer Ownership, participant subset/opt-out, personal linked-activity quick-add & sync notices); verify with widget tests
- [x] 4.2 Build collapsible `GroupPartyDetailsSection` with always-visible `Private` / `Shared with Group` toggle and clickable `Shared by others` peer chips opening read-only detail sheets; verify with widget tests covering both private and shared states

## 5. Offline Travel Mode, MCP Server Parity, and Integration Verification

- [x] 5.1 Extend `OfflineSyncService` and `OfflineSyncDialog` to prefetch and track active Group Items and accessible `party_details` attachments; verify with unit/widget tests in `test/services/offline/`
- [x] 5.2 Extend `TrippyMcpService` and `FirestoreRestClient` to surface active Group Items with `isGroupItem`/`ownerPartyName`/`canEdit` and enforce party-level write ownership; verify with `test/mcp/trippy_mcp_server_test.dart`
- [x] 5.3 Run full `flutter analyze` and `flutter test` suite to verify zero regressions across all existing and new tests
