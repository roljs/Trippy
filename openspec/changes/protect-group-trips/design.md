# Design: Protect Trips in a Group

## Decision 1: A summary instead of the trip

Rules cannot hide single fields of a document. The group already has an entry for each party, `partyTrips.{tripId}`, that its members read and only Editors of that trip change. It gets what other parties need: `tripTitle`, `tripStartDate`, `tripEndDate` and `tripOwnerId`. The app updates it right after saving the trip, from the trip as it then is. This needs no new collection, rules or listeners.

`allow get` on trips loses its case for group members. The rules of stays, flights and activities look up the trip themselves and do not change.

Alternatives considered: a collection of summaries, which would do the same with more reads. Moving only the invite code away. Every private field added to a trip later would then need the same care, and links of files on the trip would stay readable.

## Decision 2: Who is on a trip

- Editors cannot add anyone to `memberIds` who is not in `members`, or take out anyone who is. They may write it in another order or complete it, as older apps do.
- `updateTrip` no longer sends who is on the trip, its code or its group. The mock repository does the same. Joining, leaving and handing over have their own writes.

## Risks

- **An older app changes a trip without telling the group.** The group shows the earlier title or dates until a newer app or an assistant saves the trip.
- **A Viewer who leaves a trip** cannot change its group entry. It is corrected with the next change by an Editor. They can no longer read the trip.
