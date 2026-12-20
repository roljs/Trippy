# Data Portability

## Purpose

Enables lossless, backward-compatible JSON export and import of single trips and complete trip databases across Web, Desktop, and Mobile platforms.

## Requirements

### Requirement: Single-trip and full-database JSON export
The system SHALL export either an individual trip (`TripBundle`) or all accessible trips (`TripDatabaseBundle`) as versioned JSON containing trip metadata, day locations, stays, flights, activities, notes, links, and attachments, saving directly via browser download on Web or Downloads directory on Desktop/IO with a Copy JSON clipboard fallback.

#### Scenario: Export single trip to JSON
- **WHEN** a user clicks the Export action on a trip card
- **THEN** the system generates a `TripBundle` JSON file, initiates a platform-appropriate download, and shows a SnackBar with a Copy JSON action

### Requirement: Backward-compatible JSON import with deduplication
The system SHALL import both single-trip and multi-trip JSON bundles via local `.json` file picker or pasted/clipboard text, validating schema structure, preserving compatibility with older export versions, assigning the importing user as member/owner, and upserting records without duplicating IDs.

#### Scenario: Import legacy trip JSON bundle
- **WHEN** a user imports a JSON file exported from an earlier version of Trippy missing newer optional fields (such as notes, links, attachments, or multi-locations)
- **THEN** the system applies safe defaults, upserts the trip and its subcollections without errors or duplicate records, and displays the imported trip on the dashboard

### Requirement: Imported copies get their own invite code
The system SHALL import a trip that belongs to somebody else as a new trip owned by the importing user, with a new id and a new invite code.

#### Scenario: Import a trip shared as a file
- **WHEN** a user imports a JSON file of a trip that exists and belongs to another user
- **THEN** a copy is created, its invite code differs from the original's, and the original trip is unchanged
