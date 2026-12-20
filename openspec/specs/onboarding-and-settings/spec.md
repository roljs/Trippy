# Onboarding and Settings

## Purpose

Guides first-time users through Trippy's core capabilities with a non-intrusive interactive welcome tour and provides a centralized Settings screen for profile, Home location, AI tokens, offline storage, and live app version info.

## Requirements

### Requirement: Non-intrusive first-time Welcome Tour
The system SHALL present an optional, skippable 5-step interactive Welcome Tour covering Day Planner, Itinerary & Maps, Stays & Flights, AI & MCP integration, and Offline Travel, surfaced via a dismissible banner on the Day Planner for first-time users, persisted upon skip or completion, and re-visitable anytime from Settings.

#### Scenario: First-time user dismisses or completes Welcome Tour
- **WHEN** a new user skips, completes, or dismisses the Welcome Tour banner on the Day Planner
- **THEN** the system persists the completion flag so the banner does not reappear on subsequent launches

#### Scenario: Revisit Welcome Tour from Settings
- **WHEN** any user taps the Welcome Guide & Tour action in Settings
- **THEN** the system relaunches the 5-step interactive Welcome Tour dialog

### Requirement: Centralized Settings screen with dynamic app version
The system SHALL provide an app-level Settings screen accessible from the User Account menu containing profile/auth controls, Home location configuration, Personal Access Token management, Offline Travel Storage controls, Welcome Tour relaunch, and an About card dynamically displaying the live platform version and build number.

#### Scenario: Inspect live app version in Settings
- **WHEN** a user opens Settings and views the About card
- **THEN** the card displays the live version and build number loaded from platform package metadata with a fallback constant if unavailable
