# Proposal: Private Trips and Replaceable Invite Codes

## Why

To let people join by code, the security rules allowed any signed-in user, guests included, to read a trip through a query limited to one result. Repeating that query paged through every trip in the database, with its title, dates, members, notes and invite code. A found code could then be used to join the trip. Codes also had only four random characters and could not be replaced once they leaked.

This change was written up together with its release (1.0.1+27), because the gap was live.

## What Changes

- **Trips are private (BREAKING for direct Firestore clients)**: only a trip's members, and members of its linked group, can read it. Browsing trips or searching them by invite code is refused.
- **Invite lookup**: a new `trip_invites/{CODE}` collection says which trip a code leads to. It can be read by code, never listed, and only the trip owner writes it.
- **Proof of the code (BREAKING)**: the write that joins a trip must contain the code. App versions before 1.0.1+27 can no longer join trips by code.
- **Replaceable codes**: the owner of a trip or a group can replace its invite code. The old code and its links stop working; nobody is removed.
- **Longer codes**: new codes have eight random characters instead of four.
- **Clear errors in Join a Trip** instead of loading forever.
- **Older copies cannot undo a replaced code**: neither the app nor the MCP server writes the invite code when it saves other trip changes. The MCP server also no longer writes membership or group fields on updates.
- **Imports**: importing a trip that belongs to somebody else creates a copy with its own code.
- **Group members in no party**: a member can no longer add such a person to their own party and then remove them from the group.

### Out of Scope

- Attachments in Firebase Storage (change `private-attachments`).
- Expiring codes, or codes with a limited number of uses.
- Replacing existing short codes automatically. Owners decide, as it breaks links they already sent.

## Capabilities

### Modified Capabilities

- `auth-and-collaboration`: who can read a trip, how joining works, replacing codes.
- `group-trips`: replacing a group's code.
- `data-portability`: the code of an imported copy.
- `mcp-integration`: which trip fields the server may change.

## Impact

- **Firestore rules**: `trips`, `trip_groups`, `group_invites`, new `trip_invites`. Must be released together with the app.
- **Web and Android**: joining, sharing, group pages, import.
- **MCP server**: writes the invite of trips it creates; partial trip updates. No change to tool contracts.
- **Offline**: unchanged. Joining and replacing codes need a connection.
- **JSON bundles**: unchanged.
