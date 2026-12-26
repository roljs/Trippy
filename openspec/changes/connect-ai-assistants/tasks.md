# Tasks: Connect AI Assistants Without Keys

Every task that changes code also requires `flutter analyze` without issues and `flutter test` passing. Run one `flutter test` process at a time.

## 1. Repair the Hosted Server (release at once)

- [x] 1.1 Give every HTTP request its own identity, rights and trip data; verify with a test that a request without a key after one with a key gets nothing of the first user, and with 50 mixed requests of two users at the same time
- [x] 1.2 Remove personal data from `/health` and send answers only to the connection that asked; verify with two open connections
- [x] 1.3 Remove the tools that take, create or revoke keys; verify that the tool list and all tool answers contain no key
- [x] 1.4 Keep keys and trip contents out of the server's own logs, and limit guessing of the server passcode; verify with tests and the compiled server
- [x] 1.4a Check membership and role for every tool that works on a trip, and never derive the account from an email address stored with a key; verify with tests for an outsider, a Viewer and a key with somebody else's email
- [x] 1.4b Exclude web addresses with keys from Cloud Run's request logs, and end every key that existed before 2026-12-20
- [x] 1.4c Show ended keys as ended in Settings, not as active; verify with a widget test
- [x] 1.4d Replace real trip data in samples and tests with invented data, and remove account IDs and email addresses from the server code. Result: the product owner's trip in samples and tests is removed after the release (`ux-overhaul`, group 12)
- [ ] 1.4e Give the MCP server its own service account that can only use the database and the files (`roles/storage.objectUser` on the bucket), instead of the default one with the Editor role
- [x] 1.5 Release, check the hosted server with an invalid key, no key and an existing connection, and look through past logs for signs of mixed-up users. Result: released 2026-12-20; the 30 days of request logs that are kept show no sign of a mix-up, but cannot show older requests or keys sent in a header
- [ ] 1.6 Check the hosted server with two test accounts

## 2. Prove the Way In

- [ ] 2.1 Build a small test server with sign-in and one harmless tool, and connect Claude, Claude Duet, ChatGPT, Gemini, Grok, Grok Bot, Muse, Cursor, VS Code, Claude Code and Codex with test accounts; record steps, return address and problems of each in `design.md`, including how the product owner connected Muse, and what signing up for Muse, Claude Duet and Claude asks for
- [ ] 2.2 Decide the final server address; verify that it works for sign-in and long answers

## 3. Sign-in

- [ ] 3.1 Add the metadata, registration, code, access and renewal endpoints; verify with the MCP Inspector and with tests for wrong return address, missing PKCE, reused code, reused renewal, expired access and access for another service. Built with tests for each misuse, tried with the compiled server and the real description of Claude; open: MCP Inspector and real assistants
- [x] 3.2 Add the collections and Firestore rules; verify with rules tests for the owner, another user and a guest. Result: `mcp_clients` is not needed, because the client ID itself carries what an app registered
- [ ] 3.3 Build the Allow page on the web, including sign-in and changing the account; verify on a phone and desktop, for known and unknown assistants, and that it cannot be framed. Built and tested in widget tests; open: signing in on a phone after the release, and that the hosted page cannot be framed
- [ ] 3.4 Answer calls without access with a sign-in request instead of the sample trips; verify with each assistant from 2.1. Built and tested; open: each assistant from 2.1
- [x] 3.5 Add hints and rights to the tools; verify that no tool can delete a trip, invite people or change sharing
- [ ] 3.6 Run a security review of groups 1 and 3 and fix what it finds

## 4. Keys as the Exception

- [x] 4.1 Add an end date and accept keys in a header; verify that expired and ended keys are refused at once
- [ ] 4.2 Announce the end of keys in web addresses to people who use them, and turn them off after 60 days; verify that a key in an address is refused and not logged. Built: refused from 2027-03-01; open: telling the people who use them

## 5. Guide and Directories

- [ ] 5.1 Publish `/agents.md`, `/llms.txt` and `/connect` from the draft; verify that an assistant that knows nothing about Trippy connects and plans the test trip with the message alone. Written and part of the web build; open: release, and an assistant that knows nothing about Trippy
- [x] 5.2 Keep the steps per assistant in one file on the website with a copy in the app; verify that a change shows up without an app release, and offline
- [ ] 5.3 With the product owner, prepare the applications for the ChatGPT plugin list, the Claude directory and the Grok catalog; verify against their published requirements

## 6. First Start in the App

- [x] 6.1 Build the welcome choice, the tour by hand and the resume card; verify that skipping, closing and coming back work and that the choice is not shown twice
- [ ] 6.1a Recognize installed assistants on Android, order the list, and build the suggestions with store links and the way back; verify with none, one and several installed, on Web, on an iPhone, in a country without Muse and Duet, and that nothing about installed apps leaves the device. Built and tested in widget tests; open: a real phone with none, one and several assistants
- [ ] 6.2 Build choosing and connecting an assistant with waiting, help after two minutes and continuing on a computer; verify with each assistant from 2.1 on Android and Web. Built and tested in widget tests; open: each assistant from 2.1
- [x] 6.3 Build the test trip and change steps with live arrival and outlined changes; verify with a slow assistant, an assistant that stops halfway, and going offline
- [ ] 6.4 Build connected assistants and access keys in Settings; verify that `Disconnect` stops the assistant with its next request. Built and tested; ending a connection stops it with the next request in server tests; open: the same with a real assistant
- [ ] 6.5 Have at least two people who have never used MCP go through the flow on their own phone with their own assistant; verify that they finish without help, or record and fix what stopped them
