# Tasks: Seamless Group Invite Onboarding and Guided MCP Setup Wizard

## 1. Deep-Link Routing and Pre-Sign-In Group Invite Preview

- [x] 1.1 Configure `/join/*` URL parsing in Flutter startup (`pendingGroupInviteCodeProvider`), Firebase Hosting rewrites, Android App Links (`AndroidManifest.xml`), and `web/.well-known/assetlinks.json`; verify route parsing unit tests and `flutter analyze`
- [x] 1.2 Build `GroupInviteLandingScreen` displaying safe `/group_invites/{code}` preview metadata before sign-in with guided app install / Web continuation and invite code handoff into `AuthGate` and the Join Group Trip dialog; verify with widget tests on mobile (< 600dp) and desktop viewports

## 2. Live MCP Verification Ping (`lastUsedAt`)

- [x] 2.1 Update `lib/mcp/trippy_mcp_service.dart` and `lib/mcp/firestore_rest_client.dart` to asynchronously stamp `lastUsedAt` on `/mcp_api_keys/{keyHash}` on PAT authentication (immediate on first use, throttled thereafter), and update `firestore.rules` (via `firestore-rules-author`); verify with `test/mcp/trippy_mcp_server_test.dart`

## 3. AI-First Onboarding Flow and Standalone Guided MCP + Gmail Wizard

- [x] 3.1 Enhance `WelcomeTourDialog` and first-time onboarding controller to guide both invited and organic new users through the Quick Tour, the plain-English AI + MCP & Gmail value introduction, and optional launch into the MCP Setup Wizard; verify with widget tests in `test/views/onboarding_flow_test.dart`
- [x] 3.2 Build `McpSetupWizardScreen` / dialog (invocable from onboarding and `SettingsScreen`) supporting assistant selection (ChatGPT, Gemini, Claude, Grok, Antigravity/Cursor, Other), 1-tap auto-PAT creation, tailored instructions, Gmail companion guidance, 1-tap copyable test prompt, and real-time `lastUsedAt` Firestore verification badge; verify with widget tests covering offline state, live verification transition, and mobile (< 600dp) layout
- [x] 3.3 Run full `flutter analyze` and `flutter test` suite to verify zero regressions
