## ADDED Requirements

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
