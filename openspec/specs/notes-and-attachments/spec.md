# Notes and Attachments

## Purpose

Provides a unified Notes, Links, and Attachments experience across Trips, Activities, Stays, and Flights, supporting friendly editable labels, device file uploads, and clipboard image pasting.

## Requirements

### Requirement: Unified Notes, Links, and Attachments across all entities
The system SHALL include a Notes, Links, and Attachments section on every Trip, Activity, Stay, and Flight editor and display saved links and attachments on entity cards.

#### Scenario: Add and remove notes and links on any itinerary entity
- **WHEN** an Editor or Owner adds notes, reference URLs, or attachments to a Trip, Activity, Stay, or Flight and saves
- **THEN** the system persists them to the repository and renders them as interactive chips on the corresponding card and editor

### Requirement: Friendly editable labels for links and attachments
The system SHALL allow users to specify and later edit a friendly display name alongside the URL for links, uploaded attachments, and pasted images, displaying the friendly name instead of raw URLs whenever provided.

#### Scenario: Edit friendly name of an existing link or attachment
- **WHEN** a user sets or edits a friendly name on a link or attachment
- **THEN** cards and dialogs display the friendly label while preserving the underlying URL for launching or previewing

### Requirement: Device file upload and clipboard image paste
The system SHALL support uploading files from the local device and pasting images copied to the clipboard into Firebase Storage, while eagerly caching uploaded bytes locally for offline access.

#### Scenario: Paste screenshot from clipboard onto an activity
- **WHEN** a user pastes an image from the clipboard in the Links and Attachments section and assigns an optional friendly name
- **THEN** the system uploads the image to Firebase Storage, caches its bytes locally, and attaches it to the entity

### Requirement: Dedicated Docs and Links tab inside entity detail sheets
The system SHALL present a top tab switcher (`Details` | `Docs & Links (N)`) inside Activity, Stay, and Flight sheets so users can view, add, pin, categorize, and open attachments and links immediately without scrolling past form fields.

#### Scenario: Access a boarding pass directly from a Flight card on mobile
- **WHEN** a user opens a Flight sheet on a mobile viewport (< 600dp) and taps the `Docs & Links` tab
- **THEN** the sheet immediately displays large visual attachment cards (thumbnails for images, styled document cards for PDFs with category badge and offline indicator) and friendly links with zero vertical scrolling past flight metadata

### Requirement: Backward-compatible structured attachment metadata
The system SHALL persist optional attachment metadata (`category`, `isPinned`, `mimeType`) alongside existing `attachments` lists so legacy `"Label|URL"` records, older JSON exports, and MCP-created attachments render cleanly with inferred defaults.

#### Scenario: Display legacy attachment without explicit metadata
- **WHEN** an entity contains a legacy `"Label|URL"` attachment string with no stored `attachmentMeta`
- **THEN** the system infers a default category from the parent entity (e.g., `boarding_pass` for Flights, `hotel_confirmation` for Stays) and renders it seamlessly in both the `Docs & Links` tab and the Travel Wallet
