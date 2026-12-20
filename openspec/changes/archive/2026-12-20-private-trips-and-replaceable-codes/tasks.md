# Tasks: Private Trips and Replaceable Invite Codes

## 1. Security rules (by the `firestore-rules-author` specialist)

- [x] 1.1 Restrict reading `trips`, add `trip_invites`, require the code when joining, allow owners to replace a group's code, protect members who are in no party. Verified with `test/rules/group_trip_rules.test.mjs`: 79 of 79 in the Firestore emulator.

## 2. App

- [x] 2.1 Join, publish, replace and delete invites in the repositories; longer codes. Verified with `flutter analyze` and `test/views/invite_codes_test.dart`.
- [x] 2.2 `Replace this code` in the trip share sheet and on group pages for owners; clear errors in Join a Trip. Verified with widget tests at phone size, and replacing a trip's code in the running app against emulators.
- [x] 2.3 Own code for imported copies; stale copies cannot restore a code. Verified with flows in `test/e2e/emulator_app.dart`.

## 3. MCP server

- [x] 3.1 Publish the invite of created trips; update only the fields the tools edit. Verified against the emulator's REST API with the same request format.

## 4. Verification and release

- [x] 4.1 `flutter analyze` without issues, `flutter test` 445 of 445, 21 of 21 multi-user flows with the final rules.
- [x] 4.2 Release 1.0.1+27: rules, web, MCP server, Android bundle built. Checked: web version and files, live rules identical to the repository, signed-out reads refused, MCP server online.
