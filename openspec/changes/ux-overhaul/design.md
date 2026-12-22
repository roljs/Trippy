# Design: UX Overhaul

## Context

See `proposal.md` for the audit and motivation. What shapes the approach:

- **Theme exists but is bypassed.** `lib/core/theme` has a light Material 3 theme, but screens use static `AppColors` constants (873 lines), raw `Color(0x…)` values (271 lines) and hand-set font sizes (658 lines). Constants cannot change with the theme, so a dark theme needs these replaced, not just added to.
- **Large files.** `day_planner_view.dart` has 4,821 lines, `add_activity_sheet.dart` 2,675, `trip_dashboard_screen.dart` 2,137.
- **Navigation is index based.** `navTabIndexProvider` holds an integer, and about ten places call `setTab(0)`, `setTab(1)` or `setTab(5)`.
- **Tests are tied to the UI.** 25 test files find widgets by icon or tooltip and 7 by tab label. There are no golden (screenshot) tests and no CI workflow in the repository.
- **A runnable demo exists.** `test/e2e/emulator_app.dart` runs the real app against local emulators with seeded data, which gives realistic screens without touching production.

## Goals / Non-Goals

**Goals:**
- Every screen is agreed as a mockup before its code changes.
- Consistency comes from shared parts, so that a new screen is consistent by default.
- Restyling and behavior changes can be reviewed separately.

**Non-Goals:**
- Changing repositories, providers for trip data, models or services, except the few UI state providers named below.
- Generating Flutter code from the mockups. They are the reference; the code is written against Trippy's own components.
- A pixel-exact match. Tokens, layout, hierarchy, content and states must match; text rendering differs between a browser and Flutter.

## Decisions

### 1. Mockups first, with three approval gates

| Gate | What is approved | Unblocks |
| --- | --- | --- |
| **A. Direction** | One of three visual directions, each shown on the same three phone screens (Day, Flights, Trips) in light, one of them also in dark; the navigation structure | Foundations and components |
| **B. System** | Tokens for light and dark, and the component library with all states | Screen mockups |
| **C. Screens** | Every screen in the inventory below and a clickable prototype of five key flows | All app code |

The product owner approves each gate in chat or as comments on the page; the result and date are recorded in `docs/design/ux-overhaul.md`. **No file under `lib/` changes before Gate C.** If a gate decides something different from this change, the specs, this design and the tasks are updated and validated before work goes on.

*Alternative:* Approve and build screen by screen. Rejected, because the first screens would fix decisions before the difficult ones (Day timeline, Itinerary board) have been designed.

### 2. HTML mockups instead of Figma

Mockups are plain HTML and CSS under `docs/design/ux-overhaul/`, opened in any browser and also published as a private page for review on a phone. The product owner chose this on 2026-12-20.

- Writing to Figma needs a paid plan (Starter is not listed for it), and Trippy's web app could not have been imported anyway, because Flutter draws on a canvas instead of using HTML elements.
- HTML mockups are versioned with the code, respond to real window sizes, show light and dark from the same tokens, and can be clicked through.
- *Trade-off:* Nobody can drag things around in them. Changes are requested in chat or as comments on the page.
- The mockups are a reference only. They are not part of the app and no code is generated from them.

### 3. Structure of the mockups

| File in `docs/design/ux-overhaul/` | Content |
| --- | --- |
| `current/` | Screenshots of the current screens |
| `gate-a.html` | Three directions and the navigation comparison |
| `gate-b.html` | Foundations and components with all states |
| `gate-b-screens.html` | Header options, `Docs & Links`, notes and trip picture |
| `gate-c.html` | Every screen of the inventory, by area, with buttons for dark and large text |
| `prototype.html` | One phone with five guided tasks and free exploring |
| `screens*.js`, `screens.css` | The screens, shared by both, so the prototype always shows what is in the gallery |
| `components.css`, `parts.js` | Styles and markup of the components, shared by all pages from Gate B on |
| `tokens.css` | From Gate B on: the only place with color, type, spacing, radius and motion values, for light and dark |

Token names are the names used in code (`--surface-raised` becomes `surfaceRaised`), so that a mockup can be checked against the app. Phone frames are 360x760, desktop frames 1160x760, tablet frames 768x760. Mockups use an invented demo trip, never real trips, names or codes.

### 4. Screen inventory

Each is drawn for a phone. Desktop and tablet are drawn where the layout changes: Day, editing beside Day, Itinerary, Plans, Trips and Travel Wallet. Every screen can be switched to dark. The states column lists what is needed besides the normal one.

| Area | Screens | Extra states |
| --- | --- | --- |
| Shell | Bottom bar, side rail, header, trip switcher, add menu, account menu, 3-dots menu | Tablet (768), Viewer, no trip, group lens bar, long name at 360 |
| Day | Timeline, expanded header, suggestions, route directions | Today, empty day, Group Day, overlapping items, peek and combine, dragging |
| Itinerary | Full, Compact, Calendar, Map, day locations, statistics | Group overlays, expanded Group Days, one-day trip, 20+ day trip |
| Plans | Flights, Stays, Activities, filters | Empty, no match, linked items, group items, overnight |
| Editors | Activity, Flight, Stay, Trip, `Docs & Links`, fullscreen notes, location picker, directions | New, edit, unsaved changes, invalid input, saving, Viewer, group item controls, personal details |
| Trips | My Trips, Group Trips, group detail, create, join, invite, import | Empty, current/upcoming/past, dissolved group, owner and member |
| Wallet and photos | Travel Wallet, document viewer, Photo Hub, album dialog, share to trip | Empty, offline, link-only album, uploading |
| Entry | Sign-in, invite landing, no trip, welcome choice, tour by hand, connecting an assistant, Allow page, test trip and change | Invalid invite, connected, nothing arrives, plan not supported, continue on a computer, continue later |
| Settings | Settings, connected assistants, access key, offline sync | Guest user, partly cached |
| Shared | Confirmation, brief message, loading, error, offline | Destructive confirmation |

Prototype flows: plan with your AI from first start to a changed test trip; learn by hand; add a flight with a boarding pass; find tonight's hotel confirmation; plan a dinner on Day 3; join a group from an invite; switch trips and invite someone.

### 5. Four destinations with `Plans`

`Day`, `Itinerary`, `Plans` (Flights | Stays | Activities) and `Trips`. The three lists hold the same kind of content, and grouping them leaves room for readable labels.

- *Alternatives:* Keep six destinations (above the three to five that Material Design recommends for a bottom bar). Move `Trips` out of the bar entirely (cleaner in theory, but it hides joining, groups and importing). Add `Wallet` as a destination (the wallet button next to the trip name was decided recently and is kept).
- *Cost:* Flights, Stays and Activities take one more tap from another destination. The last section is remembered to soften this.
- **Chosen at Gate A over the current six tabs.** The name `Plans` was confirmed on 2026-12-20.

In code, `navTabIndexProvider` becomes an enum destination plus a `plansSectionProvider`; named methods such as `openDay(date)` replace `setTab(n)`.

### 6. Tokens as theme extensions

`ThemeData` carries the Material color scheme and text theme, and a `ThemeExtension` holds what Material has no place for: category colors, city palettes, status colors, spacing and motion. Widgets read them from the context, which is what makes the dark theme work. `AppColors` is removed at the end.

- Text: about eight styles replace 21 sizes, none below 12.
- Shape: about four radii replace 16.
- City colors move from fixed values to tones per theme. `CityColorHelper` currently imports a view file; the palette type moves to `core/theme`.
- A new font, if Gate A picks one, is bundled as an asset with a license that allows it. Loading it at runtime would fail offline.
- The map keeps its light default, as its spec requires.

*Alternative:* Keep constants and add a second set for dark. Rejected, because every widget would have to choose between them.

### 7. Shared components before screens

A small library in `lib/views/ui/`: buttons, entity card, section header, chip, status badge, sheet and panel frame, confirmation dialog, message, empty/loading/error state, form fields, segmented control, adaptive scaffold. Screens are rebuilt from these. A gallery page under `test/e2e/` shows all of them in both themes and is compared with `gate-b.html`.

The three editors share one frame (title, tabs, scroll area, fixed action bar, unsaved changes check). Attachments keep saving at once, so they do not count as unsaved changes.

Files are split where a screen is rebuilt anyway. In the Day Planner the timeline's drag, resize and overlap logic is moved unchanged.

### 8. Keeping it consistent

A test scans `lib/views` for raw colors, font sizes and radii and fails if a file has any that is not on an allowlist. The allowlist starts with all current files, shrinks with each screen, and is empty at the end. Contrast of all token pairs in both themes is a unit test.

Golden tests cover the component library only. They are created and compared on one platform, because text rendering differs between platforms. Screens are checked with widget tests and side-by-side screenshots.

### 9. Behavior changes stay small and separate

- **Timeline position:** The timeline currently scrolls once, right after the first build, and marks itself as done even if flights and stays have not loaded, which explains the empty morning in the audit. The scroll waits for the data and stops when the user scrolls.
- **Suggestions:** Each suggestion gets a level (fix or idea). Nothing new is stored.
- **Theme choice:** Stored per device in the same way as the welcome tour flag, under its own key, which `Clear File Cache` must keep. It is not synced, so no Firestore field is added.

### 10. Firestore, offline and MCP

No schema, index or security rule changes. The offline prefetch additionally includes `coverImageUrl`. No MCP tools, fields or names change here, so `Plans` is only a UI term. Sign-in for assistants and its new collections are a separate change, `connect-ai-assistants`, because its security repairs should not wait for the redesign.

### 11. One release from an integration branch

Work lands phase by phase on `ux-overhaul` and is merged from `main` regularly. Production is released once, after all screens are done, so users never see a half-changed app. This replaces the release step after every iteration in `GEMINI.md` for this change only. Urgent fixes still go to `main` and are merged over.

*Alternative:* A runtime switch between old and new UI. Rejected, because it would keep two versions of every screen.

### 12. Tide, with pictures on Trips

Decided by the product owner on 2026-12-20: the Tide direction, with Postcard's pictures on the Trips screen. The trip screens carry it in a header that folds (decision 15).

- **A small set of drawn scenes, not a picture per place:** old town, skyline, coast, mountains, desert and a neutral open road. They ship with the app as vector drawings that take their colors from the theme.
- **Choice:** A lookup from destination names to scenes, bundled with the app. Anything not in it gets the neutral scene. Nothing is stored for a drawing.
- **Own photo:** Stored in `coverImageUrl`, which the model, the Firestore rules (URL up to 2,000 characters), the MCP tools and the export already know. The file goes to `trips/{tripId}/attachments/`, where the storage rules already let members read and editors add and delete. It is not listed under `Docs & Links`.
- The photo is cut and scaled down (about 1600 pixels wide) on the device, which also drops its location data. When it is replaced or removed, the old file is deleted only if it is in this trip's folder and nothing else refers to it.
- `Trip.copyWith` cannot set `coverImageUrl` back to null today and needs a way to.
- *Effect on existing trips:* A URL set earlier by an assistant or a sample trip appears as the trip's picture. If it does not load, the drawing is shown.
- *Alternatives:* Photos from an online service (needs a key, credits, network and money, and can show the wrong place). Choosing among the drawings by hand (needs a new field).

### 13. Notes: read first, plain text underneath

Reading is far more common than writing while traveling, so the `Notes` tab opens as text, not as a field.

- **One view for all four kinds of item,** replacing the three-line boxes of flights and stays and the full-screen mode that only activities have.
- **Storage stays plain text.** Lines starting with `#` are shown as headings and with `-` or `*` as lists, and web addresses as links. Anything else is shown as written, so older notes and those from MCP need no conversion.
- **Saving:** Notes are saved on their own, as attachments already are, because losing a long text to a closed sheet is worse than losing a changed time.
- **Limit:** The Firestore rules allow 5,000 characters per note. The app does not check this today, so longer notes fail to save. The editor shows the count. Raising the limit would change the rules and is not part of this change.
- *Alternative:* A rich text editor. Rejected, because it needs a stored format that MCP clients, exports and older app versions do not understand.

### 14. Muted danger color

Bright red pulled attention away from the content. Danger is a muted brick (`#8f4640` in light, `#dfaaa2` in dark), at least 4.5:1 on all surfaces. Because it is quieter, it always comes with a word or an icon, and is used only for deleting and for problems. The current-time marker is orange-brown, to stay distinct from it.

### 15. Tide header with a picture that folds

Approved on 2026-12-20. Two options were drawn in `gate-b-screens.html` at 375x760:

| | Tide | Tide with a picture |
| --- | --- | --- |
| Height | 126 | 300 open, 126 folded |
| Hours visible on Day | About 10 | About 7 open, 10 folded |

The second was chosen on the condition that it is identical to Tide once folded, without a prominent control on the picture. So there is no icon on the picture and nothing left of it when folded.

- **Scrolling** folds it for the moment, and scrolling back to the top opens it.
- **Hiding it for good:** double-tap an empty part of the header or the picture, push the header up, or choose `Hide picture` in the 3-dots menu. The same gestures, pulling down, or `Show picture` bring it back. The choice is remembered on the device.
- **Why the menu entry:** gestures cannot be discovered by looking, and do not work with a keyboard or a screen reader.
- A single tap on the trip name still switches trips. Double taps on buttons and on the day strip do nothing extra, so single taps there are not delayed.
- *Alternatives:* An arrow on the picture (drawn first; draws attention away from the picture). A thin grab bar (quieter, but the folded header would differ from Tide or give no hint there).
- It replaces the expand arrow of the `Collapsible day header` requirement: the Wake-up and Sleep-at panels open and close with the picture. Gate C draws this. It starts folded on today's timeline during a trip, because that opens at the current time.

### 16. Category and city colors

Mineral was chosen on 2026-12-20.

The first colors were bright and unevenly strong. The new ones are built in OKLCH: within a family all category backgrounds share one lightness and one color strength and differ only in hue. Cities also differ slightly in lightness, which helps where hues look alike. All text pairs meet 4.5:1 in both themes.

- **Mineral** (chosen, in `tokens.css`): backgrounds like stone and mist; cities in plum, sage, terracotta and petrol.
- *Alternatives:* Dusk (the same idea, deeper). Mineral on white cards with color only in the icon or date (calmest, but the kind of plan is harder to see at a glance).
- With color blindness some pairs look alike in every option, including the first one. So every category keeps its icon, and every city its name.

### 17. A slim bar under the header on Day and Itinerary

Drawn for Gate C and part of what is approved there.

- **Why:** The day strip shows about seven days. Longer trips need a list, and Day also needs places for the jump to Itinerary, directions and suggestions. The 3-dots menu would hide the suggestions count.
- **Day:** the date (opens the list of days), `Today` on other days during the trip, open in Itinerary, directions with the number of stops, and suggestions with the number of things to fix.
- **Itinerary:** `Day N` with the date, and trip in numbers. The four views are a named control in the header instead of an icon menu, so changing the view takes one tap.
- *Cost:* about 48 pixels, or a little less than one hour of the timeline compared with the header approved at Gate B.
- *Alternative:* These buttons in the header next to the wallet. Rejected, because the trip name would be cut on a phone.
- On wide windows suggestions, the route and tonight's stay are a column beside the timeline, and an editor opens there instead of on top.

## Risks / Trade-offs

- [HTML mockups show things that are costly in Flutter] → Only use layouts and effects that Flutter has equivalents for; check doubtful ones before Gate C.
- [People who know the current app lose their way] → The Day, Itinerary and Trips labels stay, the welcome tour is updated, and a one-time note explains where Flights, Stays and Activities went.
- [The integration branch drifts from `main`] → Merge `main` at every task group; avoid large UI features on `main` meanwhile.
- [Drag and resize on the timeline break] → Logic is moved without changes, its tests stay as they are, and it is tried on a real Android device.
- [Updated tests hide regressions] → Tests may change how they find something, not what they expect, unless a spec delta changes the behavior.
- [Bigger text and touch targets show less at once] → Compact view and the desktop layouts are mocked with a 20+ day trip before Gate C.
- [Scope grows during mockups] → New feature ideas go to a list in `docs/design/ux-overhaul.md`, not into this change.

## Migration Plan

1. Gates A to C, no app changes.
2. Task groups 5 to 10 on the integration branch.
3. Internal test build on Google Play and a Firebase Hosting preview channel for review.
4. Merge, raise the version to `1.1.0`, deploy Web and Android.

Rollback: redeploy the previous Web release from Firebase Hosting; on Android, release the previous code with a higher build number. No data migration means old and new versions can be used side by side.
