# Tasks: Trip Coordinator and Logistics

Every task also requires `flutter analyze` without issues and its tests passing. Run one `flutter test` process at a time. Draft code on the branch is changed to match, not kept as it is.

## 1. Data and Rules

- [x] 1.1 Replace the draft `groupManagerId` with `isCoordinated`, `coordinatorIds` and `travelers` on trips, and `mode` and `coordinatorIds` on groups; test reading old documents and JSON files without them
- [x] 1.2 Repositories (Firestore and mock): create coordinated trips, invite status, private emails, self-add of co-managers, removal, handover, opt-in and opt-out; test each, and retry without duplicates
- [x] 1.3 Firestore rules for Decisions 1 to 3; emulator tests for owner, co-manager, traveler, peer and stranger, with refused cases for each new write
- [ ] 1.4 Shared plans owned by the coordinators: model, repositories, rules, and deleting a group; tests, and check how the released app shows them
  - Done except for the check with the released app, which needs a build of it against the emulators
- [x] 1.5 Permission checks as pure functions with one table of roles and actions, used to test the app, the rules and the MCP server
- [x] 1.6 Account deletion passes the group to a co-manager, or trips to joined travelers; guests, and keeping a guest's trips; tests
- [x] 1.7 Personal invitations: create, preview, join once, cancel, expire; rules tests for two people at the same moment, a forwarded code, and the general code
- [x] 1.8 Rules tests with 50 parties and 10 coordinators, and for moving a coordinated trip to another group

## 2. Creating, Inviting and Joining

- [x] 2.1 Question on who plans, travelers step and pasted list; widget tests at 360dp and wide, and that the self-managed flow is unchanged
- [x] 2.2 Group page of the coordinator with status per traveler, add, invite and menu; widget tests for coordinator, co-manager and traveler
- [x] 2.3 Prepared email, link and code; test the text and that emails are never on shared documents
- [x] 2.4 Accepting a prepared trip, leaving it, removing a person, and "On this trip"; widget tests
- [x] 2.5 Opt-in when joining and in the group, ending it, and making a traveler the owner; widget tests

- [x] 2.6 Ask the coordinator of a new group whether they travel too, with a new or an existing trip, in the app and for assistants; widget, MCP and rules tests

## 3. Co-managers

- [x] 3.1 Invite, accept, remove and hand over the group; widget and rules tests, including an expired and a used invitation

## 4. Whose Trip Is Open

- [x] 4.1 Header, lens bar, trip switcher, My Trips section and default trip; widget tests

## 5. Logistics

- [x] 5.1 Journey logic of Decision 5 and gaps as pure Dart without Flutter imports; unit tests for joining later, leaving early, connections, overnight travel, long stopover, one way, trains, corrections and time zones
- [x] 5.2 Overview, Travel, Stays and Days, on phone and wide; widget tests with loading, offline, uncoordinated and finished trips
- [x] 5.3 Asking whose trip, opening the item, and going back to the same place; widget tests
- [x] 5.4 Add to several trips as copies or one shared plan, and lists as text; unit and widget tests
- [x] 5.5 Measure Logistics with 50 trips

## 6. MCP

Each tool is tested as owner, co-manager, traveler, Viewer, stranger, removed co-manager and read-only connection.

- [x] 6.1 Travelers and coordination in existing answers, default trip, and existing tools on coordinated trips and shared plans; tests, including that no older client breaks
- [x] 6.2 Listing, reading, creating and changing groups, and travelers; tests for repeated requests, partial failure and current data
- [x] 6.3 Invitations, adding to several trips, and shared plans; tests
- [x] 6.4 Logistics and correcting the sorting; tests that results equal the app's for the same trips, and size with 50 trips
- [x] 6.5 Changes to access with confirmation in the app; tests for another user, an old link and a role lost in between
- [ ] 6.6 Update `agents.md` and tool descriptions; plan a coordinated group from start to finish with a real assistant against the emulators
  - Texts are done, and `test/rules/server_groups_check.dart` plans a group from start to finish without an assistant

## 7. Finish

- [x] 7.1 Full `flutter test`, rules tests, and `openspec validate --all --strict`
- [x] 7.2 Try the whole flow in the app with the emulators as coordinator, co-manager and traveler
- [ ] 7.3 Release after the product owner agrees, together with `protect-group-trips` and in its order: MCP server, website and apps, then rules
