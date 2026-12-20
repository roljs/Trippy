# Design: Group Trip Management

## Context

See proposal.md (Why) and `specs/group-trips/spec.md` (requirements). The relevant current state, as implemented by `group-trip-collaboration`:

- **`trip_groups/{groupId}`** has these fields: `id`, `title`, `destination`, `startDate`, `endDate`, `inviteCode`, `createdByUserId` (immutable), `memberUserIds`, `partyTrips` (map tripId → `GroupPartySummary`), `createdAt`, `updatedAt`. The rule validator `isValidTripGroup` uses strict `hasOnly`/`hasAll` key checks, so adding fields requires a rules change.
- **`group_invites/{inviteCode}`** holds a public, non-PII preview. Anyone may `get` it; `list` is denied.
- **Group Items** live in `trip_groups/{groupId}/{activities|stays|flights}/{itemId}`. Each item may have a `party_details/{partyTripId}` subcollection.
- **Repository methods.** `FirestoreTripRepository.createTripGroup` *requires* `initialPartyTrip`. `leaveTripGroup` recomputes `memberUserIds` as `createdByUserId` + the remaining parties' members, and throws if the party still owns Group Items.
- **Rules today.** Any group member may update the group document (`isDocGroupMember`), and only `createdByUserId` may delete it. The `trip_groups` list rule uses `isDocGroupMember` with an `is list` guard. That is the same pattern that made the `trips` member query unprovable and caused the production flicker loop fixed in build `1.0.1+24`.
- **No backend.** There is no Cloud Functions codebase (`functions/` does not exist). Every mutation runs on the client and is gated only by security rules.
- **Trip writes are limited.** A user can only write trips where they are Owner or Editor (`canDocEditTrip`). They cannot write other users' trips.

## Goals / Non-Goals

**Goals:**
- List all of a user's groups with a single query-provable Firestore listener.
- Make "group owner" an explicit, transferable role without breaking existing groups.
- Delete groups that still have linked parties, using client-side cleanup only (no new backend).
- Tighten group update rules to owner-only metadata management while keeping the existing self-service flows (join, leave, party settings, opt-in/out) working.

**Non-Goals:**
- A server-side cleanup job, or guaranteed immediate cleanup of every party's trip.
- Kicking a single party out of a group.
- Changing invite codes.

## Decisions

### D1. Trips section hosts two tabs instead of adding a 7th bottom-nav tab
`TripDashboardScreen` (nav index 5) gets a `TabBar` or segmented header with `My Trips` (the existing body, unchanged) and `Group Trips` (a new `GroupTripsTab` widget). Tapping a group card pushes `GroupTripDetailScreen` (a full page on mobile; a full page or wide dialog on desktop ≥ 600dp).

- *Alternative:* a 7th bottom-nav destination. Rejected because 7 items overflow and crowd mobile at 390px. The user also chose the in-section tabs.

### D2. New fields `ownerUserId` and `status` on `TripGroup`
- `ownerUserId: String`. Missing means `createdByUserId`. Exposed as a `TripGroup.effectiveOwnerUserId` getter.
- `status: TripGroupStatus { active, dissolved }`. Missing means `active`.
- `GroupInvitePreview` gains `status` so a stale invite for a dissolved group is rejected even if the invite doc deletion failed.
- `createdByUserId` stays immutable for audit purposes.
- `toMap` always writes both fields. `fromMap` defaults them for legacy docs, so no data migration is needed.
- *Alternative:* make `createdByUserId` mutable. Rejected because it loses provenance and existing rules already rely on its immutability.

### D3. Membership invariant: the owner is always a member
Every write that recomputes `memberUserIds` (`joinTripGroup`, `linkTripToGroup`, `leaveTripGroup`, `transferGroupOwnership`, dissolve cleanup) computes:

`{effectiveOwnerUserId} ∪ members of all remaining parties`

This replaces today's `createdByUserId` seed. It keeps empty groups visible to their owner, and it lets a non-owner drop out of `memberUserIds` once their last party leaves.

### D4. Listing groups: `watchGroupsForUser(uid)`
- The query is `trip_groups.where('memberUserIds', arrayContains: uid)`, sorted client-side by `startDate`, then `title`.
- Dissolved groups are filtered out of the UI list, but stay in the stream so the cleanup listener (D7) can react to them.
- The rule must use a **query-provable** list condition without type guards:
  `request.auth.uid in resource.data.memberUserIds || (limit <= 1 && 'inviteCode' in resource.data)`
- This is a single-field `array-contains`, so no composite index is needed.
- Use the same resilient merge/error handling as `watchTripsForUser`: never surface a transient error that would blank the UI.

### D5. Standalone creation and post-hoc linking
- `createTripGroup({required TripGroup group, Trip? initialPartyTrip, String? partyDisplayName, String? partyColorHex, defaultVisibility})`:
  - When `initialPartyTrip` is null, write a group with `partyTrips: {}`, `memberUserIds: [uid]` and `ownerUserId: uid`, plus its invite preview.
  - Title, destination and dates come from the dialog. Default dates are taken from the linked trip if one is chosen.
- `linkTripToGroup({groupId, trip, partyDisplayName, partyColorHex, defaultVisibility})` is the member-side linking path for a known group. It shares an internal helper with `joinTripGroup`, which resolves the group by invite code and then calls the same helper.
- "Create new trip" in the link flow calls `createTrip` with the group's title, destination and dates, then `linkTripToGroup`.
- Both paths reject a trip whose `groupId` is already set, and reject a group with `status == dissolved`.

### D6. Owner-only management operations
- `updateTripGroupDetails(groupId, {title, destination, startDate, endDate})` updates the group and refreshes its invite preview.
- `transferGroupOwnership(groupId, newOwnerUserId)`:
  - The UI picks a linked party, then resolves that party trip's `ownerId` through the existing peer trip read (`getTripById`, allowed for group peers).
  - The new owner must already be in `memberUserIds`.

### D7. Delete vs. dissolve with client-side cleanup (the core trade-off)

`deleteOrDissolveTripGroup(groupId)` runs on the owner's client:

1. **Empty group** (no parties and no Group Items in any subcollection): one batch deletes the group doc and its invite doc.
2. **Group with parties**:
   1. Batch-update the group to `status: dissolved` and delete the invite doc. The rules allow `status` to flip to `dissolved` only for the owner.
   2. Run `cleanupDissolvedGroupForTrip` immediately for each linked trip the owner can edit (see below).

**`cleanupDissolvedGroupForTrip(groupId, tripId)`** runs on any client that can edit `tripId`:
- (a) For every Group Item whose `ownerTripId == tripId`: create a personal copy in `trips/{tripId}/{collection}` (the same mapping as the existing downgrade), delete that item's `party_details` docs, then delete the Group Item.
- (b) Remove the `tripId` party entry and recompute `memberUserIds` (D3).
- (c) Delete the trip's group fields.

Steps (b) and (c) run in one batch, after (a) succeeds. Each step is idempotent, so a retry after a partial failure is safe.

**Final deletion:** when an owner's client sees an owned dissolved group with `partyTrips` empty, it deletes the group doc. This happens either at the end of step 2 or later from the cleanup listener.

**Cleanup listener:** a `dissolvedGroupCleanupProvider` is watched by `AppNavScaffold`. For each trip in `userTripsProvider` with a `groupId` that the user can edit, it checks the group status. If the group is dissolved or missing, it runs the cleanup once per session per trip and shows a one-time snackbar: "<group> was deleted by its owner; your trip was unlinked".
- If the group doc is missing (already hard-deleted), only step (c) runs.
- Viewers cannot write, so their clients only hide group UI: `activeGroupProvider` returns null for dissolved groups.

Alternatives considered:
- **Cloud Function cascade on dissolve.** It is immediate and complete, but it adds the project's first backend codebase, deploy pipeline and IAM setup. Deferred; the cleanup routine is written so a function can later reuse the same logic.
- **Rules that let the group owner write other parties' trips** (clear their group fields, create downgraded items in their trips). Rejected: verifying "item came from this group" in rules requires `getAfter` on deleted documents, and it broadens cross-user write access to private trips.
- **Block deletion while parties are linked.** Simplest, but the user explicitly chose deleting at any time.

### D8. Security rules changes (authored via `firestore-rules-author` only)

**`isValidTripGroup`:** allow optional `ownerUserId` (string, 1–128) and `status` (`'active'` | `'dissolved'`). The effective owner is `ownerUserId` if present, else `createdByUserId`.

**`trip_groups` update cases:**
- **Owner:** may change `title`, `destination`, dates, `ownerUserId` (the new value must be in `memberUserIds`), `status` (active → dissolved only), `partyTrips` and `memberUserIds`.
  - The owner must remain in `memberUserIds` unless ownership changes in the same write.
- **Non-owner member:**
  - May add, change or remove only `partyTrips` keys for trips they can edit (`canEditParentTrip(key)`), plus `memberUserIds` and `updatedAt`.
  - Must not change `title`, `destination`, dates, `inviteCode`, `ownerUserId` or `status`.
  - The effective owner must remain in `memberUserIds`.
- **Joining user:** the existing "add exactly one partyTrips key" case remains, and is rejected when `status == 'dissolved'`.

**Other collections:**
- `trip_groups` **delete:** effective owner only.
- `trip_groups` **list:** query-provable (D4).
- `group_invites` **delete:** the group's effective owner.
- `group_invites` create/update: rejected when the group is dissolved.
- **Group Item delete:** keep the existing rule (a member who can edit `ownerTripId`). This also works while dissolved, because the party remains a member until it removes itself in step (b).
- **`party_details` delete:** additionally allow a member who can edit the parent item's `ownerTripId`, so the owning party can purge other parties' overlays during cleanup.

### D9. Offline and MCP parity
- **`OfflineSyncService._loadTripAndGroupBundle`:** if `getTripGroup` returns null or `status == dissolved`, skip Group Items and `party_details`. The trip is treated as solo.
- **`TrippyMcpService`:**
  - Add `FirestoreRestClient.getTripGroup(groupId)`.
  - In `_syncGroupItemsIfNeeded` and `trippy_get_trip_details`, treat a missing or dissolved group as "not in group": no Group Item merge, and no ownership guard on stale items.
  - Tool contracts are unchanged, so the MCP server needs a redeploy.
  - The in-memory test seeding path gains an optional group status.

## Risks / Trade-offs

- **[Risk] Inactive parties stay linked to a dissolved group until an Editor or Owner of that trip opens Trippy.** → Mitigation: the dissolved group is invisible and unjoinable everywhere (the UI, MCP and offline all treat it as absent). Its stale Group Items keep existing only inside the group subcollection, which nobody sees. A future Cloud Function can finish the cascade.
- **[Risk] A partial cleanup failure (e.g., network drop between item copy and delete) could duplicate an item.** → Mitigation: the personal copy reuses the Group Item's id. Copying is a `set` (idempotent), and deleting a missing doc is a no-op, so reruns converge.
- **[Risk] Tightening non-owner update rules could break existing flows:** `updatePartyGroupSettings`, couple member sync on `updateTrip`, and join. → Mitigation: the rules task includes explicit emulator or dry-run cases for each flow, and repository tests cover each mutation against the mock.
- **[Risk] The `party_details` purge needs a read of other parties' private overlays.** → Mitigation: delete only by document path, from the `partyTripIds` known in `group.partyTrips`. No read of private content is needed, and rules authorize delete, not read.
- **[Trade-off] Dissolved group docs linger until the owner's client deletes them.** They are filtered out of all UI lists, which is acceptable.

## Migration Plan

1. Ship the rules (with backward-compatible defaults for missing `ownerUserId` and `status`) together with client build `1.0.1+25`. Older clients keep working because they never write the new fields, and the rules treat missing fields as owner = creator and active.
2. Deploy order:
   1. Firestore rules (dry-run first).
   2. Web hosting.
   3. Android app bundle.
   4. MCP server (Cloud Run).
3. **Rollback:** redeploy the previous rules and hosting release. The new fields are ignored by old code, so no data rollback is needed.
