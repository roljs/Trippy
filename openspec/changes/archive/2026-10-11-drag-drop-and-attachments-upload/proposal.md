# Proposal: Timeline Drag-and-Drop, Resizing, File/Image Uploads, and Friendly Links (Iterations #20–#21)

## Why

Travelers needed fast direct manipulation of their Day Planner schedules (dragging to reschedule and resizing duration), real attachment uploads from local files and clipboard screenshots backed by Firebase Storage, and cleaner link/attachment presentation with editable friendly names.

## What Changes

- **Iteration #20**: Added a Google Maps Directions button in the Transport Route Locations section (opening native Maps on mobile or Google Maps web); implemented Day Planner drag-and-drop activity rescheduling preserving activity duration; enabled uploading device files and pasting clipboard images as attachments to Firebase Storage and deployed `storage.rules`.
- **Iteration #21**: Removed redundant Booking Status, Confirmation Reference, and Linked Stay Location fields on activities linked to a Stay or Flight; added editable friendly names for links, uploaded attachments, and pasted images; removed redundant `hotel - 1N` top-right corner label from Full Itinerary stay bridges; enhanced Day Planner drag-and-drop with a ghost drop-slot indicator snapped to 15-minute increments and added bottom-edge card drag resizing snapped to 15-minute increments.

## Capabilities

### Modified Capabilities
- `day-planner`: Added 15-minute snapped drag-and-drop rescheduling with ghost target preview and 15-minute bottom-edge duration resizing.
- `notes-and-attachments`: Added Firebase Storage file uploads, clipboard image pasting, and editable friendly names for links and attachments.
- `activities-management`: Hid redundant booking status, confirmation reference, and linked stay address fields when linked to a Stay or Flight.
- `itinerary-views`: Removed redundant `hotel - XN` corner badge from Full Itinerary stay headers to maximize stay name legibility.
- `locations-and-directions`: Added Transport route directions launcher button (later unified with the Get Directions dialog in Iteration #31).

## Impact

- Added `lib/core/utils/attachment_upload_helper.dart`, `lib/core/utils/attachment_picker/`, and deployed `storage.rules` to Firebase Storage.
- Historical source migrated from `Iterations.md` (#20–#21).
