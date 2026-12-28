# Tasks: Protect Trips in a Group

## 1. Rules and Data

- [x] 1.1 Emulator tests that show both gaps, then rules that refuse them; keep every allowed case passing
- [x] 1.2 Summaries: model, repositories, group page and other parties' plans; unit and widget tests, also offline and when a summary is missing
- [x] 1.3 `updateTrip` without members; tests that a stale copy brings nobody back
- [x] 1.4 Keeping a guest's trips moves `ownerUserId` of groups; test
- [x] 1.5 MCP server writes the summary; test
- [x] 1.6 Data step for summaries and codes, with a mode that only reports; test against the emulator

## 2. Finish

- [x] 2.1 `flutter analyze`, full `flutter test`, rules tests, and `openspec validate --all --strict`
- [x] 2.2 Try a group with two parties in the app with the emulators
- [ ] 2.3 Release after the product owner agrees, in the order of the proposal
