# Spec Delta: Offline Travel Support

## ADDED Requirements

### Requirement: Offline prefetching of Group Items and shared personal details
The system SHALL include active Group Items, the user's own personal detail overlays, and peer-shared personal detail attachments in Offline Travel Mode prefetching and status tracking for any trip belonging to a Group Trip.

#### Scenario: Prefetch a group-linked trip for offline travel
- **WHEN** a user triggers Make Available Offline on a Party Trip linked to a Group Trip
- **THEN** the sync coordinator caches all opted-in Group Stays, Group Flights, Group Activities, and accessible personal/shared detail attachments so they open offline in the Attachment Preview Dialog
