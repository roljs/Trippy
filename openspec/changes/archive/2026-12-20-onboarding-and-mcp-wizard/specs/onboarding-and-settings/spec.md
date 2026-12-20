# Spec Delta: Onboarding and Settings

## ADDED Requirements

### Requirement: Seamless deep-link Group Invite onboarding flow
The system SHALL support clickable Group Invite Links (`/join/<groupCode>`) that display a safe preview of the Group Trip before sign-in, guide users without Trippy through installing the app on their device or continuing on Web while preserving the invite code, join them into the Group Trip after authentication, and transition smoothly into the Quick Tour and Guided MCP Setup Wizard.

#### Scenario: New user opens a Group Invite Link without Trippy installed
- **WHEN** a user without Trippy opens a Group Invite Link in a mobile or desktop browser
- **THEN** the system displays the Group Trip preview (title, dates, host party name, participant count), offers guided device installation or immediate Web launch while preserving the invite code, joins their new or selected Party Trip to the group after sign-in, and launches the Quick Tour followed by the optional MCP Setup Wizard

#### Scenario: Existing user with Trippy installed taps a Group Invite Link
- **WHEN** a signed-in user with Trippy installed opens a Group Invite Link on Android or Web
- **THEN** the app opens directly to the Join Group Trip confirmation dialog prefilled with that Group Trip's preview and invite code

### Requirement: AI-first value introduction for all new users
The system SHALL present all first-time users (both invited and organic installs) with a clear, non-intrusive onboarding step explaining that Trippy is designed to work alongside a conversational AI assistant via MCP and highlighting relevant companion connectors—specifically Gmail—for pulling flight, hotel, and booking confirmations directly into Trippy.

#### Scenario: Organic new user installs Trippy without an invite link
- **WHEN** a new user signs into Trippy for the first time without an invite code
- **THEN** the system offers the Quick Trippy Tour followed by the AI + MCP & Gmail value introduction and an option to launch the Guided MCP Setup Wizard or skip for later

### Requirement: Standalone Guided MCP and Gmail Connection Wizard
The system SHALL provide a step-by-step Guided MCP Setup Wizard invocable both during onboarding and anytime from Settings that lets users pick their preferred AI assistant, automatically generates a named PAT, displays tailored connection steps and Gmail companion guidance, and verifies the live connection with a guided test prompt.

#### Scenario: Complete MCP Setup Wizard with live verification on mobile or desktop
- **WHEN** a user launches the MCP Setup Wizard, selects an AI assistant (such as Claude, Gemini, ChatGPT, or Grok), taps Generate & Copy Setup Link, follows the assistant steps (plus optional Gmail connector tip), and runs the provided test prompt in their assistant
- **THEN** the wizard automatically detects the authenticated MCP ping via real-time status updates and displays a confirmed `Connection Verified!` completion state
