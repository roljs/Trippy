# Tasks: Countries and Travel Documents

Every task also requires `flutter analyze` without issues and its tests passing. Run one `flutter test` process at a time. Groups 1 to 3 do not depend on `add-trip-coordinator`; group 4 does.

## 1. Countries

- [ ] 1.1 Country list with codes and other names for the app and MCP server; unit tests for searching and completeness
- [ ] 1.2 `dayCountries` in model, repositories, rules and JSON; tests with old trips, old files and refused values
- [ ] 1.3 Working out missing countries as pure functions; unit tests for overnight travel, last day, border days, layovers and unknown places
- [ ] 1.4 Places of a day, choosing a country, and checking existing trips once; widget tests at 360dp and wide, and as Viewer

## 2. Passports in the Account

- [ ] 2.1 Model, repository, Firestore and Storage rules for people and passports; emulator tests that nobody else can read them
- [ ] 2.2 Server access to pictures and details, checked types and removed picture data; tests for every role, a removed co-manager, a link asked from Storage, and logs
- [ ] 2.3 Preview, encrypted copies on phones, nothing kept in browsers, and no backups; tests, and check on an Android phone
- [ ] 2.4 Passports page, adding, replacing and removing; widget tests, also as guest
- [ ] 2.5 Account and trip deletion through the server, sign-out with unsent changes, and clearing offline files; tests

## 3. Docs in a Trip

- [ ] 3.1 Travel documents and entry rules: model, repository and rules; emulator tests for Owner, Editor, coordinator, traveler, Viewer, peer and stranger
- [ ] 3.2 What is complete, missing, too short or not set, as pure functions; unit tests
- [ ] 3.3 Docs tab, travelers, choosing a passport, offering it after joining, and adding documents; widget tests at 360dp and wide
- [ ] 3.4 What a country needs, by nationality and for one traveler; widget tests
- [ ] 3.5 Moving old attachments and catching new ones; tests that the old link stops working
- [ ] 3.6 Taking a passport back, leaving, and telling travelers about new access; tests
- [ ] 3.7 Daily job for passports of ended trips, with a mode that only reports; tests with moved dates and time zones

## 4. Logistics

- [ ] 4.1 Countries and Documents views, and missing documents in Overview; widget tests on phone and wide, with uncoordinated trips
- [ ] 4.2 Opening a traveler's Docs and going back; widget tests

## 5. Assistants

Each tool is tested as Owner, Editor, coordinator, traveler, Viewer, peer, stranger and read-only connection.

- [ ] 5.1 Countries of days; tests with older calls and unknown names
- [ ] 5.2 Adding, changing, removing and listing travel documents and account passports, and the file target; tests that no answer, error or log has a passport number, birth date or file address
- [ ] 5.3 Choosing passports, and what a country needs with source and confirmation; tests
- [ ] 5.4 Countries and Documents in `trippy_get_logistics`; tests that results equal the app's
- [ ] 5.5 Update `agents.md` and tool descriptions; try it with a real assistant against the emulators

## 6. Reading Passport Pictures

- [ ] 6.1 Check the current documentation, license and size of on-device text recognition, and record the choice in `design.md`
- [ ] 6.2 Reading the two lines with check digits; unit tests with specimen lines from ICAO 9303
- [ ] 6.3 Camera screen and filling in details; widget tests, and try it with a specimen on an Android phone

## 7. Finish

- [ ] 7.1 Full `flutter test`, rules tests, and `openspec validate --all --strict`
- [ ] 7.2 Try it in the app with the emulators as coordinator, traveler with two passports, Viewer and peer
- [ ] 7.3 Security review of rules, file access and MCP answers
- [ ] 7.4 Privacy policy, store declarations, access log and daily job, together with the product owner
- [ ] 7.5 Release after the product owner agrees: MCP server and rules first, then website and apps
