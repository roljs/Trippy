# group-logistics Specification

## ADDED Requirements

### Requirement: Logistics of all trips in one place
The system SHALL give the coordinators of a group one place with the views Overview, Travel, Stays and Days over all its trips. Other members SHALL NOT have it.

#### Scenario: Phone and computer
- **WHEN** a coordinator opens Logistics
- **THEN** a viewport narrower than 600dp shows stacked lists without horizontal page scrolling, and a wide window shows Overview as a table with one row per trip

#### Scenario: Trip that is not coordinated
- **WHEN** a trip's owner has not opted in
- **THEN** only its shared plans appear, it is marked as `Shared plans only`, and nothing is reported as missing

#### Scenario: Self-managed group
- **WHEN** the owner of a self-managed group opens Logistics
- **THEN** it shows the shared plans of all parties, and everything of parties that opted in

### Requirement: What is missing
The system SHALL list for each coordinated trip what is missing: a way there, a way home, nights without a stay, bookings without a reference, and activities that are only planned, the most important first. It SHALL report nothing for trips that are over or not fully loaded.

#### Scenario: Nights without a stay
- **WHEN** Maya's trip has no stay from May 13 to 15
- **THEN** Overview shows two nights without a stay for Maya, and tapping it opens Maya's trip where a stay can be added

#### Scenario: Offline
- **WHEN** a trip could not be loaded
- **THEN** Overview says so and does not call its plans missing

### Requirement: Travel follows each traveler's own journey
The system SHALL sort travel between towns or countries by each trip's own journey: `Getting there` is all travel before the first stay, `Going home` all travel after the last stay, and `In between` everything else. The dates and countries of the group SHALL NOT decide this. Local rides and airport transfers SHALL NOT be listed.

#### Scenario: Joining in another country
- **WHEN** the group starts in Bangkok on Nov 6 and Leo flies to Siem Reap on Nov 10 as the first travel of Leo's trip
- **THEN** Leo's flight is under `Getting there` and says where Leo joins, while the others' flight to Siem Reap that day is under `In between`

#### Scenario: Leaving early
- **WHEN** Maya's last flight leaves two days before everybody else's
- **THEN** it is under `Going home` and says that Maya leaves early

#### Scenario: Connecting flights
- **WHEN** a traveler flies JFK to Doha to Bangkok with less than 24 hours and no stay in between
- **THEN** both flights are one way under `Getting there`

#### Scenario: Overnight flight or night train
- **WHEN** a traveler spends the night on a plane or night train
- **THEN** it does not count as a stay

### Requirement: Correcting the sorting
The system SHALL let coordinators move travel of one traveler to another section, and mark a missing way there or way home as not needed.

#### Scenario: Two nights on the way
- **WHEN** Priya stays two nights in Doha on the way to Bangkok and the coordinator puts the second flight under `Getting there`
- **THEN** it stays there for Priya and nothing changes for other travelers

#### Scenario: One-way trip
- **WHEN** the coordinator marks Leo's way home as not needed
- **THEN** it is no longer reported as missing

### Requirement: Same plans are shown once
The system SHALL show the same flight, stay or activity of several trips as one entry with the travelers it applies to, and SHALL list travelers without a stay for a night.

#### Scenario: Same flight
- **WHEN** Kim's and Maya's trips have the same flight number and departure time
- **THEN** Travel shows one entry with both names

#### Scenario: Who sleeps where
- **WHEN** travelers are in two hotels on the same nights
- **THEN** Stays shows both hotels under these nights with the names in each

### Requirement: Opening an item in a traveler's trip
The system SHALL ask whose trip to open when an entry applies to several trips, showing what differs between them, and SHALL then open that item in the chosen trip. With one trip it SHALL open directly. Going back SHALL return to the same place in Logistics.

#### Scenario: Several travelers on one flight
- **WHEN** a coordinator taps a flight of Kim & Jo and Maya and picks Maya
- **THEN** that flight opens in Maya's trip, marked as Maya's

#### Scenario: One traveler
- **WHEN** a coordinator taps a hotel that only Priya has
- **THEN** it opens in Priya's trip without asking

#### Scenario: Trip that is not coordinated
- **WHEN** a coordinator picks a party that has not opted in
- **THEN** the item opens for reading only
