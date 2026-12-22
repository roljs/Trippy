# Spec Delta

## Purpose

Makes every Trippy screen look, read and behave as one product by defining the consistency, theming, accessibility and feedback rules that all screens follow.

## ADDED Requirements

### Requirement: One visual language on every screen
The system SHALL use one shared set of colors, text styles, spacing, corner shapes and icons, so that elements with the same purpose look the same on every screen, sheet and dialog.

#### Scenario: Compare the same element on two tabs
- **WHEN** a user moves between Flights, Stays and Activities
- **THEN** cards, chips, menus and buttons with the same purpose have the same shape, size, text style and position, and differ only in content and category color

#### Scenario: Category color has one meaning
- **WHEN** a flight, stay, transport, dining, attraction or entertainment item appears on any screen
- **THEN** it has the same category color and icon everywhere, and that color is not used for general actions such as add or save

### Requirement: One form field style
The system SHALL show each form field with its label inside the field, small and less prominent, above the entered value, which stands out. The label SHALL stay visible when the field is empty, focused or filled.

#### Scenario: Scan a filled form
- **WHEN** a user opens an editor for an existing item
- **THEN** each value stands out from its label, and fields with a list, place, date or time show a matching icon at the end

#### Scenario: Invalid value
- **WHEN** a value is missing or invalid
- **THEN** the field is marked, and a sentence below it says how to fix it

### Requirement: One clear primary action
The system SHALL show at most one primary-styled action per screen, sheet or dialog. Destructive actions SHALL have their own style, SHALL NOT look like the primary action outside their confirmation, and SHALL ask for confirmation naming what is affected. Their color SHALL be muted, and always come with a word or icon.

#### Scenario: Look for the main action in a sheet
- **WHEN** a user opens any add or edit sheet
- **THEN** exactly one button has the primary style, it is in the same place in every sheet, and it stays visible while the content scrolls

#### Scenario: Delete an item
- **WHEN** an Owner or Editor chooses to delete an item
- **THEN** a confirmation names the item and anything deleted with it, and offers a destructive-styled delete button and a cancel button

### Requirement: Consistent sheets and dialogs
The system SHALL open item editors as bottom sheets on viewports under 600dp and as centered or side panels on wider ones, and SHALL use dialogs only for short questions and confirmations. All of them SHALL share the same title, close and action placement.

#### Scenario: Open an editor on a phone
- **WHEN** a user opens a flight, stay, activity or trip editor on a viewport under 600dp
- **THEN** it opens as a bottom sheet with title and close button at the top, the primary action at the bottom, and content clear of the system bars and the keyboard

#### Scenario: Open an editor on a desktop
- **WHEN** a user opens the same editor on a viewport of 600dp or more
- **THEN** it opens in a panel of limited width instead of stretching across the window

#### Scenario: Close with unsaved changes
- **WHEN** a user closes an editor that has unsaved changes
- **THEN** the system asks whether to discard them before closing

### Requirement: Light and dark theme
The system SHALL provide a light and a dark theme covering every screen, sheet and dialog, and SHALL follow the theme of the device unless the user chose one.

#### Scenario: Device uses a dark theme
- **WHEN** a user whose device uses a dark theme opens Trippy without having chosen a theme
- **THEN** every screen has dark surfaces and readable text, and city and category colors can still be told apart

### Requirement: Readable text and contrast
The system SHALL show text at 12 logical pixels or larger, with a contrast of at least 4.5:1 for normal text and 3:1 for large text and meaningful icons, in both themes.

#### Scenario: Read secondary details
- **WHEN** a card shows secondary details such as times, codes or counts
- **THEN** they meet the size and contrast minimums on the background they are on

#### Scenario: Enlarged text on a phone
- **WHEN** a user sets the device text size to 200% and opens any main screen on a viewport under 600dp
- **THEN** no text overlaps, every action can still be reached, and shortened text can be read in full on the item's detail

### Requirement: Accessible controls
The system SHALL give every control a touch target of at least 48x48dp on touch devices, a name for screen readers, and a visible focus indicator for keyboard use. Information SHALL NOT be given by color alone.

#### Scenario: Use a screen reader
- **WHEN** a screen reader user moves through a main screen
- **THEN** each control is announced with its name and state, and each card with its type, title and time

#### Scenario: Use only the keyboard on Web
- **WHEN** a user moves through a main screen or an editor with the Tab key
- **THEN** focus follows the visual order, is always visible, and Enter or Space activates the focused control

#### Scenario: Reschedule without dragging
- **WHEN** an Editor or Owner cannot drag an activity on the timeline
- **THEN** its times can be changed to the same result in the activity editor

### Requirement: Helpful empty, loading and error states
The system SHALL show a specific state when a screen has no content, is loading, or failed to load. Each empty state SHALL say what belongs there and offer the next step the user's role allows.

#### Scenario: Trip has no activities yet
- **WHEN** an Owner or Editor opens Activities on a trip without activities and without filters
- **THEN** the screen says that there are none yet and offers to add the first one

#### Scenario: Filters hide everything
- **WHEN** filters or a search match nothing although the trip has activities
- **THEN** the screen says that nothing matches and offers to clear the filters

#### Scenario: Viewer opens an empty screen
- **WHEN** a Viewer opens a screen without content
- **THEN** the screen explains that it is empty and shows no add action

#### Scenario: Content fails to load
- **WHEN** a screen cannot load and has no saved content to show
- **THEN** it says so in plain words and offers to try again

### Requirement: Consistent feedback
The system SHALL confirm completed actions with one brief message style that never covers the add button or navigation, and SHALL show errors as plain sentences that say what to do next.

#### Scenario: Save an item
- **WHEN** a user saves an item
- **THEN** the button shows progress, cannot be pressed twice, and a brief message confirms the result

#### Scenario: An action fails
- **WHEN** an action fails
- **THEN** the message says what did not work and what to do next, without technical error text, and entered data is kept

### Requirement: Calm motion
The system SHALL use short, consistent transitions, and SHALL leave out nonessential motion when the device asks for reduced motion.

#### Scenario: Device asks for reduced motion
- **WHEN** a user whose device is set to reduce motion switches screens or opens a sheet
- **THEN** the change happens without sliding or scaling animation
