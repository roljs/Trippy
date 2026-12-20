# Spec Delta: Notes and Attachments

## ADDED Requirements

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
