# Design: Trip Coordinator and Logistics

Mockups: `docs/design/ux-overhaul/coordinator.html`.

## Context

Access to a trip comes from `trip.members`. Firestore rules, Storage rules, the MCP server and offline caching all rely on it. A draft on the branch `travel-agent-support` has a single `groupManagerId` per trip; it does not fit co-managers and is replaced by what follows.

## Decision 1: Coordination is an ordinary trip role plus a label

Coordinators are members of the trip (Owner or Editor), so everything that respects trip roles already works. The label says why they are there.

| Where | Field | Meaning |
|---|---|---|
| `trips/{id}` | `isCoordinated: bool` | The trip's owner allows the group's coordinators to manage it |
| `trips/{id}` | `coordinatorIds: string[]` | Members who are here as coordinators. Always a subset of `memberIds` |
| `trips/{id}` | `travelers: [{id, name}]` | Whom the trip is for. At most 20 |
| `trips/{id}` | `travelerUserIds: {userId: travelerId}` | Who of them joined, with which account. A map, so that the rules can check one person |
| `trips/{id}/open_invites/{travelerId}` | `code`, `createdAt` | The invitation that is open. Coordinators and the owner read it |
| `trip_groups/{id}` | `coordinators: {userId: {name, joinedAt}}` | The owner and the co-managers. At most 10. A map for the same reason, and so that travelers see names |
| `trip_groups/{id}` | `mode: 'self' \| 'coordinated'` | Missing means `self` |
| `trip_groups/{id}/private_contacts/{tripId}` | `emails: {travelerId: email}` | Only coordinators read and write |
| `coordinator_invites/{CODE}` | `groupId`, `createdBy`, `createdAt`, `usedBy?`, title and coordinators' names | Invitation of a co-manager. One use, 14 days |
| `traveler_invites/{CODE}` | `tripId`, `travelerId?`, `role`, `createdBy`, `createdAt`, `usedBy?`, and for the preview: trip title, dates, traveler's name, coordinators' names | Invitation to a coordinated trip. One use, 30 days |

An invitation only works while whoever made it (`createdBy`) may still invite. A user signs in or continues as a guest before joining, as the invitation is not readable without an account. Joining opens the trip or group at once, without the introduction for new users.

Emails do not go on the trip or the group, because travelers can read those. They are deleted when the traveler or the group is removed, and when coordination ends.

The trip's general invite code does not work while the trip is coordinated. It lasts forever and is known to everyone on the trip, so a removed co-manager could use it to come back.

Alternative considered: giving coordinators access through the group only. Every trip rule, the Storage rules, the MCP server and the app's queries would need a second path, and Storage rules cannot make enough lookups.

## Decision 2: Co-managers add themselves to coordinated trips

A co-manager who joins, or a trip that becomes coordinated later, must reach up to 50 trips. The rules let a user add only themselves as Editor to a trip when all of this holds: the trip `isCoordinated`, it belongs to the group, and the user is in the group's `coordinators`. The app does this when a coordinator opens the group. Creating a trip adds all current coordinators at once.

Removing a co-manager takes them out of `trip_groups.coordinators` first, so that they cannot add themselves again, then of every coordinated trip in batches. It also cancels unused invitations and replaces the group's code, as they may know both. A co-manager can also step down by themselves; then the codes stay. A co-manager who is also a traveler of a trip stays on that trip. The rules let the group owner remove members who are in the trip's `coordinatorIds`, also on trips the group owner no longer owns. The app repeats unfinished removals when the group is opened.

## Decision 3: Ownership

- Trips created for travelers: `ownerId` is the group owner. The rules let a co-manager create a trip for the group owner in that group, so a removed co-manager never keeps a traveler's trip. Accepting an invitation gives the existing `defaultInviteRole` (Editor).
- Making a traveler the owner: owner and member roles change in one write; the coordinator becomes an Editor and stays in `coordinatorIds`.
- Ending coordination: only the trip's owner. It clears `isCoordinated` and removes all `coordinatorIds` from `members`, except the owner.
- Handing over a group with coordinated trips: only to a co-manager, and only by appointing them first. The trips that the group owner owns for travelers go along. The previous owner chooses whether to stay as co-manager; otherwise they leave these trips. Trips change first and the group last, so an interrupted handover can be continued.
- Account deletion: the group passes to the co-manager who joined first, before anything is deleted. Without one it is dissolved as today, and a coordinated trip passes to a traveler who joined. Trips nobody joined are deleted.
- Leaving: a traveler who leaves is shown as not joined again. Their name and plans stay.
- Only the trip's owner or a coordinator takes a coordinated trip out of a group or into another one. This ends its coordination. Otherwise an Editor could move a trip into a group of their own and give that group's coordinators access.

## Decision 4: One transaction per traveler, group first

Creating a group with 20 travelers writes the group, then each trip with its party entry and invite code in its own transaction. If one fails, the group shows the traveler with "Couldn't create this trip" and a retry. A client-made ID per traveler prevents duplicates on retry.

## Decision 5: How travel is sorted

The unit is one trip's own journey. The group's dates and countries are not used.

1. **Legs** are flights, and transport activities between two different towns or countries. Airport transfers and local rides are not legs.
2. Legs follow each other in one **chain** when there is no stay and less than 24 hours between them. A night on a plane or night train is not a stay.
3. **Getting there** is the first chain, if no stay comes before it.
4. **Going home** is the last chain, if no stay comes after it and it is not the first chain.
5. **In between** is everything else.
6. The existing marks for main arrival and main departure on flights win over 3 and 4. Choosing a section in Logistics sets `journeyPart`, which flights and transport activities both have. Choosing "getting there" takes earlier unmarked legs along, and "going home" later ones. Shared plans of the group cannot be moved, as they are sorted for each trip.
7. A single leg on the last day of the trip is the way home. The last chain is not, if it ends two or more days before the trip does and not back in the town where the journey started.
8. A layover of less than 12 hours over midnight is not a missing night.
9. A trip that starts with a stay, or has no way home, shows "No way there yet" or "No way home yet". The coordinator can mark either as not needed (`journeyNotNeeded: ['there'|'back']` on the trip).

If the first stop is in another country than most of the group's trips start in, or two or more days later, the row says "Joins in Cambodia". The same applies to "Leaves early". Until `add-travel-documents` gives days a country, the town is shown instead.

The same flight in several trips is one row: same flight number and same departure time.

## Decision 6: Opening an item

A merged row keeps the trip and item ID of every party in it. With one party it opens at once. With more, a sheet asks whose, and shows what differs, such as seats. Back returns to Logistics at the same view and scroll position.

## Decision 7: Who sees what

Logistics reads all plans of coordinated trips, and only shared plans of the others. For these it says "Shared plans only" and never reports something as missing.

## Offline and Performance

Measured with 50 trips, 150 flights and 1,500 activities: the views take 2 to 80 ms each in the app. The server answers in about 0.1 s and creates a group with 50 trips in about 1 s, with the database next to it.

Logistics listens to flights, stays and activities of up to 50 trips. Listeners start when Logistics opens and stop when it closes. Cached trips are shown offline, with a note for those not loaded yet; nothing is reported as missing for them.

## Security Rules

- Create or change `isCoordinated` and `coordinatorIds`: the trip's owner; the self-add and removal cases of Decision 2.
- Editors cannot change `ownerId`, `members`, `isCoordinated` or `coordinatorIds`.
- Group items with `ownedByCoordinators`: created, changed and deleted by coordinators; other members read them and change only their own participation and details.
- `trip_groups.coordinators`: only the group owner, and a person redeeming a co-manager invite for themselves.
- Peers in the group cannot read `private_contacts`.
- `traveler_invites`: created and canceled by coordinators and the trip's owner; read only with the exact code, never listed by others. Joining marks it used in the same commit.
- The rules allow about 1,000 evaluated expressions and 10 to 20 document reads for a request, and group updates are already split because of that. Test each new write with 50 parties and 10 coordinators.

## Decision 8: Shared plans of the coordinators

Today a group item belongs to a party's trip (`ownerTripId`). A coordinator may have no trip, and giving the item to one traveler would let that traveler change it for all. Group items therefore get a second kind of owner: `ownedByCoordinators: true` with no `ownerTripId`, shown as "Trip Coordinator".

- All coordinators can change it. Travelers see it, can add their personal details, and can opt out as with other group items.
- It does not block a party from leaving. When the group is deleted, every trip that takes part gets its own copy.
- Turning a plan of a coordinated trip into a shared plan lets the coordinator choose between that party and the coordinators as owner; the coordinators are the default.
- App versions without this feature show the item as read-only. Check this with the released version before release.

## Decision 9: MCP

The MCP server writes with its own service account, so **Firestore and Storage rules do not protect these writes**. The checks for groups, travelers and coordination are pure functions in shared Dart code, used by the app's repositories and the server, and tested against the same table of roles and actions as the rules. The server reads the group and trip again before each group write, and makes the write depend on the version it read.

| Tool | Does |
|---|---|
| `trippy_list_groups`, `trippy_get_group` | Groups, travelers with joined or invited status, coordinators, shared plans |
| `trippy_create_group` | Self-managed or coordinated, with travelers |
| `trippy_update_group` | Title, destination, dates |
| `trippy_add_travelers`, `trippy_update_traveler`, `trippy_remove_from_group` | Travelers of a coordinated group |
| `trippy_get_invitation` | Link, code and message. Making the invitation marks the traveler as invited |
| `trippy_add_to_trips` | One plan for several trips, as copies or as one shared plan |
| `trippy_set_group_sharing` | Private, visible or shared plan; its owner and who takes part |
| `trippy_get_logistics` | `view`: missing, travel, stays, days or a list as text; filter by traveler and dates |
| `trippy_set_journey_part` | Corrects the sorting of travel, or marks a way as not needed |
| `trippy_manage_access` | Removes a co-manager or ends coordination at once; prepares the rest for confirmation |

Existing tools for flights, stays, activities, links and files work on coordinated trips and shared plans by their IDs.

- **Repeats**: creating tools take an optional `requestId`. IDs of groups and trips derive from the user, `requestId` and traveler, so a repeated call finds what exists. Without it, a group with the same title, mode and dates that the user created in the last ten minutes is returned instead of a new one, and a trip with the same travelers that was added to the group in that time counts as the same.
- **Partial results**: answers list what was created and what failed, for each traveler.
- **Confirmation in Trippy**: an assistant can be misled by text in a document or web page. `trippy_manage_access` stores a request in `mcp_codes` for one hour, bound to the user and the exact change, and returns a link (`/confirm/<token>`). `POST /access-request` gives the request to the same user only, and once. The app shows what would happen from its own data, never text of the assistant, and makes the change itself, so that the rules check it again. For a co-manager, the user chooses the person in the app.
- **Same logic**: gaps, journeys and lists of Logistics are pure Dart without Flutter imports, used by the app and the server.
- `trippy_list_trips` and `trippy_get_trip_details` add `travelers` and `coordinatedByYou`. A coordinated trip is never the default.
- A title that fits several coordinated trips is an error that lists them, because trips of a group often have the same title. Without a trip, only the user's own trips are considered.
- A connection that stays open reads trips and roles again after ten seconds.
- `agents.md` gets a section on planning for a group.

## Guests

A guest can join a trip as traveler, but cannot create a coordinated group or become co-manager; both ask to sign in. Keeping a guest's trips in an account (`guest_data.dart`) also replaces the guest in `travelers`.

## Choices That Can Change

A group owner can add a traveler's trip to a self-managed group later; it becomes a coordinated group and existing trips stay as they are. Travelers can always see who the coordinators are. When a co-manager is added after they joined, the trip shows it once.

## Risks

- **The server's permission checks drift from the rules.** Both are tested with the same table of roles and actions.
- **An assistant or person edits the wrong traveler's trip.** The trip's name is shown with the traveler on every screen and in every MCP answer.
- **A coordinator sees private plans.** Travelers are told before they join or opt in, and see the coordinators under "On this trip". Texts about private plans name the coordinators on coordinated trips.
- **Many listeners in large groups.** Measure with 50 trips; if slow, load the open view only.
