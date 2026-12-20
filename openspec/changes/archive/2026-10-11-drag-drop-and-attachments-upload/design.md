# Design: Timeline Drag-and-Drop, Resizing, File/Image Uploads, and Friendly Links (Iterations #20–#21)

## Context

Upgraded Trippy's Day Planner into a direct-manipulation timeline and added real binary attachment storage backed by Firebase Storage with cross-platform file picking and clipboard image pasting (see `proposal.md`).

## Goals / Non-Goals

**Goals:**
- Let users adjust activity start times and durations directly on the timeline in crisp 15-minute increments.
- Persist uploaded PDFs/images and clipboard screenshots in Firebase Storage with human-friendly editable display labels (`Label|URL` encoding).
- Reduce form clutter when an activity already derives booking/address context from a linked Stay or Flight.

**Non-Goals:**
- Local offline caching of uploaded attachments (addressed in Iteration #25).
- Mobile long-press arming for drag/resize gestures (addressed in Iteration #26).

## Decisions

- **`Label|URL` Serialization**: Encoded friendly names alongside URLs (`"Label|URL"`) inside existing `List<String>` fields (`links`, `attachments`) to preserve backward compatibility with existing Firestore documents and JSON bundles.
- **Cross-Platform Attachment Picker**: Conditional platform implementations (`attachment_picker_web.dart` / `attachment_picker_io.dart`) plus `pasteboard` allow seamless file picking and clipboard screenshot pasting across Web, Desktop, and Mobile.
- **15-Minute Timeline Snap Grid**: Rounded drag offsets and bottom-edge resize deltas to 15-minute steps while preserving duration during moves and showing a semi-transparent ghost card at the target slot.

## Risks / Trade-offs

- [Immediate touch drags on mobile bottom edges initially triggered accidental resizes during vertical scrolling] → Mitigated in Iteration #26 by requiring a long-press arming gesture on mobile devices.
