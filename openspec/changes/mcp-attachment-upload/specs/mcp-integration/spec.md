## ADDED Requirements

### Requirement: Assistants can add files
The system SHALL let an MCP client that may change a trip add a file under 25 MB to a flight, stay, activity or the trip itself, from a public https address, as base64 data, or through an upload link, and SHALL store it like a file uploaded in the app, with an optional label, category and pin. The system SHALL add nothing and say why when the file is empty, too large, damaged, a web page or an SVG picture, or when the target is not clear.

#### Scenario: Assistant adds a QR code to a flight
- **WHEN** an assistant calls `trippy_upload_attachment` with a PNG and the ID of a flight
- **THEN** the picture is stored with the trip's files and appears among the flight's attachments

#### Scenario: Viewer's assistant tries to add a file
- **WHEN** the user is a Viewer of the trip or the assistant may only read
- **THEN** the request is refused and no file is stored

#### Scenario: File for a group item of another party
- **WHEN** an assistant adds a file to a group item that another party owns
- **THEN** it is added to the own party's details of that item, and the item itself does not change

### Requirement: One-time upload links
The system SHALL give assistants a link that accepts one file for one item within 15 minutes, and SHALL check the user's right to change the trip again when the file arrives. A refused file SHALL NOT use up the link.

#### Scenario: Link is used again
- **WHEN** a file was added through a link, or 15 minutes have passed
- **THEN** further uploads to that link are refused

#### Scenario: User lost access
- **WHEN** the user can no longer change the trip when the file arrives
- **THEN** no file is stored
