# Tasks: UX Overhaul

Groups 1 to 4 produce mockups only. **No file under `lib/` may change before task 4.6 is done.**

Every task in groups 5 to 11 also requires `flutter analyze` without issues and `flutter test` passing. Run one `flutter test` process at a time.

## 1. Mockup Setup and Current State

- [x] 1.1 Create `docs/design/ux-overhaul/` for the HTML mockups; verify that a page opens from disk and as a private published page
- [x] 1.2 Create `docs/design/ux-overhaul.md` with links to the mockups, the gate log and a list for ideas that are out of scope; verify that the links open
- [ ] 1.3 Extend the demo data in `test/e2e/emulator_app.dart` with a full trip (20+ days, several cities, overlapping items, a group with two parties, a Viewer) and document how to start the emulators including auth; verify by starting it from the written steps
- [ ] 1.4 Save screenshots of all current screens (phone and desktop) in `docs/design/ux-overhaul/current/`; verify against the screen inventory that none is missing. Open: old Compact, Calendar, Map, groups, photos, sign-in and Settings screens; can still be taken from the released version

## 2. Gate A: Direction and Navigation

- [x] 2.1 Draw three clearly different visual directions (color, type, shape, density) on Day, Flights and Trips at 375x812 in light, plus Day in dark; one starts from the teal of the app icon, one refines the current blue; verify that all use the same demo content
- [x] 2.2 Draw the four-destination structure and the current six tabs with the same direction on phone, and the side rail on desktop; verify that both show how to reach a stay from Day
- [x] 2.3 **Gate A:** Product owner picks the direction, the navigation and the name for `Plans`; verify that the decision is in the gate log
- [x] 2.4 Update proposal, specs, design and tasks with whatever Gate A decided differently; verify with `openspec validate ux-overhaul --strict`

## 3. Gate B: Foundations and Components

- [x] 3.1 Define the tokens in `tokens.css` for color (light and dark), type, spacing, radius and motion, including category, city and status colors; verify that every text and background pair meets 4.5:1 (3:1 for large text and icons)
- [x] 3.2 Build the components from design decision 7 with all states (default, pressed, focused, disabled, loading, error) in both themes; verify that `gate-b.html` contains no values outside `tokens.css`
- [x] 3.3 Draw the flight, stay and activity cards from one shared card with normal, linked, group, overnight and long-text content; verify at 360dp and with text at 200%
- [x] 3.4 Draw the destination scenes as large and small versions in both themes; verify that each can be recognized at the small size and that no text sits on them
- [x] 3.5 Apply the feedback on the components (field style, danger color, day strip) and draw `Docs & Links`, notes, the trip picture and the collapsing picture header in `gate-b-screens.html`; verify in both themes, at 360 wide and with text at 200%
- [x] 3.6 Rework the picture header so that it equals the plain header when folded and has no icon; verify by comparing both headers and trying scroll, double tap, push, pull and menu
- [x] 3.7 **Gate B:** Product owner approves foundations and components; verify that the approval is in the gate log

## 4. Gate C: Screens and Prototype

- [x] 4.1 Draw shell, Day and Itinerary for phone and desktop with the states from the inventory; verify each against the `app-navigation`, `day-planner` and `itinerary-views` scenarios
- [x] 4.2 Draw Plans and all editors with their states; verify against the `activities-management` and `design-system` scenarios and the existing flight and stay specs
- [x] 4.3 Draw Trips, groups, Travel Wallet, photos, entry screens and Settings; verify against the `trip-management` and `onboarding-and-settings` scenarios and the existing specs of those areas
- [x] 4.4 Draw the dark version of every main screen and one editor; verify that city and category colors can still be told apart
- [x] 4.4a Draw the first start with the assistant flow and the tour by hand, and add both to the prototype; verify by clicking through, at 360 wide, in dark and with text at 200%
- [ ] 4.5 Link the prototype flows and have at least two people who do not know the design try them on a phone; verify that findings and what was changed are in `docs/design/ux-overhaul.md`
- [x] 4.6 **Gate C:** Product owner approves all screens; update this change with decisions made since Gate A, and verify with `openspec validate ux-overhaul --strict`

## 5. Theme Foundations in Code

- [x] 5.1 Create the integration branch and implement light and dark tokens as theme and theme extension, bundling the font if one was chosen; verify with a unit test that checks the contrast of all token pairs
- [x] 5.2 Move city and category colors into the theme and remove the view import from `CityColorHelper`; verify that the existing city color tests pass and each palette has a light and a dark tone
- [x] 5.3 Add the test that finds raw colors, font sizes and radii in `lib/views`, with an allowlist of current files; verify that it fails when a raw value is added to a file that is not listed. Result: there is no allowlist, because no raw values are left

## 6. Shared Components in Code

- [x] 6.1 Build buttons, chips, badges, section headers, segmented control and form fields; verify with widget tests for touch target size, screen reader name and focus, and golden tests in both themes. Result: pictures come from `test/e2e/gallery.dart` instead of golden tests, which differ between computers
- [x] 6.2 Build the sheet and panel frame with fixed action bar and unsaved changes check, and the confirmation dialog; verify with widget tests at 375 and 1280 wide, with the keyboard open, and that attachments saved at once do not trigger the check
- [x] 6.3 Build the entity card and the message, empty, loading and error states; verify with widget tests at 360 wide with text at 200%
- [x] 6.4 Add the component gallery under `test/e2e/`; verify side by side with `gate-b.html`

## 7. Navigation Shell

- [x] 7.1 Replace the tab index with named destinations and a Plans section, and all `setTab(n)` calls with named methods; verify that links between Day, Itinerary, editors and groups still lead to the same place
- [ ] 7.2 Build the adaptive scaffold with bottom bar, side rail, content width and back behavior; verify with widget tests at 360, 599, 600 and 1280 wide, that state survives resizing, and back on an Android device. Built and tested in widget tests; open: back on an Android device
- [x] 7.3 Build the header with trip switcher, wallet button, role and menus; verify that the existing wallet, Photo Hub and Participant Lens Bar tests pass and nothing overflows at 360 wide
- [x] 7.4 Build the shared add button and menu; verify preselection on every screen, and that Viewers and users peeking at another party do not see it

## 8. Day and Itinerary

- [x] 8.1 Split the Day Planner file without changing behavior; verify that its existing tests pass unchanged. Result: tests changed how they find things, not what they expect
- [ ] 8.2 Restyle timeline, header with day strip, anchors, group overlays and route directions; verify against the approved frames, and drag, resize and swipe on an Android device. Built and tested in widget tests; open: drag, resize and swipe on an Android device
- [x] 8.3 Open the timeline at what matters after data has loaded, and add the current-time marker and today action; verify with widget tests for late-loading flights, an empty day, and no movement after the user scrolled
- [x] 8.4 Separate suggestions into fixes and ideas; verify order and the count on the bulb with widget tests
- [x] 8.5 Restyle the four Itinerary views with the labeled view mode control and the starting day; verify at 375 and 1280 wide, with a 20+ day trip and with group overlays

## 9. Plans and Editors

- [x] 9.1 Rebuild the Flights, Stays and Activities lists on the shared card, with separate states for no items and no matches; verify against the approved frames and that existing card, copy and delete tests keep their expectations
- [x] 9.2 Move the flight, stay, trip and activity editors onto the shared frame, with the essentials of the activity editor open first; verify saving, validation, linking, group controls and personal details with the existing tests
- [ ] 9.3 Restyle `Docs & Links`, the location picker and directions; verify upload, failed upload, paste, pin and pick on Web and Android, and that a Viewer sees no add or change actions. Built; open: upload and paste on Web and Android with real files
- [x] 9.4 Build the `Notes` tab and full-screen editor for trips, flights, stays and activities, saving only the notes; verify with tests for older plain text, headings, lists, links, the 5,000 character limit, a new item, and other edits staying unsaved

## 10. Remaining Screens

- [x] 10.1 Build the destination scenes and the lookup from destination to scene; verify with unit tests for known, unknown, empty and combined destinations
- [ ] 10.2 Add choosing, placing, replacing and removing an own trip photo, and include it in the offline prefetch; verify that location data is gone from the uploaded file, that the old file is deleted, that a photo that does not load falls back to the drawing, and with the storage rules tests for Owner, Editor, Viewer and outsider. Built; editor, offline prefetch and storage rules are tested; open: that the old file is deleted, with the emulator
- [x] 10.3 Rebuild My Trips with time groups, pictures and the new card actions; verify grouping around midnight and on the first and last day, and the menu for each role
- [x] 10.4 Restyle Group Trips, group detail and all group dialogs; verify that the existing group tests keep their expectations
- [ ] 10.5 Restyle Travel Wallet, document viewer, Photo Hub and share to trip; verify online and offline. Built and tested in widget tests; open: trying it online and offline on a device
- [ ] 10.6 Restyle sign-in, invite landing, and no-trip view, and add the note about the new navigation. The first start and assistant screens are built in `connect-ai-assistants`, group 6; verify the invite flow with `?user=none&seed=invite`. Built and tested; open: the invite flow in the emulator
- [x] 10.7 Regroup Settings and add the theme choice; verify that it survives a restart, works offline and is kept by `Clear File Cache`

## 11. Overall Checks and Release

- [x] 11.1 Remove `AppColors` and the allowlist; verify that the test for raw values passes with an empty allowlist
- [ ] 11.2 Compare every screen with its approved frame on phone and desktop in both themes; verify that differences are fixed or accepted by the product owner in `docs/design/ux-overhaul.md`
- [ ] 11.3 Go through the main flows with TalkBack, with keyboard only on Web, with text at 200%, and with reduced motion; verify against the `design-system` scenarios
- [ ] 11.4 Try a long trip on a mid-range Android device in a profile build; verify that scrolling the timeline and board is at least as smooth as in the current release
- [ ] 11.5 Product owner reviews a Hosting preview channel and an internal Google Play test build; verify that the approval is in the gate log

## 12. After the Production Release

- [ ] 12.1 Remove the product owner's real trip from the repository and the app: sample files, tests, guides, links to personal attachments, booking codes, account IDs and email addresses, replaced with an invented trip; verify that the deployed `main.dart.js` and all tracked files contain none of them
- [ ] 12.2 Invalidate the attachment links that were public, keeping the documents in the app; verify that the old links no longer open
- [ ] 12.3 Ask the product owner whether the Git history is rewritten as well

## Workflow follow-up

- After approval, merge the integration branch, set the version to `1.1.0` with the next build number, and follow the release steps in `GEMINI.md` once.
- Sync the specs and archive the change, then run `openspec validate --all --strict --archived`.
