# Spec Delta

## ADDED Requirements

### Requirement: Notes are comfortable to read
The system SHALL show the notes of a trip, flight, stay or activity on their own `Notes` tab, using the full height of the sheet and larger text in lines of limited width, without a scrolling box inside the sheet. Headings, lists and links in the text SHALL be shown as such, and links SHALL open.

#### Scenario: Read long notes on a phone
- **WHEN** a user opens the `Notes` tab of an item with several paragraphs of notes on a viewport under 600dp
- **THEN** the text fills the sheet and scrolls as one page, and is not in edit mode

#### Scenario: Read notes in a wide window
- **WHEN** a user opens the same notes on a viewport of 600dp or more
- **THEN** lines are no longer than is comfortable to read instead of filling the window

#### Scenario: Notes on a card
- **WHEN** a card's item has notes that are longer than three lines
- **THEN** the card shows the first three lines and an action that opens the full notes

#### Scenario: Notes written before or by an assistant
- **WHEN** existing notes are plain text or were written through MCP
- **THEN** their text and line breaks are shown unchanged

### Requirement: Notes have a full-screen editor
The system SHALL let Owners and Editors write notes in a full-screen editor with headings and lists, for trips, flights, stays and activities alike. Saving there SHALL save only the notes of an existing item. The stored notes SHALL stay plain text.

#### Scenario: Edit notes of an existing item
- **WHEN** an Editor saves changed notes and closes the sheet without saving anything else
- **THEN** the notes are saved, and other unsaved edits are not

#### Scenario: Write notes while adding an item
- **WHEN** a user writes notes for an item that is not saved yet
- **THEN** the notes are saved together with the item

#### Scenario: Leave without saving
- **WHEN** a user closes the notes editor with unsaved changes
- **THEN** the system asks whether to discard them

#### Scenario: Notes reach the length limit
- **WHEN** notes come close to or go over the 5,000 characters that can be stored
- **THEN** the editor shows the count, and saving is not possible until the text fits, without losing any of it

#### Scenario: Viewer opens notes
- **WHEN** a Viewer opens the `Notes` tab
- **THEN** they can read the notes and see no edit action

## MODIFIED Requirements

### Requirement: Dedicated Docs and Links tab inside entity detail sheets
The system SHALL present a top tab switcher (`Details` | `Notes` | `Docs & Links (N)`) inside Trip, Activity, Stay, and Flight sheets so users can view, add, pin, categorize, and open attachments and links immediately without scrolling past form fields. Pinned documents SHALL come first and larger than the others.

#### Scenario: Access a boarding pass directly from a Flight card on mobile
- **WHEN** a user opens a Flight sheet on a mobile viewport (< 600dp) and taps the `Docs & Links` tab
- **THEN** the sheet immediately displays large visual attachment cards (thumbnails for images, styled document cards for PDFs with category badge and offline indicator) and friendly links with zero vertical scrolling past flight metadata

#### Scenario: Add something
- **WHEN** an Owner or Editor opens the tab
- **THEN** adding a photo, a file and a link are labeled actions next to where each will appear, and pasting a copied image is also offered

#### Scenario: Act on one document
- **WHEN** an Owner or Editor opens the 3-dots menu of a document
- **THEN** pin, rename, change type and remove are offered with text labels, with remove last and set apart

#### Scenario: An upload fails
- **WHEN** a file is refused or its upload fails
- **THEN** a message on the tab names the file, the reason and what to do instead, until the user dismisses it or tries again
