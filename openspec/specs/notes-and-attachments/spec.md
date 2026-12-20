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

### Requirement: Attachment files follow trip membership
The system SHALL let only a trip's Owner, Editors and Viewers list and open its files in file storage, and only its Owner and Editors add or delete them. Files attached while a trip is being created SHALL be accessible in storage only to the uploader. Uploaded files SHALL NOT be overwritten. Links stored with an attachment open that one file without signing in.

#### Scenario: Outsider looks for files
- **WHEN** a signed-in user who is not a member of a trip tries to list, open, replace or delete its files in storage
- **THEN** the request is refused

#### Scenario: Viewer opens but cannot add files
- **WHEN** a Viewer opens an item with attachments on a mobile viewport (< 600dp)
- **THEN** they can open the files, `Upload` and `Paste` are not offered, and storage refuses uploads

#### Scenario: Access ends with membership
- **WHEN** a user is no longer a member of the trip
- **THEN** storage refuses their further requests to list or open its files

#### Scenario: Group member opens a shared item
- **WHEN** a member of the linked group opens an attachment of a shared item
- **THEN** it opens through the link stored with the item, and they cannot list the trip's other files

### Requirement: Failed uploads are reported
The system SHALL attach a file only after it was uploaded, and SHALL otherwise say why it was not: the file is empty or 25 MB or larger, the user may not add files to the trip, or the upload failed.

#### Scenario: Upload is refused or interrupted
- **WHEN** an upload is refused or fails
- **THEN** the system shows the reason and does not add an attachment

#### Scenario: File is too large
- **WHEN** a user chooses a file of 25 MB or more
- **THEN** the system says that files must be under 25 MB without uploading it

### Requirement: Attachments are saved without a save button
The system SHALL save an attachment on an existing trip, flight, stay, activity or personal group detail as soon as its upload is done, and SHALL save a changed name, type or pin of an attachment at once. Other unsaved edits in the open editor SHALL stay unsaved. Removing an attachment SHALL still need Save Changes.

#### Scenario: Close the editor after an upload
- **WHEN** an Owner or Editor uploads a file to an existing item and closes the editor without pressing Save Changes
- **THEN** the attachment is on the item, and other edits made in the editor are discarded

#### Scenario: Upload while adding a new item
- **WHEN** a user uploads a file while adding an item that is not saved yet
- **THEN** the system says that the file will be saved together with the item

#### Scenario: Saving fails
- **WHEN** the file was uploaded but the item could not be saved
- **THEN** the system says so, keeps the attachment in the editor, and Save Changes tries again
