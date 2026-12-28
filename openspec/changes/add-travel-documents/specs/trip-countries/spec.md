# trip-countries Specification

## ADDED Requirements

### Requirement: Every day has a main country
The system SHALL give each day of a trip one main country from a fixed list of the world's countries. Users who can edit the trip SHALL be able to change it, but not to replace it with free text.

#### Scenario: Choosing a country
- **WHEN** an Editor opens the places of a day and searches for `vi`
- **THEN** countries that match are offered, those already in the trip first, and only a country from the list can be chosen

#### Scenario: The same country for the next days
- **WHEN** an Editor sets Vietnam for a day and applies it to the next days too
- **THEN** the following days change until the day where the old country ended

#### Scenario: Viewer
- **WHEN** a Viewer opens the places of a day
- **THEN** they see them and cannot change them

### Requirement: Other places of a day
The system SHALL let users add more countries from the list, and any other place name, to a day.

#### Scenario: Border crossing
- **WHEN** a day has the main country Cambodia and Thailand is added from the list
- **THEN** both countries count as visited that day

#### Scenario: Free name
- **WHEN** a user adds `Siem Reap`
- **THEN** it is shown as a place of the day and does not count as a country

### Requirement: Countries for existing trips
The system SHALL work out the main country of days that have none from stays, travel and existing places, and SHALL ask an Owner or Editor once to check the result. Existing place names SHALL be kept.

#### Scenario: Checking once
- **WHEN** an Editor opens a trip made before countries existed
- **THEN** the app offers a list of countries with their dates, marks days it could not work out, and does not ask again after it is confirmed

#### Scenario: Opened by a Viewer or offline
- **WHEN** a Viewer or an offline user opens such a trip
- **THEN** the countries that were worked out are shown and nothing is changed

### Requirement: Countries of a trip
The system SHALL derive the countries of a trip with their dates from its days. A layover SHALL NOT count as a visit unless it is added.

#### Scenario: Layover
- **WHEN** a traveler changes planes in Doha for three hours
- **THEN** Qatar is not among the trip's countries

#### Scenario: Returning to a country
- **WHEN** a trip visits Thailand, then Laos, then Thailand
- **THEN** Thailand is listed once with both periods
