# mcp-integration Specification

## ADDED Requirements

### Requirement: Assistants can add travel documents
The system SHALL let an MCP client that may change a trip add, change and remove its passports, visas and other travel documents with their details, countries and files, and SHALL let it do the same with passports in the user's own account.

#### Scenario: Adding a visa
- **WHEN** an assistant adds a visa for Maya and Cambodia with an end date and then uploads the PDF
- **THEN** it appears under Cambodia in Maya's Docs, marked as added by an assistant

#### Scenario: Coordinator adds a passport
- **WHEN** a coordinator's assistant adds a passport for Leo, who has not joined
- **THEN** it is in Leo's trip only, and in nobody's account

#### Scenario: Traveler is not clear
- **WHEN** a trip has two travelers and the assistant does not say whom a passport is for
- **THEN** nothing is added and the answer lists the travelers

#### Scenario: Viewer or read-only connection
- **WHEN** the user is a Viewer of the trip or the assistant may only read
- **THEN** the request is refused and no file is stored

### Requirement: Assistants see status, not passport details
The system SHALL tell MCP clients which travel documents exist, for which countries and until when, and what is missing. It SHALL NOT return passport numbers, birth dates, files or addresses of files.

#### Scenario: Asking what is missing
- **WHEN** a coordinator's assistant asks what is missing for a trip
- **THEN** the answer names the missing visas and passports that end too soon, without passport numbers

### Requirement: Assistants can choose passports
The system SHALL let an assistant use a passport of the user's own account for one or all countries of a trip, and SHALL answer who can open it there. If anybody besides the user can, it SHALL take effect only after the user confirms it in Trippy.

#### Scenario: Different passports
- **WHEN** Jo asks to use the Portuguese passport for Thailand and the US one elsewhere, in a trip that Kim can edit
- **THEN** the answer names Kim and has a link, and the passports are in the trip once Jo confirms there

#### Scenario: Passport marked as an attachment
- **WHEN** an assistant uploads a file to a trip with the category ID / Passport
- **THEN** it is stored as a travel document without a link, and not as an attachment

#### Scenario: Passport of somebody else
- **WHEN** a coordinator's assistant asks for passports in Jo's account
- **THEN** the request is refused, and only passports already used in the trip are listed

### Requirement: Assistants can set what a country needs
The system SHALL let assistants of users who can edit the trip or coordinate the group set visa needs by nationality, exceptions, validity and other documents, with a source. The system SHALL mark these as set by an assistant until a person confirms them.

#### Scenario: Assistant looked up a rule
- **WHEN** an assistant sets that US passports need a visa for Vietnam and gives a source
- **THEN** the need is used for checking, and people see that an assistant set it, its source, and a way to confirm it

### Requirement: Assistants can read Countries and Documents
The system SHALL give assistants of coordinators the same results as Countries and Documents in the app, for each traveler and country.

#### Scenario: Who needs what
- **WHEN** a coordinator asks which visas are still missing for the group
- **THEN** the answer lists travelers and countries as in Countries, with the trip to add each to

### Requirement: Assistants can set countries
The system SHALL let assistants set the main country and other countries of a day by name or code from the fixed list, and SHALL keep accepting calls that only give place names.

#### Scenario: Unknown country
- **WHEN** an assistant sets a main country that is not in the list
- **THEN** nothing changes and the answer suggests close matches

#### Scenario: Older call
- **WHEN** an assistant sets only place names for a day
- **THEN** the places change and the day's main country stays
