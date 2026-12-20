# Tasks: Directions Suite, Home Moniker, Multi-Location Activities, Collapsible Activity Editor, and Mobile UI Polish (Iterations #28–#34)

## 1. Directions, Home Location, and Universal Location Picker (Iterations #28–#30)

- [x] 1.1 Implement `HomeLocationHelper`, Settings Home card with dynamic Save visibility, `ActivityDirectionsDialog` (inverted prefill + Swap), `DayRouteDirectionsDialog` (consecutive dedup, reorder, inline save, flight airports), and `LocationSelectionDialog` (Stays, Activities, Airports, Quick Home); verify `test/views/iteration_28_features_test.dart`, `test/views/iteration_29_features_test.dart`, and `test/views/iteration_30_features_test.dart`
- [x] 1.2 Preserve Day Planner scroll offset across header toggle and format flight Wake-up/Sleep-at anchors as `Flight: <Airline> <FlightNumber>`; verify tests pass

## 2. Multi-Location Activities, Transport Integration, and Save Optimization (Iterations #31–#33)

- [x] 2.1 Add `Activity.locations` for `Attraction` and `Other`, adaptive Day Planner multi-location lines, intermediate Transport directions dialog, day-filtered 4-tab `LocationSelectionDialog` (adding Transport tab), `DayRouteDirectionsDialog` Transport toggle (hidden/unselected by default), and parallelized activity saves; verify `test/views/iteration_31_features_test.dart` and `test/views/iteration_32_features_test.dart`
- [x] 2.2 Apply mobile-wide 12dp dialog insets, 2-line mobile `DayRouteDirectionsDialog`, icon-only mobile `LocationSelectionDialog` tabs, and `Directions` button cleanup; verify `test/views/iteration_33_features_test.dart`

## 3. Collapsible Activity Editor, Dynamic Versioning, and Cross-Tab Polish (Iteration #34)

- [x] 3.1 Implement 6 collapsible Activity editor sections + fullscreen Notes & Tips toggle, Logistics/AppBar/Dashboard 3-dots mobile header cleanup, icon-only Stay badges, removal of Done checkboxes, live `package_info_plus` version card, copyable Flight details, and Stay unlink `FieldValue.delete()` fix; verify `test/views/iteration_34_features_test.dart`
