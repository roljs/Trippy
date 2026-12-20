# Proposal: Group Trip Management

## Why

Group Trips (introduced by `group-trip-collaboration`) can only be found through the Party Trip linked to them. When a party leaves, unlinks, or never linked a trip, the group becomes invisible: users cannot find its invite code, see who is in it, edit it, or delete an empty group. Creating a group also forces the creator to link an existing trip up front, which blocks the common "organizer sets up the group first, plans later" flow.

## What Changes

- **Group Trips tab**: The Trips section gets two top-level tabs, `My Trips` (today's dashboard, unchanged) and `Group Trips`. The new tab lists every Group Trip the signed-in user is a member of, including empty groups the user owns. Each card shows title, destination, dates, party count, the user's linked trip (if any), an owner badge, and the invite code with copy/share actions.
- **Group detail and management view**: Tapping a group opens a detail view with its parties, linked trips, invite code, and actions. What you can do depends on your role:
  - **Group owner**: edit title, destination and dates; transfer group ownership; delete the group.
  - **Every member**: link or unlink one of their own trips, open a linked trip, leave the group.
- **Standalone group creation**: `Create Group Trip` no longer requires a Party Trip. The creator supplies title, destination and a date window, and can optionally link an existing trip. Trips can be linked later from the Group Trips tab, either an existing trip or a new trip created and linked in one step.
- **Group ownership**: A new `ownerUserId` field separates the group owner (who manages the group) from the immutable `createdByUserId`. It defaults to the creator for existing groups, and the owner can transfer it to the trip owner of any linked party.
- **Group deletion with automatic cleanup**: The owner can delete a group at any time.
  - Empty groups (no linked parties and no Group Items) are hard-deleted immediately, together with their invite.
  - Groups that still have linked parties are **dissolved**: the group is marked `status: dissolved` and its invite is revoked. Each party's client then automatically unlinks its own trip and converts the Group Items it owns back into personal items on its own trip. The last party to finish cleans up and removes the group.
  - The owner's own linked trips and owned items are cleaned up immediately.
- **Empty groups stay manageable**: The group owner always stays in `memberUserIds`, even when no party is linked, so empty groups remain visible and manageable in the Group Trips tab.
- **Security rules hardening (BREAKING for direct Firestore clients)**:
  - Group metadata edits, ownership transfer, party removal by others, and dissolve/delete become owner-only.
  - Members may still add or remove only their own party entry and update their own party settings.
  - The `trip_groups` list rule becomes query-provable for `memberUserIds array-contains uid`, mirroring the fix just applied to `trips`.

### Out of Scope

- Regenerating or customizing a group's invite code.
- Removing (kicking) another party without dissolving the whole group.
- Server-side (Cloud Functions) cleanup. Cleanup runs on each party's client (see design.md).
- New MCP tools for listing or managing groups. MCP only gains awareness of dissolved groups (see Impact).
- Changes to the queued changes `travel-wallet-and-trip-stages`, `onboarding-and-mcp-wizard`, and `group-photo-sharing`.

## Capabilities

### New Capabilities

- `group-trips`: Group Trip lifecycle and management: the Group Trips tab, standalone creation, linking and unlinking trips after creation, group editing, ownership transfer, and deletion/dissolution with automatic party cleanup. This is the same capability introduced by the in-flight `group-trip-collaboration` change. Its main spec under `openspec/specs/group-trips/` is created when that change is archived, so this change adds its requirements as ADDED deltas to that capability.

### Modified Capabilities

- None. The existing `trip-management` behavior of the `My Trips` dashboard is preserved unchanged, now hosted as the first tab of the Trips section.

## Impact

- **Web and Android UI**:
  - `lib/views/dashboard/trip_dashboard_screen.dart`: hosts the `My Trips` | `Group Trips` tabs.
  - New `lib/views/dashboard/group_trips_tab.dart` and `lib/views/dashboard/group_trip_detail_screen.dart`.
  - `lib/views/dashboard/group_trip_dialogs.dart`: optional linking in `CreateGroupTripDialog`, plus new edit, transfer-ownership, link-trip and delete flows.
  - Responsive layouts are required for viewports under 600dp.
- **Models**: `lib/models/group_trip.dart` gains `ownerUserId` and `status` (`active` | `dissolved`) on `TripGroup` and `GroupInvitePreview`. Both are backward-compatible: missing values read as owner = `createdByUserId` and status = `active`.
- **Repositories**: `TripRepository`, `FirestoreTripRepository` and `MockTripRepository` gain:
  - `watchGroupsForUser`, `updateTripGroupDetails`, `linkTripToGroup`, `transferGroupOwnership` and `deleteOrDissolveTripGroup`;
  - client-side dissolved-group cleanup (`cleanupDissolvedGroupForTrip`).
  - `createTripGroup` makes `initialPartyTrip` optional, and `leaveTripGroup` keeps the group owner in `memberUserIds`.
- **State**: `lib/state/group_trip_providers.dart` adds `userGroupTripsProvider` and a dissolved-group cleanup listener. `activeGroupProvider` treats a dissolved group as no group.
- **Firestore rules and indexes** (delegated to `firestore-rules-author`):
  - `trip_groups` rules change for `ownerUserId`, `status`, owner-only metadata/ownership/dissolve/delete, and a query-provable list rule.
  - `group_invites` delete is allowed for the group owner.
  - `isValidTripGroup` gains the two optional fields.
  - No new composite index is needed (single-field `array-contains`, sorted client-side).
- **Offline caching**: `OfflineSyncService` skips Group Items of dissolved groups.
- **MCP server**: `TrippyMcpService` treats trips linked to a dissolved group as not in a group, so it stops merging or guarding dissolved Group Items. No tool contracts change.
- **JSON bundles**: no change. Group data is not part of `TripBundle` or `TripDatabaseBundle`.
- **Dependency**: depends on `group-trip-collaboration` (implemented, not yet archived). Archive it before archiving this change so the `group-trips` main spec exists.
