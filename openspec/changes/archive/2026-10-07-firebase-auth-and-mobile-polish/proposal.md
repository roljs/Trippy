# Proposal: Firebase Authentication, Interactive Maps, Notes/Links, and Mobile Polish (Iterations #13–#19)

## Why

To run Trippy live on Cloud Firestore across Web and Android mobile devices, the app needed proper Firebase Authentication, strict deployed Firestore security rules, unified Notes/Links/Attachments across all entities, clickable platform map launching, and targeted mobile layout refinements.

## What Changes

- **Iteration #13**: Centered the Flight edit dialog duration graphic; added Flight Transfer toggle on Transport activities (positioned between times and Route Locations) guarding flight linking; added toggleable embedded Google Maps panel in Day Planner (later replaced by multi-stop Route Directions in Iteration #28); flagged Transport activities missing From/To in suggestions.
- **Iteration #14**: Made Light Map the default in Itinerary Map View, removed duplicate dark-map button, moved sequence numbers onto transitions between locations; ignored locationless activities in Day Planner map; fixed geocoding accuracy and routed Transport directions via Google Maps directions.
- **Iteration #15**: Implemented Firebase Authentication (Google Sign-In + Guest/Anonymous Sign-In), `AuthGate` & branded `SignInScreen`, `UserAccountButton` with sign-out and Guest-to-Google upgrade, auth-guarded `userTripsProvider`, and error recovery card with Retry / Manage Account.
- **Iteration #16**: Renamed `Day Planner` tab to `Day`; aligned Calendar stay rectangles toward the bottom without overlapping centered city labels or bottom elements; consolidated Compact View Date + Day-of-Week and moved Sleep At directly after Date; fixed mobile Flights card layout preventing vertical stacking; excluded Flights and Stays from Activities tab; hid Trip Sharing button on narrow mobile headers.
- **Iteration #17**: Simplified Calendar View day squares to show main Stay city inside a centered rectangle with secondary cities above in small muted text; fixed vertical text wrapping on transfer activities in the Activities tab via compact flight badge rendering.
- **Iteration #18**: Guaranteed vertical centering of the main city rectangle in Calendar View regardless of secondary city labels; added cross-platform clickable address/airport map icons (`MapLauncherHelper`); added `Notes`, `Links`, and `Attachments` across all `Activity`, `Stay`, and `Flight` models and editors; fixed Android system navigation bar overlap with `SafeArea`; decluttered mobile Day Planner by moving suggestion/map buttons to the top bar and adding left/right swipe day navigation.
- **Iteration #19**: Replaced Map View city rectangles with clean non-scaling circular pins and true tile zoom; added Map View itinerary statistics summary dialog (flights count, flight hours, destinations, stays); fixed Android save failures by deploying updated `firestore.rules` allowing `links` and `attachments`; replaced Day Planner full-width Add button with icon-only mobile FAB + double-tap blank timeline slot creation; simplified Add Flight / Add Stay / Add Activity FABs to icon-only on mobile.

## Capabilities

### New Capabilities
- `notes-and-attachments`: Unified Notes, Links, and Attachments across Activities, Stays, and Flights.
- `locations-and-directions`: Cross-platform clickable address/airport map launching.

### Modified Capabilities
- `auth-and-collaboration`: Added Firebase Auth (Google + Guest), `AuthGate`, `UserAccountButton`, and deployed Firestore security rules.
- `day-planner`: Renamed tab to `Day`, added mobile top-bar buttons, swipe navigation, double-tap activity creation, icon-only mobile FAB, and missing Transport From/To suggestions.
- `itinerary-views`: Upgraded Map View (light default, transition sequence numbers, non-scaling pins, stats dialog), Compact View mobile columns, and Calendar View centered main city with bottom-aligned stays.
- `activities-management`: Added Flight Transfer toggle, excluded flights/stays from Activities tab, fixed mobile transfer badge wrapping, and added Android `SafeArea` padding.
- `flights-management`: Centered editor duration visual and fixed mobile route card layout.

## Impact

- Added `lib/services/auth/auth_service.dart`, `lib/views/auth/`, `lib/views/common/{user_account_button,notes_and_attachments_section}.dart`, `lib/core/utils/map_launcher_helper.dart`, `lib/data/repositories/firestore_trip_repository.dart`, and deployed `firestore.rules` to `trippy-prod-4524f`.
- Historical sources migrated from `Iterations.md` (#13–#19) and `implementation_plan.md` (Phases 10–11).
