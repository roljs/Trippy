# Proposal: Seamless Group Invite Onboarding and Guided MCP Setup Wizard

## Why

Trippy is designed to shine when paired with a conversational AI assistant (and companion connectors like Gmail that hold flight and hotel confirmations), yet today setting up MCP requires technical familiarity with Settings, Personal Access Tokens, and manual endpoint URLs. Similarly, inviting a non-user friend into a Group Trip requires manually sharing an app link and typing a join code separately, creating friction right at first contact.

## What Changes

- **Clickable Group Invite Deep Links (`/join/<code>`)**: Enable sharing a clickable Group Invite Link that renders a pre-sign-in Group Trip preview on Web (title, dates, host party, member count via `/group_invites/{code}`), guides installation of Trippy on mobile (Android App Links / PWA) or immediate Web continuation, and carries the invite code seamlessly through Sign-In into joining the Group Trip.
- **Unified AI-First New User Onboarding (Invited & Organic)**: After joining a group (or signing in as an organic new user), guide new users through the Quick Trippy Tour followed by a plain-language introduction explaining why Trippy is designed to be used alongside an AI assistant via MCP—and why connecting companion MCPs like **Gmail** unlocks automatic extraction of travel confirmations.
- **Standalone Hand-Holding MCP Connection Wizard (Anytime via Settings)**: Provide a step-by-step wizard invocable both at the end of onboarding and anytime from Settings:
  1. Select preferred AI assistant (`ChatGPT`, `Gemini`, `Claude`, `Grok`, `Antigravity / Cursor`, or `Other`).
  2. Automatically generate a named Personal Access Token (PAT) in one tap.
  3. Follow assistant-specific visual setup steps with 1-tap endpoint copy.
  4. Review a tailored suggestion and tip for also connecting **Gmail** in that assistant to import trip confirmation emails.
  5. Run a guided connection test with a 1-tap copyable prompt and **live automatic verification** once the MCP server records the first call on that PAT.
- **Live MCP Connection Verification Ping**: Update the Trippy MCP Server to stamp `lastUsedAt` on `/mcp_api_keys/{keyHash}` upon authenticated requests so the Flutter wizard listens in real time and confirms success automatically.
- **Out of Scope**: Group Trip core collaboration mechanics (handled by `group-trip-collaboration`), building a custom Gmail OAuth parser inside Trippy itself (delegated to the user's AI assistant + Gmail MCP/connector), Travel Wallet UI (`travel-wallet-and-trip-stages`), and Photo Hub (`group-photo-sharing`).

## Capabilities

### Modified Capabilities
- `onboarding-and-settings`: Adds deep-link Group Invite onboarding flow (install guidance, preview, auto-join, tour), unified organic new-user AI/MCP onboarding, and the standalone Guided MCP + Gmail Setup Wizard accessible anytime from Settings.
- `mcp-integration`: Adds `lastUsedAt` timestamp stamping on `/mcp_api_keys/{keyHash}` during authenticated MCP requests to power real-time connection verification in the setup wizard.

## Impact

- **Platforms**: Web (Firebase Hosting rewrite for `/join/*` deep-link routes, PWA install prompt), Android (Android App Links / `.well-known/assetlinks.json` + Play Store / APK install handoff preserving invite code), and Desktop.
- **Firestore Schema & Rules (Non-Breaking Additive)**: Adds optional `lastUsedAt` timestamp field on `/mcp_api_keys/{keyHash}` (read by owning user, written by MCP server); consumes `/group_invites/{code}` introduced in `group-trip-collaboration`.
- **MCP Server**: Updates `TrippyMcpService` / `FirestoreRestClient` (`lib/mcp/`) to update `lastUsedAt` on PAT authentication (requires Cloud Run redeployment on implementation).
- **Offline**: Onboarding and MCP Wizard require network connectivity to generate PATs and verify live MCP calls; clearly communicates offline status if opened without internet.
