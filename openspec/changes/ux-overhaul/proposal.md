# Proposal: UX Overhaul

## Why

Trippy grew feature by feature over 30+ iterations, and each screen picked its own colors, sizes, buttons and dialogs. The result works but is hard to learn and looks assembled rather than designed. A redesign that starts in code would repeat the problem, so this change agrees the whole UI as HTML mockups first and only then changes the app.

What an audit of the running app (375x812 and 1280x800) and of `lib/views` found:

| Finding | Evidence |
| --- | --- |
| No shared visual scale | 21 font sizes from 7.5 to 26 and 16 corner radii set by hand; 271 raw color values in 28 files; the theme's text styles are used in 1 file |
| The same action looks different | The add button is lavender on Day and Flights, blue on Itinerary and Trips, purple on Stays, green on Activities; three primary button styles are in use |
| Crowded navigation | 6 bottom destinations, one of which (Trips) sits a level above the others; the same bottom bar is stretched across a 1280px window |
| Small, faint text | 39% of the explicit font sizes are below 12 (down to 7.5); the muted text color has a contrast of 2.56:1 on white, where 4.5:1 is the accessibility minimum |
| Hidden or unlabeled actions | Itinerary view modes, trip card actions and the day header arrow are icons without text on a phone |
| Poor use of space | On a phone, the Itinerary board starts with almost half of the screen empty; on desktop, a stay card spans the full window with its two dates at opposite edges |
| Weak first glance | The Day tab opened at 6 AM on an empty timeline although the only item, a flight, was at 7:50 PM |
| Misleading states | Activities says `No matching activities found` when the trip simply has none yet |
| Brand mismatch | The app icon is teal (`#1B6074`), the app itself royal blue (`#2563EB`) |
| No dark theme, little screen reader support | No dark theme exists; 2 explicit semantic labels in all views |

## What Changes

**Design first (no app code changes until the mockups are approved)**
- Create HTML mockups, kept in the repository, with the current screens, visual directions, a component library and every screen on phone and desktop, in light and dark.
- Three approval gates by the product owner: visual direction and navigation, components, and complete screens with a clickable prototype. Implementation is blocked until the third.
- Decisions made in the mockups that differ from this change are written back into its specs before any code.

**One design system**
- One set of colors, text styles, spacing, corner radii and motion, used by every screen, in a light and a dark theme.
- One look for each kind of element: buttons, cards, chips, sheets, dialogs, form fields, and empty, loading, offline and error states.
- Readable text sizes and contrast, large enough touch targets, screen reader labels and support for enlarged text.

**Clearer structure**
- Four main destinations instead of six: `Day`, `Itinerary`, `Plans` (Flights, Stays and Activities) and `Trips`. A side rail replaces the bottom bar on wide windows.
- One add button with one look and one menu wherever something can be added to the trip.
- A header that switches trips directly, keeping the Travel Wallet button next to the trip name.

**Improved screens**
- Day opens at what matters now; suggestions put real problems before optional ideas.
- Itinerary view modes are labeled on phones and the board starts at the first day.
- Day has a strip of days instead of arrows and a dropdown.
- The activity editor asks for the essentials first, and all forms use one field style with the label inside.
- Notes get their own tab for comfortable reading and a full-screen editor, on trips, flights, stays and activities alike. Today flights and stays only have a three-line box.
- `Docs & Links` puts pinned documents first and labels every way to add something.
- The Trips tab separates current, upcoming and past trips, gives each a drawing that fits its destination or a photo of your own, and moves rare and destructive actions out of the way.
- Settings offers a theme choice.
- The first start offers two flows: plan a trip with your AI assistant, or a short tour by hand. The screens are drawn here; behavior, sign-in and security are in the change `connect-ai-assistants`.

**Out of scope**
- New travel features, and changes to what data trips hold or who may see and edit them. A trip's own photo uses the field `coverImageUrl`, which trips already have but the app never showed.
- Firestore schema, security rules, MCP tool contracts and the JSON export format. None of them change, so there are **no breaking changes**.
- A new name or logo, translations, and native iOS design.
- Changing how third-party Google Maps content looks.

## Capabilities

### New Capabilities
- `design-system`: The consistency, theming, accessibility and feedback rules that every screen follows.
- `app-navigation`: Main destinations, how they adapt to window size, the trip header and the shared add action.

### Modified Capabilities
- `day-planner`: Day strip, where the timeline opens, a current-time marker, and suggestions ordered by importance.
- `itinerary-views`: Labeled view modes, the board's starting position, and the add button no longer being exclusive to this tab.
- `activities-management`: The activity editor opens with the essentials.
- `trip-management`: Trips grouped by time, destination pictures and own photos, trip notes on their own tab, and simplified trip card actions.
- `notes-and-attachments`: Notes that are comfortable to read and write, and a clearer `Docs & Links` tab.
- `onboarding-and-settings`: Theme choice in Settings.

## Impact

- **Web and Android mobile**: Every screen changes in appearance. Desktop shares the same UI. Existing mobile rules (< 600dp layouts, safe areas, 12dp dialog inset, icon-only add button) stay.
- **Firestore and Storage rules**: Not affected. `coverImageUrl` is already allowed, and photos are stored like other trip files.
- **Offline caching**: A trip's own photo is saved along with its documents. Any new font ships inside the app so that it works offline.
- **MCP server**: Not affected by this change; see `connect-ai-assistants`. A `coverImageUrl` set by an assistant now becomes visible.
- **Code**: `lib/core/theme`, all of `lib/views` (47 files with styling, the largest 4,821 lines), and the city colors in `lib/core/utils/city_color_helper.dart`. Many widget tests look for labels, icons or tab positions and need updating along with the screens.
- **Tools**: Mockups are plain HTML; no design tool, connector or paid plan is needed. See `design.md`.
- **Release**: Ships as one release after all screens are done, not per iteration as `GEMINI.md` normally asks.
