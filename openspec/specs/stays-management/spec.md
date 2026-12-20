# Stays Management

## Purpose

Manages trip accommodations and overnight transit stays in chronological order, including automatic synchronization with linked check-in and check-out activities, copyable booking details, and friendly reference links.

## Requirements

### Requirement: Chronological Stays tab and standardized cards
The system SHALL display all stays for the active trip in chronological order with lodging type badges (`hotel`, `rental`, `overnightFlight`, `nightTrain`), nights duration pill, check-in/check-out visual connector, clickable address map icon, copyable confirmation code, friendly clickable links, standardized tap-to-edit and 3-dots Edit/Delete menu, and an icon-only FAB on mobile.

#### Scenario: Copy stay confirmation code and open friendly link
- **WHEN** a user taps the copy button on a stay confirmation code or taps a friendly link chip on a stay card
- **THEN** the confirmation code copies to the clipboard and links launch in the default browser showing their friendly label

### Requirement: Automatic and always-synced check-in and check-out activities
The system SHALL offer optional automatic creation of check-in and check-out activities when creating a stay, always keep linked check-in/check-out activities synchronized on edit without creating duplicates, and support navigating to, unlinking, or deleting linked activities directly from the stay details.

#### Scenario: Create stay with automatic check-in and check-out activities
- **WHEN** a user creates a new stay with automatic check-in/check-out generation enabled
- **THEN** the system creates linked Hotel & Stay activities on the check-in and check-out dates and displays them inside the stay details card

#### Scenario: Unlink a check-in activity from a stay
- **WHEN** a user clicks the unlink button on a linked activity inside the stay editor
- **THEN** the system removes the reciprocal link cleanly from both the stay and the activity without deleting the activity

### Requirement: Stay deletion consistency including overnight flights
The system SHALL prompt for confirmation before deleting a stay and remove standard stays cleanly while resetting flight-backed overnight stays without re-synthesizing deleted entries.

#### Scenario: Delete a stay with confirmation
- **WHEN** an Editor or Owner chooses Delete Stay from the 3-dots menu and confirms the dialog
- **THEN** the system removes the stay from the trip and updates the Stays view, Itinerary bridges, and Day Planner anchors immediately
