# data-portability Specification

## ADDED Requirements

### Requirement: Travel documents stay out of exports
The system SHALL include the countries of days in JSON exports, SHALL leave out passports and travel documents, and SHALL say so when exporting. Files from older versions SHALL still import.

#### Scenario: Exporting a trip with passports
- **WHEN** a user exports a trip that has travel documents
- **THEN** the file has no passport detail or file address, and the app says that travel documents are not included

#### Scenario: Importing an older file
- **WHEN** a user imports a file without countries
- **THEN** the trip is imported and its countries are worked out
