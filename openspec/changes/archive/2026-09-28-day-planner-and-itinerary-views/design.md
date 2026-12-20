# Design: Day Planner, Multi-View Itinerary Suite, and Linked Logistics (Iterations #1–#12)

## Context

Expanded Trippy from a single horizontal board into a full planning suite with Day Planner as the default landing tab, four synchronized Itinerary sub-views, timezone-aware flight rendering, and consistent reciprocal linking between bookings and daily activities (see `proposal.md`).

## Goals / Non-Goals

**Goals:**
- Provide a single-day proportional timeline with automated gap/overlap/meal/location diagnostics.
- Replace manual flight itinerary role flags with deterministic date-span rendering across Day Planner and Full Itinerary View.
- Ensure bidirectional consistency whenever linked airport transfers or hotel check-in/out activities are edited, unlinked, or deleted.

**Non-Goals:**
- Cloud Firestore authentication and live multi-device sync (addressed in Iteration #15).
- Interactive drag-and-drop rescheduling (addressed in Iterations #20–#21).

## Decisions

- **Day Planner as Default Tab**: Positioned at index 0 so travelers immediately land on today's schedule (or Day 1 before/after travel dates).
- **Deterministic Flight Rendering**: Removed `isNightStay`, `isMainArrival`, and `isMainDeparture` UI controls (Iteration #12) and the `Flight` activity category; flights now render directly as day cards on every spanned day, and any flight spanning 2+ calendar days automatically renders as a top stay bridge.
- **City-Driven Color Consistency**: `CityColorHelper` assigns deterministic colorways per city across Full View bridges, Compact View row tints, and Calendar View day squares (driven by the Sleep At city).
- **Airport Timezone Offset Helper**: `AirportTimezoneHelper` computes elapsed flight durations using IATA airport timezone mappings so cross-Pacific/transatlantic legs report accurate flight times.
- **Backward-Compatible JSON Schema**: Legacy `"flight"` category values deserialize safely to `ActivityCategory.transport`, preserving imports of older `TripBundle` exports.

## Risks / Trade-offs

- [Frequent provider rebuilds initially degraded frame rates in Iterations #5–#6] → Resolved in Iteration #7 by eliminating polling/redundant stream rebuilds and caching derived computations.
- [Bidirectional stay/flight activity links increase write fan-out] → Handled consistently via reciprocal ID updates and cleanup rules across both `MockTripRepository` and `FirestoreTripRepository`.
