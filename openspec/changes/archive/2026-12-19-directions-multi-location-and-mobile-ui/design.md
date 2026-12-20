# Design: Directions Suite, Home Moniker, Multi-Location Activities, Collapsible Activity Editor, and Mobile UI Polish (Iterations #28–#34)

## Context

Replaced the embedded Day Planner map with native/web Google Maps multi-stop routing, unified location selection across all trip entities and days, extended activities to support multiple locations and collapsible editing, and finalized mobile-first UI polish across all six tabs (see `proposal.md`).

## Goals / Non-Goals

**Goals:**
- Hand off turn-by-turn and multi-stop routing directly to Google Maps (native app on mobile, browser on web/desktop) using real-time traffic and accurate geocoding.
- Make any Stay, Activity (including multi-location stops), Airport, Transport endpoint, or configured Home reusable across any day via one consistent `...` picker.
- Reduce Activity save latency and make complex activity editing comfortable on small screens.

**Non-Goals:**
- Custom in-app turn-by-turn navigation renderer (external Google Maps handles transit/walking/driving routing natively).

## Decisions

- **Replace Embedded Map with Multi-Stop Route Dialog**: Eliminated embedded Day Planner map pixelation/geocoding issues by composing up to 10 Google Maps waypoints via `MapLauncherHelper.openMultiStopDirections`, with consecutive duplicate suppression, drag-and-drop route-only reordering, and opt-in Transport stops.
- **Home Moniker Separation**: Stored raw `"Home"` in trip/activity fields when picked via Quick Home so UI stays readable, expanding it via `HomeLocationHelper.resolveLocationForDirections` only at map/directions launch time.
- **Backward-Compatible Multi-Locations**: Added `locations: List<String>` alongside legacy `location: String?` on `Activity` (`allLocations` / `primaryLocation` helpers) and updated `firestore.rules` so single-location features and older JSON bundles keep working transparently.
- **Parallelized Save Pipeline**: Pre-evaluated city inference in memory and executed independent repository mutations concurrently via `Future.wait(writes)` in `AddActivitySheet`.
- **Explicit Firestore Field Deletion on Unlink**: Used `clearStayId: true` + `FieldValue.delete()` in `FirestoreTripRepository` so unlinking an activity from a Stay removes the field cleanly rather than retaining stale IDs.

## Risks / Trade-offs

- [Google Maps URL multi-stop waypoint limits cap routes around 10 locations] → Enforced a 10-stop selection ceiling in `DayRouteDirectionsDialog` paired with consecutive duplicate suppression and opt-in Transport visibility so realistic daily schedules fit cleanly.
