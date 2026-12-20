# Proposal: Directions Suite, Home Moniker, Multi-Location Activities, Collapsible Activity Editor, and Mobile UI Polish (Iterations #28–#34)

## Why

Travelers needed seamless Google Maps routing both between individual activities and across an entire day's stops, a universal day-filtered location picker across Stays/Activities/Airports/Transport/Home, multi-location support for complex sightseeing stops, faster saves, collapsible editing sections with fullscreen notes, and polished mobile layouts across every tab and dialog.

## What Changes

- **Iteration #28**: Added per-activity Directions button and `ActivityDirectionsDialog`; **removed** the embedded Day Planner map panel and repurposed the Map header button to open a reorderable multi-stop `DayRouteDirectionsDialog` (up to 10 stops from Wake-up through day stops to Sleep-at, resolving flight airports, inline editable locations with floppy-disk save icon); added configurable `Home` location in Settings (default trip Start/Finish, displayed as `Home` moniker and expanded for maps/directions); preserved Day Planner scroll offset across header collapse/expand; replaced Transport stay icon with universal `...` `LocationSelectionDialog` across all location fields.
- **Iteration #29**: Suppressed consecutive duplicate locations during `DayRouteDirectionsDialog` preselection (resuming on distinct locations, up to 10); hid Settings Save Home Location button whenever no unsaved edits exist.
- **Iteration #30**: Added `Airports` tab to `LocationSelectionDialog` for day flights; standardized flight-backed Wake-up/Sleep-at display titles to `Flight: <Airline> <FlightNumber>`; inverted `ActivityDirectionsDialog` prefill (`To` = current activity, `From` = previous non-transport activity), added 1-tap Swap button, and removed quick-select chips.
- **Iteration #31**: Added multi-location support (`locations` list) for `Attraction` and `Other` activities (expanded across Day Route and Location Picker); displayed `Multiple Locations` indicator in Day view; routed Transport Directions through intermediate `ActivityDirectionsDialog` prefilled with From/To; added consistent `...` Location Picker icons to Directions dialog; added Day Planner-style day filter at the top of `LocationSelectionDialog` filtering all tabs and listing multi-location rows as `1/N`; parallelized activity save writes to fix save latency.
- **Iteration #32**: Rendered as many individual locations as fit vertically on Day Planner activity cards (falling back to `Multiple Locations` only when 1 line fits); removed redundant From activity popup menu in `ActivityDirectionsDialog`; added 4th `Transport` tab (From/To rows) in `LocationSelectionDialog`; included Transport stops in `DayRouteDirectionsDialog` chronological sequence.
- **Iteration #33**: Kept Transport stops hidden and unselected by default in `DayRouteDirectionsDialog` behind a show/hide toggle; optimized `DayRouteDirectionsDialog` mobile layout into two lines (controls on line 1, full-width title and location on line 2); shortened submit buttons to `Directions`, removed prefix icons and legacy To-activity menu in `ActivityDirectionsDialog`; rendered icon-only tabs without trailing chevrons on mobile `LocationSelectionDialog`; standardized all mobile dialogs to 12dp horizontal inset full-width.
- **Iteration #34**: Streamlined Logistics mobile header (removed static `ITINERARY` text and chevrons, day picker left of 4 right-aligned mode icons); consolidated shared trip header into a 3-dots menu (`Trip Details & Notes` and `Offline Travel Mode`) and removed redundant Settings icon; replaced Stay badge in Activities tab with compact icon-only badge; moved Trips card actions to a dedicated bottom row and fixed Edit/Import dialog mobile insets and title wrapping; structured `AddActivitySheet` into 6 collapsible sections with a fullscreen Notes & Tips toggle; removed Done checkboxes from Activities cards; added live dynamic app version in Settings via `package_info_plus`; consolidated Trips top bar Import & Join into a 3-dots menu; made Flights Terminal/Gate/Seat/Booking Ref badges copyable with friendly links; fixed Stays unlinking (`clearStayId` + Firestore `FieldValue.delete()`) and friendly links.

## Capabilities

### Modified Capabilities
- `locations-and-directions`: Added Home location & moniker resolution, universal day-filtered 4-tab `LocationSelectionDialog`, inverted/swappable `ActivityDirectionsDialog`, and reorderable multi-stop `DayRouteDirectionsDialog` with consecutive dedup and Transport toggle.
- `day-planner`: Removed embedded map panel in favor of Day Route button, preserved scroll offset on header toggle, standardized `Flight: <Airline> <FlightNumber>` anchors, and added adaptive multi-location card lines.
- `activities-management`: Added multi-location Attraction/Other support, 6 collapsible editor sections, fullscreen Notes & Tips editor, parallelized save writes, icon-only Stay badges, and removed Done checkboxes.
- `itinerary-views`: Streamlined mobile Logistics header (removed static title & chevrons, right-aligned 4 view icons).
- `trip-management`: Consolidated header menus into 3-dots menus, moved trip card actions to a dedicated bottom row, and standardized mobile dialog widths.
- `flights-management`: Added click-to-copy Terminal/Gate/Seat/Booking Ref badges and friendly clickable links.
- `stays-management`: Fixed Firestore stay unlinking (`FieldValue.delete()`) and friendly clickable links.
- `onboarding-and-settings`: Added Home location card with dynamic Save visibility and live `package_info_plus` App Version card.

## Impact

- Added `lib/core/utils/home_location_helper.dart`, `lib/views/common/{activity_directions_dialog,location_selection_dialog}.dart`, `lib/views/day_planner/widgets/day_route_directions_dialog.dart`, `package_info_plus: ^10.2.2`, and test suites `test/views/iteration_{28..34}_features_test.dart`.
- Historical source migrated from `Iterations.md` (#28–#34).
