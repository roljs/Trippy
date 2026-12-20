# Proposal: Mobile Day Planner Ergonomics, Prompted Day Locations, and Welcome Tour (Iterations #26–#27)

## Why

Real-world Android usage exposed touch-scrolling conflicts with timeline drag/resize handles, narrow-screen overlaps on short activities and Settings/Trips cards, excessive vertical header space in Day Planner, and a need for a lightweight, optional onboarding tour for first-time users.

## What Changes

- **Iteration #26**:
  - Set Day Planner minimum visual card size to 30 minutes with dynamic overlap lane splitting so 15-minute adjacent activities never occlude one another.
  - Repositioned Trip Sharing chip on the left next to the trip title (web/desktop only, hidden on mobile) and grouped Notes, Offline, and Settings right next to Account.
  - Stopped silently auto-adding new activity cities to `dayLocations`; instead prompt the user on save when an activity occurs in a new city, allowing acceptance or rejection.
  - Added mobile long-press arming gestures (with haptic feedback) on Day Planner drag handles and bottom resize edges so normal touch drags smoothly scroll the timeline.
  - Stacked PAT section title/description vertically above a full-width Generate Token button on mobile Settings screens.
  - Made the Day Planner header collapsible into a single-line compact mode (hiding Wake-up and Sleep-at) via header tap/double-tap.
  - Converted Trips tab `+` into a bottom-right FAB and prevented trip card icon overflows on narrow screens.
  - Optimized Edit Activity dialog on mobile with a single-line Category dropdown and an open-in-Day-Planner navigation button.
- **Iteration #27**:
  - Made Day Planner compact header mode the default, adding a subtle zero-height down arrow directly beneath the date to signal expandability.
  - Built a non-intrusive, skippable 5-step interactive Welcome Tour surfaced via a dismissible Day Planner banner for first-time users, persisted upon skip/completion, and re-visitable anytime from Settings.

## Capabilities

### Modified Capabilities
- `day-planner`: Enforced 30-min minimum visual card size with overlap lanes, mobile long-press arming for drag/resize, and default-compact collapsible header with zero-height expand arrow.
- `activities-management`: Added prompted city confirmation on save, mobile single-line category dropdown, and Day Planner jump icon.
- `trip-management`: Moved Trip creation `+` to bottom-right FAB and fixed mobile trip card icon wrapping.
- `auth-and-collaboration`: Positioned web-only sharing chip left next to trip title.
- `mcp-integration`: Stacked PAT title/description above Generate Token button on mobile Settings.
- `onboarding-and-settings`: Added persistent 5-step Welcome Tour dialog, dismissible Day Planner banner, and Settings relaunch card.

## Impact

- Added `lib/views/common/welcome_tour_dialog.dart`, `welcomeTourCompletedProvider` in `lib/state/trip_providers.dart`, and updated `day_planner_view.dart`, `add_activity_sheet.dart`, `app_nav_scaffold.dart`, `trip_dashboard_screen.dart`, and `settings_screen.dart`.
- Historical source migrated from `Iterations.md` (#26–#27).
