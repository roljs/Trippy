# Spec Delta: Travel Wallet and Automatic Trip Stages

## Purpose

Automatically adapts Trippy's top-bar affordances across Planning, In-Trip, and Post-Trip stages and delivers a first-class 1-tap Travel Wallet aggregating boarding passes, visas, hotel confirmations, and tickets with context-aware relevance and offline readiness.

## ADDED Requirements

### Requirement: Automatic three-stage trip lifecycle without manual setting
The system SHALL automatically classify the active trip into `Planning` (before `startDate - 1 day`), `In-Trip` (from `startDate - 1 day` through `endDate`), or `Post-Trip` (after `endDate`) based on the current local date without exposing a manual mode toggle.

#### Scenario: In-Trip stage activates 24 hours before departure
- **WHEN** a user opens a trip whose `startDate` is tomorrow or includes today
- **THEN** the system classifies the trip as `In-Trip` and prominently displays the 1-tap Doc Wallet button directly in the active trip's top AppBar

#### Scenario: Planning and Post-Trip stages conserve AppBar space
- **WHEN** a user opens a trip before `startDate - 1 day` (`Planning`) or after `endDate` (`Post-Trip`)
- **THEN** the Doc Wallet button is omitted from the primary AppBar icons to save mobile real estate and remains accessible inside the top-right 3-dots menu

### Requirement: Aggregated Travel Wallet with Right Now spotlight
The system SHALL provide a Travel Wallet view aggregating all attachments across the active Trip, Flights, Stays, Activities, opted-in Group Items, and accessible personal or peer-shared `party_details`, surfacing a `Right Now / Today` spotlight at the top for today's flights, tonight's stay, today's ticketed activities, and pinned essentials.

#### Scenario: Open Doc Wallet on a travel day
- **WHEN** a traveler taps the Doc Wallet icon during an `In-Trip` day with a flight, hotel check-in, and a pinned visa
- **THEN** the `Right Now / Today` spotlight surfaces the flight boarding pass, tonight's hotel confirmation, and the pinned visa immediately at the top with offline-ready status indicators

#### Scenario: Filter Travel Wallet by document category or group source
- **WHEN** a user selects a category filter (`Flights & Boarding Passes`, `Visas & IDs`, `Stays`, `Tickets & Activities`, `Trip Docs`, or `Shared by Group`) inside the Travel Wallet
- **THEN** the Wallet displays matching visual attachment cards showing document title, source entity, category icon, owner badge (when shared by a peer), and cached offline status

### Requirement: Document categorization, pinning, and full-screen carousel viewer
The system SHALL allow tagging attachments with a document category (`boarding_pass`, `visa`, `hotel_confirmation`, `ticket`, `id_passport`, `insurance`, `other`), pinning essential documents for persistent Wallet spotlight visibility, and swiping through attachments in a full-screen offline-capable viewer.

#### Scenario: Pin a visa and view full-screen offline
- **WHEN** a traveler pins a cached visa PDF and taps its card in the Travel Wallet while offline
- **THEN** the visa appears in the `Right Now / Today` spotlight across every trip day and opens immediately in the full-screen offline viewer without network requests
