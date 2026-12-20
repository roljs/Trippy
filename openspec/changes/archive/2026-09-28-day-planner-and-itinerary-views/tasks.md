# Tasks: Day Planner, Multi-View Itinerary Suite, and Linked Logistics (Iterations #1–#12)

## 1. Linked Activities, City Color Coding, and Trip Deletion (Iterations #1–#4)

- [x] 1.1 Fix day-targeted activity creation, add `Hotel & Stay` category, Activities grouping/date-range filters, and city color coding; verify `test/views/new_activity_stay_flight_features_test.dart`
- [x] 1.2 Implement bidirectional Stay check-in/out and Flight airport transfer links with delete/unlink consistency, trip deletion, and Itinerary-only quick-add button; verify `test/views/stay_activities_and_linking_test.dart` and `test/views/flight_transfers_and_trip_deletion_test.dart`

## 2. Map, Compact, and Calendar Views (Iterations #2, #5, #10–#12)

- [x] 2.1 Implement Compact Itinerary View driven by Sleep At city colors and English defaults; verify `test/views/compact_itinerary_view_test.dart`
- [x] 2.2 Implement Interactive Google Maps Itinerary View with non-overlapping pins, city callouts, and flight transition labels; verify `test/views/map_itinerary_view_test.dart`
- [x] 2.3 Implement Monthly Calendar View with month navigator, centered city tags, bridging stays, flight icons, and Day Planner navigation; verify `test/views/calendar_itinerary_and_navigation_test.dart`

## 3. Day Planner, Smart Suggestions, and Flight Redesign (Iterations #6–#12)

- [x] 3.1 Build Day Planner default tab with proportional 24-hour timeline, Start/Finish endcap stays, Wake-up/Sleep-at anchors, meal tagging, overlap resolution, and missing end-time/city suggestions; verify `test/views/day_planner_and_itinerary_redesign_test.dart`, `test/views/meal_tagging_and_suggestions_test.dart`, and `test/views/day_planner_suggestions_overlap_test.dart`
- [x] 3.2 Implement timezone-aware flight durations, Transport From/To airport direction, removal of legacy flight role flags and `Flight` category, multi-day Day Planner flights, and Day Planner navigation regression fix; verify `test/views/flight_timezone_and_location_suggestions_test.dart`, `test/views/transport_locations_and_calendar_enhancements_test.dart`, and `test/views/day_planner_day_navigation_test.dart`
