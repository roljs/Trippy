# travel-documents Specification

## ADDED Requirements

### Requirement: Passports in the account
The system SHALL let a signed-in user keep passports in their account, for themselves and for people they look after, with a picture or PDF, full name, nationality, issuing country, number, birth date, and issue and end date. A person SHALL be able to have several. Only the user SHALL be able to read them.

#### Scenario: Where to find them
- **WHEN** a user opens the account menu or Settings
- **THEN** `Passports` lists their passports by person, with end dates, and marks those that end within six months

#### Scenario: Another member of a trip
- **WHEN** someone who shares a trip with the user looks for their passports
- **THEN** they can read only a passport that the user chose to use in that trip

#### Scenario: Guest
- **WHEN** a user without an account opens `Passports`
- **THEN** they are asked to sign in first

### Requirement: Using a passport in a trip
The system SHALL let a traveler choose for each country of a trip one of their account's passports, or add one for that trip only. It SHALL offer to use the same passport for all countries, and SHALL say who can then open it.

#### Scenario: One passport for the trip
- **WHEN** a traveler joins a trip and has one passport in their account
- **THEN** the app asks once whether to use it, and shares nothing before they agree

#### Scenario: Two passports
- **WHEN** Jo chooses the Portuguese passport for Thailand and the US passport for Vietnam
- **THEN** each country shows its own passport, and the visa needed follows that passport's nationality

#### Scenario: Only for this trip
- **WHEN** a coordinator adds a passport for a traveler who has not joined
- **THEN** it is kept in that trip only

### Requirement: Replacing or removing a passport
The system SHALL show in which trips a passport of the account is used, and SHALL offer to update or remove it in trips that are not over.

#### Scenario: New passport
- **WHEN** a user replaces a passport that is used in a coming trip and agrees to update it
- **THEN** that trip has the new passport, and past trips are unchanged

#### Scenario: Keep it in the trip
- **WHEN** a user removes a passport and chooses to leave it in a trip
- **THEN** the trip keeps its copy and the account does not have it any more

#### Scenario: Taking it back
- **WHEN** a traveler, whatever their role, removes their passport from a trip or leaves the trip
- **THEN** the trip no longer has its picture or details, and the account keeps the passport

#### Scenario: Someone new gets access
- **WHEN** a co-manager or Editor is added to a trip that has Leo's passport
- **THEN** Leo sees once in the trip that this person can now open it

### Requirement: Docs tab of a trip
The system SHALL show a `Docs` tab in Plans that lists by country the passport used and the other travel documents, what is missing, and documents for the whole trip. If a trip has several travelers, it SHALL show one at a time.

#### Scenario: Phone
- **WHEN** a user opens Plans on a viewport 360dp wide
- **THEN** `Flights`, `Stays`, `Activities` and `Docs` fit on one line

#### Scenario: Adding a visa
- **WHEN** an Editor adds a visa for Cambodia with a file and an end date
- **THEN** it appears under Cambodia for that traveler and no longer counts as missing

#### Scenario: Document of another kind
- **WHEN** a user adds a document and types the name `Vaccination card` for two countries
- **THEN** it appears under both countries

### Requirement: Who can open travel documents
The system SHALL let only the Owner and Editors of a trip, including its coordinators, and the traveler a document is for see travel documents. Other travelers of the group SHALL NOT see them or whether they exist. Pictures, passport numbers and birth dates SHALL only be given out after checking access at that moment, and SHALL never have a link that works by itself.

#### Scenario: Another party of the group
- **WHEN** a member of another party opens the group or a shared trip
- **THEN** no travel document, detail or missing document of that trip is available to them

#### Scenario: Viewer
- **WHEN** a Viewer who is not the traveler opens the trip
- **THEN** Docs says that only Editors can see travel documents

#### Scenario: Access ends
- **WHEN** a person leaves or is removed from a trip, or stops being a co-manager
- **THEN** they can no longer open its travel documents, also with an address they saved before, and copies saved on their phone are removed once it is online

#### Scenario: Storage is asked directly
- **WHEN** anyone, also the Owner, asks the file storage for a travel document or a link to it
- **THEN** it is refused

### Requirement: Visa needs are set by people
The system SHALL let Owners, Editors and coordinators set for each country and nationality whether a visa is needed, how long a passport must be valid, and which other documents are needed, with exceptions for one traveler. It SHALL say that it does not know the official rules.

#### Scenario: Not set
- **WHEN** nobody has set whether Canadians need a visa for Vietnam
- **THEN** Leo's visa is shown as not set, and not as complete

#### Scenario: Set by the coordinator
- **WHEN** a coordinator sets that US passports need a visa for Vietnam
- **THEN** it applies to every coordinated trip whose traveler uses a US passport there

#### Scenario: Set by an assistant
- **WHEN** an assistant set a visa need
- **THEN** it shows that an assistant set it and its source, until a person confirms it

#### Scenario: Own country
- **WHEN** a trip visits the country of the passport used there
- **THEN** no visa is asked for

### Requirement: Checking validity
The system SHALL report a passport that ends before the last day in a country plus the time set for it, and a visa that ends before the last day there.

#### Scenario: Passport ends too soon
- **WHEN** Vietnam asks for six months after leaving on Nov 20, 2027 and the passport ends on Mar 2, 2028
- **THEN** the passport is marked as ending too soon, with the date it must be valid until

### Requirement: Reading details from a picture
On Android phones, the system SHALL fill in passport details from a picture of its photo page on the device, without sending the picture to a service for reading, and SHALL ask the user to check them before saving. Typing them SHALL always be possible.

#### Scenario: Clear picture
- **WHEN** a user takes a clear picture of a passport's photo page on an Android phone
- **THEN** name, nationality, issuing country, number, birth date and end date are filled in for checking

#### Scenario: Unreadable picture
- **WHEN** the lines at the bottom cannot be read or do not pass their check digits
- **THEN** the picture is kept, no detail is guessed, and the user types them

#### Scenario: Web and iPhone
- **WHEN** a user adds a passport on the web or an iPhone
- **THEN** they add a picture or PDF and type the details

### Requirement: Moving and removing travel documents
The system SHALL offer to move existing attachments marked as Visa or ID / Passport to Docs, and SHALL put new ones there. It SHALL remove passports from a trip 30 days after it ends, and SHALL say so in Docs.

#### Scenario: Moving an old attachment
- **WHEN** an Editor accepts moving a passport picture
- **THEN** it is in Docs, and its earlier link stops working

#### Scenario: Trip is over
- **WHEN** a trip ended 30 days ago
- **THEN** its passports, with pictures and details, are gone from the trip, and passports in accounts are unchanged

#### Scenario: Trip is moved to later dates
- **WHEN** the end of a trip is changed to a later day
- **THEN** its passports stay until 30 days after the new end

#### Scenario: Account is deleted
- **WHEN** a user deletes their account
- **THEN** their passports, the pictures, and all travel documents that are for them in any trip are deleted

### Requirement: Travel documents offline
On phones, the system SHALL keep the travel documents of a saved trip available offline, encrypted and left out of device backups, and SHALL remove them when the user signs out or clears offline files. On the web it SHALL NOT keep passport pictures, numbers or birth dates on the device.

#### Scenario: At the border without a connection
- **WHEN** a traveler opens Docs offline on a phone in a trip that was saved
- **THEN** passports and visas open

#### Scenario: Sign out
- **WHEN** the user signs out
- **THEN** no saved file, number or birth date is left on the device

#### Scenario: Shared computer
- **WHEN** a user opens a passport in a browser and closes it
- **THEN** its picture, number and birth date are not kept in the browser
