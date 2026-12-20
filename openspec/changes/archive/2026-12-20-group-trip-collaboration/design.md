# Design: Group Trip Collaboration

## Context

See `proposal.md` for motivation and scope. Trippy currently models each `Trip` with `ownerId`, `inviteCode`, `defaultInviteRole`, and `members` (ideal for solos, couples, and families) backed by Cloud Firestore (`/trips/{tripId}/{stays|flights|activities}`), Riverpod providers, `OfflineSyncService`, and `TrippyMcpService`. This design introduces a 2-tier `TripGroup` layer above `Trip` while establishing clean schemas reused by `travel-wallet-and-trip-stages`, `onboarding-and-mcp-wizard`, and `group-photo-sharing`.

## Goals / Non-Goals

**Goals:**
- Keep single-trip / couple-trip UX and legacy JSON exports 100% unchanged when a Trip is not linked to a Group Trip.
- Enforce true database-level privacy for Private items and Private `party_details` in `firestore.rules` (not merely UI hiding).
- Guarantee zero merge conflicts on Group Items via strict Party-Trip ownership (`ownerTripId`) + atomic Upgrade, Downgrade, and Ownership Transfer.
- Design `/group_invites/{code}` and structured attachment references inside `party_details` so Changes #2, #3, and #4 integrate without schema migrations.

**Non-Goals:**
- Multi-editor CRDT merging on a single Group Item (explicitly avoided via single-party ownership + transfer).
- Travel Wallet UI, 3-stage automatic AppBar layout, deep-link install wizard, or photo albums (handled in Changes #2–#4).

## Decisions

### 1. Firestore Schema & Collections

```text
/trip_groups/{groupId}
  - id, title, destination, startDate, endDate
  - inviteCode, createdByUserId, createdAt, updatedAt
  - memberUserIds: List<String>          # Denormalized union of all linked Party Trip member UIDs
  - partyTrips: Map<tripId, {
      tripId, displayName, colorHex,
      memberIds: List<String>,
      defaultVisibility: 'shared' | 'private',
      joinedAt
    }>

  /activities/{itemId}                   # Upgraded Group Activities
  /stays/{itemId}                        # Upgraded Group Stays
  /flights/{itemId}                      # Upgraded Group Flights
    - All standard entity fields plus:
    - groupId, ownerTripId, ownerPartyName
    - participantTripIds: List<String>?  # null => all group parties; else explicit subset
    - excludedTripIds: List<String>      # parties that opted out
    - promotedAt, lastModifiedAt, lastModifiedSource

    /party_details/{partyTripId}         # Pay-as-you-go personal details per party
      - partyTripId, partyDisplayName
      - isSharedWithGroup: bool          # Explicit toggle; false = Private, true = Shared
      - seat, confirmationRef, notes
      - links: List<String>
      - attachments: List<String>        # Backward-compatible strings; Change #2 adds typed attachment metadata
      - updatedAt

/group_invites/{inviteCode}              # Safe preview lookup (shared with Change #3!)
  - inviteCode, groupId, title, destination, startDate, endDate
  - hostPartyName, partyCount, updatedAt
```

**Additive Fields on Existing Collections:**
- `/trips/{tripId}`: optional `groupId`, `groupPartyName`, `groupPartyColor`, `groupDefaultVisibility` (`'shared' | 'private'`), `groupMemberUserIds` (synced list of peer group UIDs to enable direct Firestore rule checks without extra `get()` hops where helpful).
- `/trips/{tripId}/{activities|stays|flights}/{itemId}`: optional `isVisibleToGroup: bool` (stamped at creation from party's `groupDefaultVisibility`; defaults to `true` for items in a `shared`-by-default party, `false` in `private`-by-default).

### 2. Firestore Security Rules & Query Pattern
- **Private Item Enforcement**: Peer group members can `list`/`get` `/trips/{peerTripId}/{subcollection}` **only if** the caller is in the same `TripGroup` (`request.auth.uid in get(/databases/$(database)/documents/trip_groups/{groupId}).data.memberUserIds`) **AND** `resource.data.isVisibleToGroup == true`. Peer clients MUST query with `.where('isVisibleToGroup', '==', true)` so Firestore validates the query securely.
- **Group Items Ownership Enforcement**:
  - `read`: Any user in `trip_groups/{groupId}.memberUserIds`.
  - `create` / `update` / `delete`: Restricted to Editors/Owners of `ownerTripId` (`canEditParentTrip(resource.data.ownerTripId)`), EXCEPT a non-owning group member is allowed a constrained `update` that ONLY adds/removes their own `partyTripId` in `excludedTripIds` (opt-out / opt-in).
- **Shareable `party_details` Enforcement**:
  - `read` / `write` / `delete`: Allowed for Editors/Owners of `partyTripId`.
  - `read` by other group members: Allowed ONLY when `resource.data.isSharedWithGroup == true` (queried via `.where('isSharedWithGroup', '==', true)`).
- **`/group_invites/{code}`**: Public `get` (no `list`) returning only non-sensitive preview fields (`title`, `destination`, dates, `hostPartyName`, `partyCount`) so Change #3's web landing preview works before sign-in.
- **Note on Rules Authoring**: Delegate `firestore.rules` modifications to the `firestore-rules-author` specialist subagent during implementation.

### 3. Upgrade, Downgrade & Linked Activity Integrity
- **Upgrade**: Atomic `WriteBatch` creates the document under `/trip_groups/{groupId}/{type}/{itemId}`, deletes the personal copy under `/trips/{ownerTripId}/{type}/{itemId}`, and preserves any personal linked activities (`stayId`/`flightId`) on the owner's Party Trip pointing to the Group Item ID (with a `linkedGroupId` hint if needed).
- **Downgrade**: Atomic `WriteBatch` moves the item back to `/trips/{ownerTripId}/{type}/{itemId}` with `isVisibleToGroup: true` (visible to peers via lens), removes the Group doc (and prompts/preserves owner's `party_details` by merging back into the item). External peers' personal activities referencing that ID gracefully unlink while keeping location text intact.
- **Sync Prompt for Peers**: When a Group Stay's check-in/out or Group Flight's departure/arrival time changes, client providers compare peer personal activities referencing that `stayId`/`flightId` and surface a 1-tap `Sync time` chip.

### 4. Riverpod State & Participant Lens Bar Architecture
- Introduce `activeGroupProvider`, `participantLensModeProvider` (`solo` | `peek` | `combine`), and `selectedLensTripIdsProvider` (`Set<String>`).
- Computed merged providers (`lensEffectiveDateRangeProvider`, `lensActivitiesProvider`, `lensStaysProvider`, `lensFlightsProvider`) return tagged view models (`ScopedItem<T>` carrying `sourceTripId`, `partyName`, `partyColor`, `isGroupItem`, `isEditable`, `isExpandedGroupDate`).
- Existing views (`DayPlannerView`, `LogisticsView`, `FlightsView`, `StaysView`, `AttractionsView`) consume `ScopedItem<T>` cleanly, minimizing widget duplication.

### 5. Offline Persistence & MCP Server Parity
- **Offline**: `OfflineSyncService.prefetchTripForOffline(tripId)` detects `trip.groupId`, warms Firestore caches for `/trip_groups/{groupId}` + opted-in subcollections + accessible `party_details`, and caches their attachments via `AttachmentCacheService`.
- **MCP**: `TrippyMcpService` merges opted-in Group Items into `trippy_get_trip_details` / list tools with `isGroupItem: true`, `ownerPartyName`, and `canEdit: bool`, and validates `ownerTripId` permissions on write tools before mutating.

## Risks / Trade-offs

- [Maintaining denormalized `memberUserIds` on `TripGroup` when a couple adds/removes a member on their Party Trip] → Update `TripGroup.memberUserIds` and `partyTrips[tripId].memberIds` inside the same Firestore batch whenever `joinTrip` or `updateMemberRole` runs on a group-linked Trip.
- [Firestore composite indexes needed for `.where('isVisibleToGroup', '==', true)` + ordering] → Declare required indexes in `firestore.indexes.json` and deploy alongside `firestore.rules`.
- [Expanded Group Days can widen a participant's timeline if a group spans weeks] → Keep expanded dates visually muted/dashed with `[Group Day]` cues and default Day Planner's initial focus to the user's own personal trip dates (or today if in-trip).
