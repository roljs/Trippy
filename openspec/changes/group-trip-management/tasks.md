# Tasks: Group Trip Management

## 1. Model, Repository, and Security Rules Foundation

- [ ] 1.1 Add `ownerUserId` (with an `effectiveOwnerUserId` getter that falls back to `createdByUserId`) and `status` (`TripGroupStatus.active` | `dissolved`, default `active`) to `TripGroup`, and `status` to `GroupInvitePreview` in `lib/models/group_trip.dart`, with backward-compatible `fromMap` defaults. Verify with new cases in `test/models/group_trip_model_test.dart`: a legacy map without the fields round-trips as owner = creator and active. Also verify `flutter analyze` reports 0 issues.
- [ ] 1.2 Extend `TripRepository`, `MockTripRepository`, and `FirestoreTripRepository` (design D3–D6):
  - add `watchGroupsForUser` (resilient, query-provable `memberUserIds array-contains`);
  - make `initialPartyTrip` optional in `createTripGroup`;
  - add `linkTripToGroup`, sharing a helper with `joinTripGroup`; it rejects trips that already have a `groupId` and rejects dissolved groups;
  - add `updateTripGroupDetails` and `transferGroupOwnership`;
  - enforce the owner-always-member invariant in every write that recomputes `memberUserIds`, including `leaveTripGroup`.

  Verify with tests in `test/repositories/group_trip_management_repository_test.dart` (standalone create, post-hoc link, already-linked rejection, edit, transfer, the owner staying a member after the last party leaves, and a non-owner losing membership) and `flutter analyze`.
- [ ] 1.3 Implement `deleteOrDissolveTripGroup` and an idempotent `cleanupDissolvedGroupForTrip` in all three repositories (design D7):
  - **empty group:** hard delete of the group and its invite;
  - **group with parties:** dissolve, then revoke the invite;
  - **per-trip cleanup:** copy owned Group Items into the trip using the same id, purge their `party_details`, delete the Group Items, then remove the party entry and the trip's group fields;
  - **final step:** the owner deletes a dissolved group once its `partyTrips` is empty.

  Verify with repository tests covering empty delete, dissolve with three parties, a cleanup rerun after a simulated partial failure (no duplicates), a missing-group unlink, and a stale invite for a dissolved group being rejected. Also run `flutter analyze`.
- [ ] 1.4 Delegate the rules changes to the `firestore-rules-author` subagent. Never edit `firestore.rules` directly. The changes (design D8):
  - optional `ownerUserId` and `status` in `isValidTripGroup`;
  - owner-only edits of metadata, ownership, dissolve and delete;
  - non-owner members limited to their own `partyTrips` entries (plus `memberUserIds` and `updatedAt`), with the owner kept in `memberUserIds`;
  - joining rejected for dissolved groups;
  - a query-provable `trip_groups` list rule;
  - owner-only `group_invites` delete, and no invite create or update for dissolved groups;
  - `party_details` delete allowed for the item's owning party.

  Verify with `firebase deploy --only firestore:rules --dry-run --project trippy-prod-4524f --non-interactive` (0 errors). Also review the regression cases for join, leave, `updatePartyGroupSettings`, couple member sync, opt-in/out, and upgrade/downgrade, which must remain allowed.

## 2. State and Dissolved-Group Cleanup Wiring

- [ ] 2.1 Add `userGroupTripsProvider` (active groups only, sorted by `startDate` then `title`) and make `activeGroupProvider` return null for dissolved groups in `lib/state/group_trip_providers.dart`. Verify with tests in `test/state/group_trip_providers_test.dart`: a dissolved group hides the lens, and the providers list empty owned groups. Also run `flutter analyze`.
- [ ] 2.2 Add `dissolvedGroupCleanupProvider`, watched from `AppNavScaffold`. It runs `cleanupDissolvedGroupForTrip` at most once per session for each editable trip linked to a dissolved or missing group, and shows a one-time snackbar "<group> was deleted by its owner; your trip was unlinked". Viewers get no writes. Verify with a widget test in `test/views/group_dissolve_cleanup_test.dart`: the linked trip gets unlinked, owned items appear as personal items, and the snackbar is shown once. Also run `flutter analyze`.

## 3. Group Trips Tab and Group Detail UI

- [ ] 3.1 Add `My Trips` | `Group Trips` tabs to `TripDashboardScreen`, keeping the existing `My Trips` content unchanged. Build `GroupTripsTab`:
  - each card shows title, destination, dates, party count, the user's linked trip or `No trip linked`, an `Owner` badge, and the invite code with copy and share actions;
  - an empty state offers `Create Group Trip` and `Join Group Trip`.

  Verify with widget tests in `test/views/group_trips_tab_test.dart` on mobile (390px) and desktop (1200px): no overflow, an empty owned group is listed, copy shows a confirmation, and the empty state renders. Also run `flutter analyze`.
- [ ] 3.2 Build `GroupTripDetailScreen` with parties and their linked trips, the invite code, and role-based actions:
  - **owner:** `Edit details`, `Transfer ownership`, `Delete group`;
  - **members:** `Link a trip` (existing trip or `Create new trip` prefilled from the group, excluding trips already in a group), `Unlink my trip` (reusing the leave safeguards), and `Open trip`;
  - **Viewers:** view only.

  Verify with widget tests in `test/views/group_trip_detail_test.dart` covering owner versus non-owner action visibility, the link-existing and create-new flows, the transfer target list (including the no-other-party message), and the delete confirmation listing affected parties, on both mobile and desktop. Also run `flutter analyze`.
- [ ] 3.3 Update `CreateGroupTripDialog` in `lib/views/dashboard/group_trip_dialogs.dart`:
  - title, destination, and a start/end date picker are required, with end ≥ start validation;
  - `Link a trip` is optional (default `None`); choosing a trip prefills the dates;
  - after creation, navigate to the new group's detail view.

  Also add the `EditGroupDetailsDialog`, `TransferGroupOwnershipDialog`, and `DeleteGroupDialog` used by the detail screen. Verify by updating `test/views/group_trip_dashboard_test.dart` and adding dialog tests for standalone creation, date validation, and the mobile layout without overflow. Also run `flutter analyze`.

## 4. Offline and MCP Parity

- [ ] 4.1 In `OfflineSyncService`, treat a missing or dissolved group as solo: skip Group Items and `party_details`. Verify with a new case in `test/services/offline/offline_sync_service_test.dart` (dissolved group → only personal attachments are cached) and `flutter analyze lib/services/offline/`.
- [ ] 4.2 Add `FirestoreRestClient.getTripGroup`. Make `TrippyMcpService` treat a missing or dissolved group as "not in group" in `trippy_get_trip_details` and in the group ownership guards, and add an optional status to the in-memory group seeding. Verify with new cases in `test/mcp/trippy_mcp_server_test.dart` (dissolved group → no Group Items merged, and personal item writes are unaffected) and `flutter analyze lib/mcp/`.

## 5. Integration Verification

- [ ] 5.1 Run the full `flutter analyze` (must report 0 issues) and the group, offline, MCP, dashboard, and widget test suites. Confirm there are no new failures compared with the known pre-existing baseline: the legacy `thailandia_2026_trip.json` bundle tests and the pre-Iteration-#34 UI assertions noted in `group-trip-collaboration`.

## Workflow follow-up

- Follow the `GEMINI.md` post-iteration release workflow:
  - bump `pubspec.yaml` to `1.0.1+25`;
  - deploy the Firestore rules (dry-run first);
  - run `flutter build web` and deploy hosting;
  - run `flutter build appbundle --release`;
  - redeploy the MCP server to Cloud Run (because `lib/mcp/` changed).
- Archive `group-trip-collaboration` before archiving this change so the `group-trips` main spec exists, then archive `group-trip-management`.
