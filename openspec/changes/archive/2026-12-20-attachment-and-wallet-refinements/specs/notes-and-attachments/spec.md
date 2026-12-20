## ADDED Requirements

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
