# Design: Mobile Day Planner Ergonomics, Prompted Day Locations, and Welcome Tour (Iterations #26–#27)

## Context

Addressed real-world mobile touch ergonomics on the 24-hour timeline, eliminated header and dialog crowding on < 600dp screens, and introduced a non-intrusive first-time onboarding tour (see `proposal.md`).

## Goals / Non-Goals

**Goals:**
- Prevent accidental duration resizing or card reordering while scrolling vertically on touchscreens.
- Maximize default vertical timeline real estate on mobile without losing access to Wake-up/Sleep-at anchors.
- Provide an optional, skippable, re-visitable feature walkthrough that never blocks returning users.

**Non-Goals:**
- Guided tooltip spotlights anchored to individual live widgets (a 5-step modal walkthrough + dismissible banner stays resilient across mobile and desktop layouts).

## Decisions

- **Long-Press Arming on Mobile**: Replaced raw vertical drags on mobile resize handles and drag icons with `onLongPressStart`/`onLongPressMoveUpdate` (resize) and `LongPressDraggable` (600ms delay for moves), keeping single-finger drags exclusively bound to timeline scrolling.
- **Zero-Height Expand Indicator**: Rendered the compact-header down arrow inside `Stack(clipBehavior: Clip.none)` with `Positioned(bottom: -8)` so expandability is signaled visually without adding vertical header height.
- **Persistent Welcome Flag**: Persisted `welcome_tour_completed.flag` via cross-platform `AttachmentStorage` so completion survives reloads on Web, Android, and Desktop.

## Risks / Trade-offs

- [Toggling compact/expanded header initially caused the timeline scroll controller to reset to top] → Resolved in Iteration #28 by capturing and restoring `_scrollController.offset` across frame rebuilds.
