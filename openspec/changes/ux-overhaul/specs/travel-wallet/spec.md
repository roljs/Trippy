# Spec Delta

## MODIFIED Requirements

### Requirement: Aggregated Travel Wallet with Right Now spotlight
The system SHALL provide a Travel Wallet view aggregating all attachments across the active Trip, Flights, Stays, Activities, opted-in Group Items, and accessible personal or peer-shared `party_details`, surfacing a `Today` section at the top for today's flights, tonight's stay, today's ticketed activities, and pinned essentials. The type of a document SHALL decide which category filter shows it.

#### Scenario: Open Doc Wallet on a travel day
- **WHEN** a traveler taps the Travel Wallet icon during an `In-Trip` day with a flight, hotel check-in, and a pinned visa
- **THEN** the `Today` section surfaces the flight boarding pass, tonight's hotel confirmation, and the pinned visa immediately at the top with offline-ready status indicators

#### Scenario: Filter Travel Wallet by document category or group source
- **WHEN** a user selects a category filter (`Boarding passes`, `ID and visas`, `Stays`, `Tickets`, `Other`, or `Shared by the group`) inside the Travel Wallet, which offers only those with documents
- **THEN** the Wallet displays matching visual attachment cards showing document title, source entity, category icon, owner badge (when shared by a peer), and cached offline status

#### Scenario: Document on a flight is changed to Other
- **WHEN** a user changes the type of a document attached to a flight to `Other`
- **THEN** it is shown under `Other` and no longer under `Boarding passes`

### Requirement: Document categorization, pinning, and full-screen carousel viewer
The system SHALL allow tagging attachments with a document category (`boarding_pass`, `visa`, `hotel_confirmation`, `ticket`, `id_passport`, `insurance`, `other`), pinning essential documents for persistent Wallet spotlight visibility, and swiping through attachments in a full-screen offline-capable viewer.

#### Scenario: Pin a visa and view full-screen offline
- **WHEN** a traveler pins a cached visa PDF and taps its card in the Travel Wallet while offline
- **THEN** the visa appears in the `Today` section across every trip day and opens immediately in the full-screen offline viewer without network requests
