# travel-wallet Specification

## Purpose

Automatically adapts Trippy's top-bar affordances across Planning, In-Trip, and Post-Trip stages and delivers a first-class 1-tap Travel Wallet aggregating boarding passes, visas, hotel confirmations, and tickets with context-aware relevance and offline readiness.

## Requirements

### Requirement: Automatic three-stage trip lifecycle without manual setting
The system SHALL automatically classify the active trip into `Planning` (before `startDate - 1 day`), `In-Trip` (from `startDate - 1 day` through `endDate`), or `Post-Trip` (after `endDate`) based on the current local date without exposing a manual mode toggle.

#### Scenario: In-Trip stage activates 24 hours before departure
- **WHEN** a user opens a trip whose `startDate` is tomorrow or includes today
- **THEN** the system classifies the trip as `In-Trip`

#### Scenario: Planning and Post-Trip stages conserve AppBar space
- **WHEN** a user opens a trip before `startDate - 1 day` (`Planning`) or after `endDate` (`Post-Trip`)
- **THEN** the Travel Wallet button stays next to the trip name, the Photo Hub button is added only in `Post-Trip`, and the remaining actions are inside the top-right 3-dots menu

### Requirement: Aggregated Travel Wallet with Right Now spotlight
The system SHALL provide a Travel Wallet view aggregating all attachments across the active Trip, Flights, Stays, Activities, opted-in Group Items, and accessible personal or peer-shared `party_details`, surfacing a `Right Now / Today` spotlight at the top for today's flights, tonight's stay, today's ticketed activities, and pinned essentials. The type of a document SHALL decide which category filter shows it.

#### Scenario: Open Doc Wallet on a travel day
- **WHEN** a traveler taps the Doc Wallet icon during an `In-Trip` day with a flight, hotel check-in, and a pinned visa
- **THEN** the `Right Now / Today` spotlight surfaces the flight boarding pass, tonight's hotel confirmation, and the pinned visa immediately at the top with offline-ready status indicators

#### Scenario: Filter Travel Wallet by document category or group source
- **WHEN** a user selects a category filter (`Flights & Boarding Passes`, `Visas & IDs`, `Stays`, `Tickets & Activities`, `Trip Docs & Other`, or `Shared by Group`) inside the Travel Wallet
- **THEN** the Wallet displays matching visual attachment cards showing document title, source entity, category icon, owner badge (when shared by a peer), and cached offline status

#### Scenario: Document on a flight is changed to Other
- **WHEN** a user changes the type of a document attached to a flight to `Other`
- **THEN** it is shown under `Trip Docs & Other` and no longer under `Flights & Boarding Passes`

### Requirement: Document categorization, pinning, and full-screen carousel viewer
The system SHALL allow tagging attachments with a document category (`boarding_pass`, `visa`, `hotel_confirmation`, `ticket`, `id_passport`, `insurance`, `other`), pinning essential documents for persistent Wallet spotlight visibility, and swiping through attachments in a full-screen offline-capable viewer.

#### Scenario: Pin a visa and view full-screen offline
- **WHEN** a traveler pins a cached visa PDF and taps its card in the Travel Wallet while offline
- **THEN** the visa appears in the `Right Now / Today` spotlight across every trip day and opens immediately in the full-screen offline viewer without network requests

### Requirement: Travel Wallet button next to the trip name
The system SHALL show a Travel Wallet button in the top bar directly after the trip name and before the trip sharing button, at every trip stage.

#### Scenario: Wallet on a phone before the trip
- **WHEN** a user opens a trip in any stage on a mobile viewport (< 600dp)
- **THEN** the wallet button follows the trip name, a long name is shortened rather than pushing the button away, and one tap opens the wallet

#### Scenario: Wallet on a desktop
- **WHEN** a user opens a trip on Web or Desktop
- **THEN** the wallet button is between the trip name with its role label and the sharing button
