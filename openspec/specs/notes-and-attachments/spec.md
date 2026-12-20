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
