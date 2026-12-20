# Proposal: Day Planner, Multi-View Itinerary Suite, and Linked Logistics (Iterations #1–#12)

## Why

After the MVP, users needed a focused single-day planning workspace with intelligent scheduling checks, richer multi-day visualizations (Compact table, Interactive Map, Monthly Calendar), bidirectional linking between stays/flights and ground activities, and cleaner flight rendering that eliminated manual role toggles.

## What Changes

- **Iteration #1**: Fixed activity creation date defaulting to Day 1; added `Hotel & Stay` activity category with stay linking; added auto-create options for stay check-in/check-out and flight airport transfers; added Activities grouping (by day/category) and date-range filtering; introduced city-based stay color coding across Full and Compact views.
- **Iteration #2**: Added Itinerary **Map View** showing chronological city sequence, stay summaries on hover, and flight monikers on transitions; included city names in Full View floating night badges.
- **Iteration #3**: Drove Compact View row color coding from the `Sleep At` city with English default text; persisted bidirectional flight-to-airport-transfer links with cascading cleanup on flight delete; added trip deletion; restricted `+` quick-add-any-type button exclusively to the Itinerary tab.
- **Iteration #4**: Unified bidirectional check-in/check-out linking for Stays to match Flight transfer linking, preventing duplicate linked activities on save.
- **Iteration #5**: Upgraded Map View to interactive Google Maps with non-overlapping visual elements and callouts for revisited cities; fixed flights mistakenly shown as transfers.
- **Iteration #6**: Redesigned Full Itinerary flight rendering (multi-day flights in top stay lane, all flights as clickable day cards); introduced gray **Start Location** and **Finish Location** endcap bridges; added the **Day Planner** top-level default tab with proportional 24-hour scrollable timeline, Wake-up subheader, Sleep-at footer, and Smart Suggestions (missing meals, missing Wake-up/Sleep-at); preserved backward-compatible JSON import/export.
- **Iteration #7**: Fixed periodic screen reload and background performance issues; fixed overnight flight stay-lane packing; added explicit `Breakfast` / `Lunch` / `Dinner` meal tags for meal suggestion checks.
- **Iteration #8**: Made Day Planner suggestions panel hideable via a floating bulb button on mobile; added overlapping activity detection and resolution in suggestions; displayed first/last activity summary times.
- **Iteration #9**: Implemented timezone-aware flight duration calculations; added centered duration graphic in Flight edit dialog; removed duplicate transfer checkboxes and filtered Link Transfer to Transport activities only; fixed missing Noto font warning; moved Start/End times to Day Planner header; added missing day-location city suggestions.
- **Iteration #10**: Added Departure–Arrival duration visuals on Day Planner flight cards; added cross-navigation buttons between Day Planner and Full Itinerary; made linked stay check-in/out sync automatic and added delete-linked-activity alongside unlink; added Itinerary **Calendar View** with bridging stay rectangles, activity counts, and clickable flight icons.
- **Iteration #11**: Added dual From/To locations on Transport activities with persistent mutually exclusive `To Airport` / `From Airport` direction tied to linked flights and read-only stay-backed endpoints; made stay-linked activity locations read-only; flagged activities missing end times in suggestions; restricted location suggestions to cities only; refined Calendar View day-of-week labels, centered city labels, city-colored stay bridges, and bottom-aligned counts/flight icons.
- **Iteration #12**: **BREAKING** removed legacy Flight Itinerary Role flags (`isNightStay`, `isMainArrival`, `isMainDeparture`) from UI and removed the redundant `Flight` activity category; rendered multi-day flights across all spanned hours on both days in Day Planner; fixed Day Planner day navigation after visiting Calendar View; unified Day Navigation in Full View; routed Calendar day jump to Day Planner; centered Day Planner navigation controls and removed redundant bottom-right `+`; added month navigator and unified stay-city label colors (without `acts` suffix) in Calendar View.

## Capabilities

### New Capabilities
- `day-planner`: Proportional 24-hour single-day planning workspace, Wake-up/Sleep-at anchors, and Smart Suggestions panel.

### Modified Capabilities
- `itinerary-views`: Added Compact View, Map View, Calendar View, Start/Finish endcap stays, city color coding, and multi-day flight bridging.
- `activities-management`: Added `Hotel & Stay` category, meal tagging, Transport From/To with `To Airport`/`From Airport` direction, grouping/date-range filters, and removed `Flight` category.
- `stays-management`: Added bidirectional, always-synced check-in/check-out activities.
- `flights-management`: Added timezone-aware flight durations, bidirectional airport transfer links, and removed legacy Itinerary Role checkboxes.
- `trip-management`: Added trip deletion and Start/Finish trip locations.

## Impact

- Added `lib/views/day_planner/`, `lib/views/logistics/widgets/{compact,calendar,map}_itinerary_view.dart`, `lib/views/logistics/widgets/trip_endcap_stay_bridge_widget.dart`, `lib/core/utils/{airport_timezone_helper,city_color_helper,compact_itinerary_helper,trip_map_helper}.dart`, and dedicated test suites across `test/views/` and `test/utils/`.
- Historical source migrated from `Iterations.md` (#1–#12).
