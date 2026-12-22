# Spec Delta

## ADDED Requirements

### Requirement: Test trip planned by the assistant
After connecting, the system SHALL offer ready-made requests for a test trip with activities for each day, show each plan as it arrives, then offer requests for a change and highlight what changed. At the end it SHALL offer to keep or delete the test trip.

#### Scenario: Carrying a request to the assistant
- **WHEN** a step needs the user to paste something in the assistant
- **THEN** Trippy says before copying that the user copies here, switches to the assistant, pastes and sends it, and switches back, and after copying it marks the current step, names the app to switch to, and offers to copy again

#### Scenario: Assistant app cannot be opened
- **WHEN** Trippy cannot open the assistant's app
- **THEN** the steps still tell the user to switch there themselves, and nothing suggests that Trippy sent the request

#### Scenario: Watch the trip appear
- **WHEN** the user copies the request into the assistant and returns to Trippy
- **THEN** the trip and its plans appear one by one without reloading, and lead to the trip's Day screen

#### Scenario: Ask for a change
- **WHEN** the assistant moves two activities and replaces one while the day is open
- **THEN** the day changes within a few seconds, the three activities are outlined, and a message names the assistant and what changed

#### Scenario: Assistant stops halfway
- **WHEN** no new plan arrives for two minutes and the trip is incomplete
- **THEN** the system offers a follow-up request to copy and lets the user continue with what is there

### Requirement: Favor the assistant the user already has
The system SHALL list assistant apps found on the device before all others, where the device allows looking for them, and SHALL NOT store or send which apps are installed. It SHALL NOT suggest installing another assistant unless the user says they have none.

#### Scenario: One assistant is installed
- **WHEN** a user with the Claude app opens the list of assistants on Android
- **THEN** Claude is listed first under `On this phone`, and no other app is advertised

#### Scenario: Nothing can be recognized
- **WHEN** the list opens on the Web or no known app is found
- **THEN** all assistants are listed for the user to pick, with `I don't have one yet` at the top

### Requirement: Suggestions for users without an assistant
For users without an assistant, the system SHALL suggest at most two that are available in their country, state before installing what each needs (such as a paid plan or minimum age), link to its official store page, and continue at the connecting step when the user returns.

#### Scenario: Install and come back
- **WHEN** a user chooses `Get Muse`, installs it and opens Trippy again
- **THEN** Trippy offers to connect Muse without asking again which assistant it is

#### Scenario: Suggested app is not offered in the country
- **WHEN** a user in Germany says they have no assistant
- **THEN** only assistants available there are suggested

#### Scenario: On a computer
- **WHEN** the suggestions open on a desktop browser
- **THEN** each also shows a code that opens the store page on a phone

### Requirement: Connected assistants in Settings
Settings SHALL list each connected assistant with when it was connected and last used, let the user disconnect it after confirmation, and offer to connect another.

#### Scenario: Find an old connection
- **WHEN** a user opens the connected assistants on a phone
- **THEN** each shows its name, date and last use, with `Disconnect` next to it

## MODIFIED Requirements

### Requirement: Non-intrusive first-time Welcome Tour
The system SHALL offer an optional tour by hand with five small tasks in a sample trip (find a booking, plan a dinner, add a flight, switch and invite, join a group). Tasks can be done in any order, never change the user's own trips, and can be ended at any time. The tour SHALL be available again from Settings.

#### Scenario: First-time user dismisses or completes Welcome Tour
- **WHEN** a new user skips, completes, or ends the tour
- **THEN** the system remembers this and does not offer the tour on its own again

#### Scenario: Revisit Welcome Tour from Settings
- **WHEN** any user chooses `Show me around` in Settings
- **THEN** the tour opens with the tasks that were done marked as such

### Requirement: AI-first value introduction for all new users
On first start after sign-in, the system SHALL explain that Trippy works best with an AI assistant and offer three choices: plan a trip with the user's AI (recommended), be shown around by hand, or skip. Each flow SHALL be leavable at any step, and an unfinished assistant flow SHALL be offered again by one dismissible card.

#### Scenario: Organic new user installs Trippy without an invite link
- **WHEN** a new user signs into Trippy for the first time without an invite code
- **THEN** the three choices appear once, and skipping leads straight into the app

#### Scenario: Continue later
- **WHEN** a user leaves the assistant flow after connecting and opens Trippy again
- **THEN** a card offers the next step and disappears for good when closed

### Requirement: Standalone Guided MCP and Gmail Connection Wizard
The system SHALL connect an assistant after one question, which one the user has, using the shortest way it supports: a link with everything filled in, one address to paste, or one message to paste. It SHALL say when an assistant or plan is not supported, notice the connection by itself, and be available at any time from Settings. After the test trip it SHALL suggest bringing in bookings from Gmail.

#### Scenario: Complete MCP Setup Wizard with live verification on mobile or desktop
- **WHEN** a user picks an assistant, follows the steps shown and chooses `Allow`
- **THEN** the flow moves on by itself, names the connected assistant, and never showed or asked for a key

#### Scenario: Nothing arrives
- **WHEN** no connection is made within two minutes
- **THEN** the flow keeps waiting and shows the likely causes, including another account and assistants that can only be set up on a computer

#### Scenario: Continue on a computer
- **WHEN** a user on a phone (< 600dp) chooses to continue on a computer
- **THEN** a short address and a code to scan are shown, and the phone moves on when the connection is made there
