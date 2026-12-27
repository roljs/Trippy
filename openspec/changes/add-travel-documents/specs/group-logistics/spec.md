# group-logistics Specification

## ADDED Requirements

### Requirement: Countries view
The system SHALL show coordinators a table with a row per country and a column per traveler, with whether the passport, visa and other needed documents are there. Travelers who share a trip SHALL have a column each.

#### Scenario: Computer
- **WHEN** a coordinator opens Countries in a wide window
- **THEN** each cell names every document as there, missing, ending too soon, not needed or not set

#### Scenario: Phone
- **WHEN** a coordinator opens Countries on a viewport narrower than 600dp
- **THEN** each cell shows a check or the number of open documents, the names of countries stay visible while scrolling sideways, and tapping a cell lists the documents

#### Scenario: Traveler skips a country
- **WHEN** Leo's trip does not visit Thailand
- **THEN** Leo's cell for Thailand is empty and nothing is reported

#### Scenario: Trip that is not coordinated
- **WHEN** a trip's owner has not opted in
- **THEN** its travelers have no column, and a note says whose documents are not visible

### Requirement: Documents view
The system SHALL show coordinators a table per traveler with travel documents (passports, visas, entry forms with letters and ETAs, insurance) and booking documents (flights, stays, ticketed activities), and how many are missing.

#### Scenario: Missing visas and vouchers
- **WHEN** Maya needs two visas and one hotel has no confirmation attached
- **THEN** Documents shows two under visas and one under stays for Maya

#### Scenario: Same result in both views
- **WHEN** a visa is added for Maya
- **THEN** Countries, Documents and Overview all show it as there

### Requirement: Opening travel documents from Logistics
The system SHALL open a traveler's Docs at the chosen country from a cell, and SHALL ask for the traveler when a country is chosen.

#### Scenario: From a country
- **WHEN** a coordinator taps Vietnam and picks Maya
- **THEN** Maya's Docs opens at Vietnam, and going back returns to Countries
