# Design: Private Trips and Replaceable Invite Codes

## Context

There is no backend: clients write to Firestore directly and only the security rules protect data. Someone who wants to join has a code but may not read the trip.

## Decisions

### D1. A separate lookup document per code
`trip_invites/{CODE}`, with the code trimmed and upper-cased, holds exactly `inviteCode`, `tripId`, `defaultInviteRole` and `updatedAt`. It may be read by any signed-in user who knows the code and is never listed. It reveals no trip content. Group invites already work this way.

Rules compare it with the trip as it is after the commit, so it cannot point to a trip of somebody else or promise another role. `tripId` never changes, so a code in use cannot be taken over.

*Alternative:* a query on `trips` by code. Rejected: rules cannot see which value a query filters on, which is what caused the gap.

### D2. Joining is a blind write that proves the code
The joiner cannot read the trip first, so the app updates only the joiner's own `members` entry, `memberIds`, the modification stamps and `joinCode`. `joinCode` is `"{CODE}:{uid}"`: it stays on the trip, and with the user id in it, the value left by one person is no proof for the next.

Joining the linked group is a second write after the trip can be read. Using the code again repairs an interrupted join.

### D3. The owner's app publishes invites
`tripInvitePublisherProvider` publishes the invite of each trip the signed-in user owns, once per session and after a change of code or role. This also covers trips from before this change, imports and role changes. Consequence: the code of an existing trip works once its owner has opened the new version.

### D4. Replacing a code is one commit
Trip: new code, old invite deleted, new invite created. Group: the same in a transaction with `group_invites`; rules require the old invite to be gone. An old invite is deleted only if it belongs to this trip or group, as two could have had the same code.

### D5. Stale copies
`updateTrip` leaves out `inviteCode`. The MCP server uses a service account that bypasses rules, so its updates use a field mask without owner, members, code, role and group fields.

## Risks

- **Older app versions** cannot join by code. Rules, web and MCP server are released together.
- **A code claimed first**: until an invite is published, someone who already knows the code could publish it for a trip of their own. The owner then replaces the code.
- **Old short codes** stay guessable until replaced.
