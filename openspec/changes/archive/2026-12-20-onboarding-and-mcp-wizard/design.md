# Design: Seamless Group Invite Onboarding and Guided MCP Setup Wizard

## Context

See `proposal.md` for motivation and scope. Trippy already includes `WelcomeTourDialog`, self-serve PAT generation in `SettingsScreen` (`/mcp_api_keys/{keyHash}`), and a hosted Cloud Run MCP server (`trippy-mcp-server`). This change unifies deep-link Group Trip invitations (building on `/group_invites/{code}` from `group-trip-collaboration`), organic new-user onboarding, AI+MCP/Gmail value education, and a live-verified Guided MCP Setup Wizard.

## Goals / Non-Goals

**Goals:**
- Reduce zero-to-collaborating friction for invited friends from multiple manual steps down to one clickable URL.
- Educate every new user—clearly and without technical jargon—on why pairing Trippy with an AI assistant (+ Gmail) is the intended power workflow.
- Replace manual PAT copy-and-hope setup with an interactive, live-verified wizard invocable anytime.

**Non-Goals:**
- Building an internal Gmail OAuth client inside Trippy (users connect Gmail directly inside ChatGPT, Gemini, or Claude alongside Trippy MCP).
- Modifying existing manual PAT listing/revocation in Settings (the wizard uses the exact same `/mcp_api_keys` collection so wizard-created tokens are manageable in Settings).

## Decisions

### 1. Deep-Link Routing & Invite Code Preservation
- **URL Format**: `https://<hosting-domain>/join/<groupInviteCode>`.
- **Web (`firebase.json`)**: SPA rewrite routes `/join/*` to `index.html`; Flutter app inspects initial route (`Uri.base.pathSegments`) on startup and stores `pendingGroupInviteCodeProvider`.
- **Android App Links**: Configure `intent-filter` with `autoVerify="true"` in `AndroidManifest.xml` and host `web/.well-known/assetlinks.json` so installed Android apps open `/join/<code>` natively.
- **Uninstalled Mobile Handoff**: When opened in a mobile browser without the app installed, render a branded Web preview page (reading `/group_invites/{code}`—safe public metadata only) with:
  1. **"Install Trippy App"** button (links to Play Store / APK with install-referrer query parameter + auto-copies invite code to clipboard as fallback so first launch detects the invite cleanly).
  2. **"Continue in Browser (Web)"** button (immediate zero-install path preserving the invite code directly through Google Sign-In).

### 2. Unified Onboarding State Machine
```text
  [Entry: /join/<code>] --> Pre-Sign-In Group Preview --> Sign In
       --> Auto-open Join Group Dialog (prefilled)
       --> Quick Trippy Tour (if first time)
       --> AI + MCP & Gmail Value Intro
       --> Guided MCP Setup Wizard (Optional / Skip)

  [Entry: Organic New User] --> Sign In
       --> Quick Trippy Tour
       --> AI + MCP & Gmail Value Intro
       --> Guided MCP Setup Wizard (Optional / Skip)

  [Entry: Settings -> "Connect AI Assistant (Wizard)"]
       --> Guided MCP Setup Wizard (Direct)
```

### 3. Guided MCP Setup Wizard & Live `lastUsedAt` Verification
- **Assistant Presets**: Tailored step cards for:
  - **Gemini (Web / Mobile / AI Studio)** — Streamable HTTP `/mcp?key=...` + Google Workspace / Gmail extension tip
  - **ChatGPT (Web / Mobile / Actions)** — Streamable HTTP `/mcp?key=...` + Gmail connector tip
  - **Claude (Desktop / Web / Mobile)** — SSE or Streamable HTTP URL + Gmail MCP / integration tip
  - **Grok** — Streamable HTTP `/mcp?key=...`
  - **Antigravity IDE / Cursor** — JSON snippet (`mcp_config.json`)
  - **Other MCP Client** — Raw HTTP `/mcp` & SSE `/sse` URLs
- **Auto-PAT Generation**: Wizard automatically creates a PAT labeled `"<Assistant> Setup (<Month Year>)"` via the same client-side SHA-256 hash flow into `/mcp_api_keys/{keyHash}` (displaying a clear offline warning if disconnected).
- **Live Verification Mechanism**:
  - On the final **Test & Verify** step, the wizard subscribes to a Firestore document snapshot stream on `/mcp_api_keys/{newKeyHash}`.
  - The user taps **Copy Test Prompt** (`"Check my Trippy connection by listing my trips"`), pastes it into their AI assistant, and sends it.
  - In `lib/mcp/trippy_mcp_service.dart`, upon authenticating a valid PAT, the server fires a lightweight non-blocking Firestore PATCH setting `lastUsedAt: <ISO8601>` on `/mcp_api_keys/{keyHash}`.
  - The Flutter wizard immediately receives the snapshot change (`lastUsedAt != null`) and transitions to a celebratory **"Connection Verified!"** state with suggested next prompts (including a Gmail prompt: *"Search my Gmail for upcoming flight and hotel confirmations and add them to my Trippy trip"*).

### 4. Firestore Security Rules & Storage
- Update `match /mcp_api_keys/{keyHash}` in `firestore.rules` (via `firestore-rules-author`) to allow optional `lastUsedAt` timestamp while preserving strict `resource.data.userId == request.auth.uid` access control.
- Reuse `/group_invites/{code}` public preview rule from `group-trip-collaboration`.

## Risks / Trade-offs

- [Play Store install-referrer / deferred deep links can be unreliable on some browsers or sideloaded APKs] → Combine install-referrer with a 1-tap "Copy Invite Code" fallback + clear "Continue in Browser" option so no invited friend is ever stuck.
- [Extra Firestore PATCH on every MCP call could add latency or write volume] → Execute `lastUsedAt` update fire-and-forget asynchronously (non-blocking) and throttle updates to at most once per 5 minutes (always writing immediately when `lastUsedAt` is null for first-time wizard verification).

## Implementation Notes

- **Install button.** Trippy has no public Play Store page yet, so the invite page offers the browser and how to add Trippy to the home screen. Building with `TRIPPY_ANDROID_STORE_URL` turns the install button on. It copies the invite code; an install referrer is not read.
- **App Links** are confirmed for the local release key. If Google Play signs the app, its certificate has to be added to `assetlinks.json`.
- **First use is awaited.** The server waits for the first `lastUsedAt` write, as Cloud Run can pause work left over after a response. Later writes run in the background, at most every five minutes.
- **Gemini** connects through Gemini CLI, as its website and phone app do not take custom MCP servers.
- **New users without an invite** see a start screen with the tour on it, rather than the tour opening by itself.
