# Spec Delta

## ADDED Requirements

### Requirement: Theme choice
The system SHALL let users choose `System`, `Light` or `Dark` in Settings, defaulting to `System`, apply the choice at once, and remember it on that device, including offline and after the offline file cache is cleared.

#### Scenario: Choose the dark theme
- **WHEN** a user on a device with a light theme selects `Dark` and restarts the app
- **THEN** Trippy changes to the dark theme immediately and opens in it after the restart

## MODIFIED Requirements

### Requirement: Centralized Settings screen with dynamic app version
The system SHALL provide an app-level Settings screen accessible from the User Account menu containing profile/auth controls, theme choice, Home location configuration, Personal Access Token management, Offline Travel Storage controls, Welcome Tour relaunch, and an About card dynamically displaying the live platform version and build number.

#### Scenario: Inspect live app version in Settings
- **WHEN** a user opens Settings and views the About card
- **THEN** the card displays the live version and build number loaded from platform package metadata with a fallback constant if unavailable

#### Scenario: Find a setting on a phone
- **WHEN** a user opens Settings on a mobile viewport (< 600dp)
- **THEN** settings are in labeled groups with everyday settings before access tokens, and technical details such as the user ID are only shown in the account details
