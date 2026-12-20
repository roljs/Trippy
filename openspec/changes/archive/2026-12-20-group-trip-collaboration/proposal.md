# Proposal: Group Trip Collaboration

## Why

Friends traveling together often have separate flights, different hotels, and independent daytime plans—while still sharing key moments like a group Airbnb, shared flights, or group dinners. Today Trippy only supports single-trip sharing (ideal for a solo traveler, couple, or family sharing one identical itinerary), leaving no clean way for multiple parties to coordinate a joint trip without overwriting each other's plans or losing personal privacy.

## What Changes

- **2-Tier Group & Party Trip Model**: Introduce `TripGroup` as a lightweight unifying container that links multiple independent Party Trips (`Trip`, each remaining solo or shared among a couple/family via existing invite codes).
- **Group Invite Codes & Preview Foundation**: Support creating and joining a Group Trip via a unique Group Invite Code backed by a lightweight `/group_invites/{code}` lookup record (also paving the way for Change #3's deep-link onboarding).
- **Per-Party Forward-Only Privacy Defaults**: On joining a group, each party chooses **Shared by default** (recommended default) or **Private by default**. Changing the default later applies only to future items; every Activity, Stay, and Flight can be individually toggled Private or Visible to Group.
- **Participant Lens Bar (Solo, Peek & Combine)**: Add a compact, horizontally scrollable Participant Lens Bar below the AppBar (shown only for trips in a Group Trip) enabling 1-tap switching to view any peer's visible plan (read-only) or multi-selecting 2+ participants / `All` to overlay plans across Day Planner, Itinerary (Full/Compact/Calendar/Map), Flights, Stays, and Activities.
- **Group Items (Upgrade, Downgrade & Ownership Transfer)**: Allow upgrading any Activity, Stay, or Flight into a shared Group Item that auto-appears in participants' views with real-time updates. Ownership stays at the **Party Trip** level (preserving co-editor access for couples/families), with Transfer Ownership and Downgrade to My Trip actions to prevent merge conflicts.
- **Opt-In / Opt-Out & Personal Linked Activities**: Group Items default to all parties (or an owner-chosen subset), and non-owners can opt out or opt back in. Upgrading a Stay or Flight keeps linked check-in/out and airport transfer activities personal, offering quick-add and time-change sync prompts for peers.
- **Pay-as-You-Go Shareable Personal Details**: Provide a collapsible personal details section on Group Items (seat, confirmation ref, notes, links, attachments—structured for forward compatibility with Change #2's Travel Wallet) with an always-visible `Private` / `Shared with Group` toggle and clickable peer chips showing who shared details.
- **Expanded Group Dates, Leaving Guard, Offline & MCP Parity**: Automatically expand personal views with `[Group Day]` visual indicators when Group Items fall outside a party's trip dates (and union dates in Combined views); require Transfer/Downgrade when leaving a group with owned Group Items; include Group Items in Offline Travel Sync and MCP read tools.
- **Out of Scope**: First-class Travel Wallet UI and automatic 3-stage trip lifecycle (deferred to `travel-wallet-and-trip-stages`), deep-link install onboarding & MCP wizard (deferred to `onboarding-and-mcp-wizard`), and external photo album integration (deferred to `group-photo-sharing`).

## Capabilities

### New Capabilities
- `group-trips`: 2-tier Group Trip lifecycle, Party Trip linking, forward-only privacy policies, Participant Lens Bar (Solo/Peek/Combine), Group Item upgrade/downgrade/ownership transfer, opt-in/opt-out, shareable personal details, and leaving-group safeguards.

### Modified Capabilities
- `day-planner`: Renders active Group Items, peer overlays in Peek/Combine modes, Group Stay Wake-up/Sleep-at anchors, and visually distinct `[Group Day]` expanded dates.
- `itinerary-views`: Renders multi-participant Peek/Combine overlays, stacked/shared Stay bridges, union date ranges, and `[Group Day]` expanded day indicators across Full, Compact, Calendar, and Map views.
- `offline-support`: Prefetches active Group Items and shared peer personal detail attachments during Offline Travel Sync.
- `mcp-integration`: Includes active Group Items in MCP trip reads with read-only enforcement for items owned by other parties.

## Impact

- **Platforms**: Web, Android mobile (`< 600dp` responsive Lens Bar, sheets, and 12dp inset dialogs), and Desktop.
- **Firestore Schema & Rules (Non-Breaking Additive)**: Adds `/trip_groups/{groupId}` (with `activities`, `stays`, `flights`, and `party_details` subcollections), `/group_invites/{code}`, optional `groupId`/`groupPartyName`/`groupPartyColor`/`groupDefaultVisibility` on `Trip`, and optional `isVisibleToGroup` on `Activity`/`Stay`/`Flight`. Requires updating and deploying `firestore.rules` and composite indexes.
- **JSON Portability**: Backward-compatible additive optional fields on `Trip` and item models; legacy `TripBundle` exports continue to import seamlessly.
- **Offline & MCP**: Updates `OfflineSyncService` (`lib/services/offline/`) and `TrippyMcpService` (`lib/mcp/`) for Group Item visibility and read-only enforcement.
