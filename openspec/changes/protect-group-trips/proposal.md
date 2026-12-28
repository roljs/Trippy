# Proposal: Protect Trips in a Group

## Why

Tests against the released rules in the emulator showed two gaps:

1. **Every member of a group can read the whole trip document of every other party**, including its invite code and the links of files kept on the trip. With the code they can join that trip as Editor and read its private plans.
2. **An Editor of a trip can give anyone read access** by changing `memberIds`, because the rules compare only `members`.

Coordinated trips and passports would make both much worse, so this comes first and can be released alone.

## What Changes

- Members of a group read a summary of the other trips, no longer the trip itself. Shared plans stay visible as before.
- Only the Owner changes who is on a trip. Editors can still link and unlink a trip.
- Saving an older copy of a trip no longer brings back people who left.
- Keeping a guest's trips in an account also moves the groups the guest owns.
- Invite codes of trips that are in a group are replaced once, because others may have seen them.

## Out of Scope

- Removing a person from a trip in the app; it comes with `add-trip-coordinator`.
- Links of files on shared plans. Whoever can see a shared plan can open its files, as today.

## Impact

- **Web, Android, iOS**: the group page and plans of other parties read the summary. Nobody loses a plan they could see.
- **Security rules**: **breaking for older apps.** An older Android app no longer shows titles and dates of the other parties' trips until it is updated. Release order: server, website and apps, filling in existing groups, rules, then replacing codes. Codes come last, because until the rules are released others could read the new ones too.
- **Firestore**: four optional fields in the group's entry for each trip. `tool/protect_group_trips.dart` fills them for existing groups, and later replaces the codes. It only reports unless told to write, and runs only when the product owner agrees.
- **MCP server**: keeps the summary up to date when it changes a trip.
- **Offline**: summaries are cached like the group. **JSON export and import**: no change.
