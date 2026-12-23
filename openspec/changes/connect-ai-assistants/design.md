# Design: Connect AI Assistants Without Keys

## Context

The user asked for the simplest possible flow in which the key is created automatically, reaches only the assistant's app (the harness), and is never visible to the AI model. Screens are in `docs/design/ux-overhaul/gate-c.html` (sections `First start` and `Your AI assistant`) and as the first task of `prototype.html`. The draft guide for assistants is `docs/design/agents-guide-draft.md`.

## Goals / Non-Goals

**Goals:** no secret for the user to handle; nothing secret in a prompt, a link, a tool or the guide; one question before connecting; proof that it works with a real trip.

**Non-Goals:** supporting assistants that can only run local servers; an assistant inside Trippy.

## Decisions

### 1. OAuth sign-in, so there is no key to hide

A prompt with a key in it can never be hidden from the model that reads it. With the MCP sign-in, the prompt or link holds only a public address.

1. The user gives the assistant `https://<trippy>/mcp`, by link, paste or message.
2. The assistant's app calls it without access and gets `401` with a pointer to Trippy's sign-in.
3. It opens Trippy's `/allow` page in the user's browser. The user is usually signed in already, and chooses `Allow`.
4. Trippy sends a one-time code to the app's registered address. The app exchanges it, server to server, for the access.
5. The app sends the access in a header with each request. Trippy's page in the background sees the connection and moves on.

| Who | Sees |
| --- | --- |
| User | The name of the assistant, what it may do, `Allow` |
| AI model | The public address, tool names, trip data |
| Assistant's app (harness) | The access and its renewal |
| Trippy | Only a hash of the access |

*Alternatives:* Key in a link (today): ends up in history, logs and chats. A one-time code pasted into the chat: the model could use it before the app does. A key pasted into the assistant's settings: safe from the model, but the user has to handle it, and most consumer apps have no field for it. This remains as the exception.

**Limit of the promise:** Trippy decides what it sends to whom, not how an assistant's app stores it. In assistants that run their own programs (Muse, Grok Bot), the app could in principle expose it to the model. Meta states that Muse uses shared credentials without seeing them. Limited rights, short lifetimes and `Disconnect` keep the damage small.

### 2. What each assistant supports (checked 2026-12-20)

| Assistant | Shortest way | Who can use it | Source |
| --- | --- | --- | --- |
| Claude | **Link** that opens the dialog filled in: `claude.ai/customize/connectors?modal=add-custom-connector&connectorName=…&connectorUrl=…` | All plans; one custom connector on Free | [Anthropic](https://claude.com/docs/connectors/building/directory-vs-custom.md) |
| Claude Duet | Nothing extra: connectors of the Claude account carry over. Confirmed for ones added by address by the product owner on 2026-12-21, so Claude and Duet are one entry in the list | Pro, Max, Ultra, Team; not in the UK, Switzerland or the EEA | [Anthropic](https://support.claude.com/en/articles/17631495-get-started-with-claude-duet) |
| ChatGPT | **Paste** the address under Plugins, `+`, `Add custom MCP server`; browser only | All that were tried: Free and Go work on the web, checked by the product owner on 2026-12-22. OpenAI's help page names only Business, Enterprise and Edu | [OpenAI](https://help.openai.com/en/articles/12584461) |
| Dots (OpenAI) | Uses plugins of the ChatGPT account; Trippy confirmed working by a tester on 2026-12-22. Listed as ChatGPT Dots, sharing ChatGPT's connection. The Plugins page has to open in a browser: ChatGPT's app takes over the link but cannot add servers | Some plans | [OpenAI](https://learn.chatgpt.com/codex/dots) |
| Gemini | **Paste** the address under Settings, Connected Apps, `Add a custom app`; browser only, then also in the phone app | 18+, US, English, personal account, History on | [Google](https://support.google.com/gemini/answer/17209137) |
| Grok | **Paste** at `grok.com/connectors`, `New Connector`, `Custom` | All users | [xAI](https://docs.grok.com/grok/connectors) |
| Grok Bot | **Message**: it adds a server by address when asked. Calling it "custom" avoids a mix-up with its catalog. Its app can also be opened with the message filled in. xAI does not say that it shares the connectors of grok.com, and guides say to add a server to each, so it is an entry of its own | Not stated by xAI | [xAI](https://docs.grok.com/grok-bot/computer-and-apps) |
| Meta Muse | **Message**: it has no field for a server and builds a connector when asked. Meta does not describe this for Muse; the product owner has connected Trippy securely, and others report the sign-in works. Which sign-in was used is still to be recorded in task 2.1 | US first; other countries reported | [Meta](https://about.fb.com/news/2026/09/introducing-muse-personal-ai-agent/), [CData](https://www.cdata.com/kb/tech/api-cloud-muse.rst), [Weir](https://weirapp.io/blog/meta-muse-connectors) |
| Coding tools | Link where one exists (Cursor, VS Code), otherwise one command (`codex mcp add`, `gemini mcp add`, `muse mcp login`) | | Their documentation |

No link that fills in the dialog is documented for ChatGPT, Gemini, Grok or Muse. Because these facts change often, the steps are loaded from Trippy's website with a copy in the app for offline and failed loading, so they can be corrected without an app release.

### 2a. The assistant someone already has comes first

Success is most likely with an app that is already installed and used, so Trippy never argues for another one.

- **Android:** Trippy asks the system about a fixed, declared list of assistant apps and shows the installed ones first. Those that work on every plan come before those that may not (ChatGPT). The result stays on the device and is not stored or sent.
- **iPhone and Web:** Only apps with a documented address scheme can be recognized on an iPhone, and nothing on the web. Without a result, the list starts with `I don't have one yet`.
- **No assistant yet:** Two suggestions, picked by the product owner: **Muse** (free to start) and **Claude Duet** (for people who pay for Claude). Where neither is offered, **Claude**, whose free plan allows one custom connector. Each has one button to its store page, or a code to scan on a computer.
- **Coming back:** The step is remembered on the device, so Trippy opens with "Muse is ready to connect".

| App | Android | iPhone | Needs (checked 2026-12-20) |
| --- | --- | --- | --- |
| Muse from Meta | [Google Play](https://play.google.com/store/apps/details?id=com.facebook.aura) | [App Store](https://apps.apple.com/us/app/muse-from-meta/id6760173601) | iOS 18, 18+. Free with paid plans. Meta names the US and Singapore |
| Claude Duet | [Google Play](https://play.google.com/store/apps/details?id=com.anthropic.aibo) | [App Store](https://apps.apple.com/us/app/claude-duet-by-anthropic/id6803276000) | iOS 26, 18+. Paid Claude plan billed outside the UK, Switzerland and the EEA |
| Claude | [Google Play](https://play.google.com/store/apps/details?id=com.anthropic.claude) | [App Store](https://apps.apple.com/us/app/claude-by-anthropic/id6473753684) | Requirements to be checked |

Whether Muse asks for a payment card when signing up is reported but not confirmed by Meta. Task 2.1 checks it, and the screen then says so. Suggestions, links and countries are in the same file on the website as the steps, so they can change without an app release.

### 3. What the server must support

- Metadata at `/.well-known/oauth-protected-resource/mcp` and `/.well-known/oauth-authorization-server`; `401` with `WWW-Authenticate`, never a sample answer.
- Code flow with PKCE (S256), and the `resource` value checked so that access made for something else is refused. The issuer is included in the answer, which gives ChatGPT its fixed return address.
- Both ways for apps to introduce themselves: Client ID Metadata Documents (Claude, ChatGPT, Grok Bot) and registration by the app (Gemini requires it; others fall back to it).
- Return addresses compared exactly with those the app registered. Only `https`, or the local computer with any port for coding tools. Grok Bot is reported to use a `cursor://` address; this one app address is added only if a test shows that it is needed.
- Fetching an app's metadata is limited in size and time and refuses internal network addresses, because the address comes from outside.
- Streamable HTTP with the current protocol versions. The older SSE transport is removed if tests show that no supported assistant needs it.

### 4. The Allow page

It is the only place where access is given, so it must resist being used as a trap: someone could send a link that connects *their* assistant to *your* trips.

- Shows the account, the assistant's name **and the verified website it returns to**, because names can be invented. Known assistants get their name from Trippy, others are marked as unknown.
- Says in plain words what the assistant can and cannot do, and that this should only be allowed if the user just started it.
- The server checks the request, sends the browser to `/allow` in the web app with the same request, and checks everything again when the app sends the answer with the user's sign-in. The page itself decides nothing, and guests must sign in first.
- `Allow` needs a tap every time, also when the assistant was connected before. The page cannot be shown inside another page.

### 5. Access

| | Value |
| --- | --- |
| Access | 1 hour, random, stored as a hash |
| Renewal | Changes with every use; ends after 90 days without use. If an old one is used again, the whole connection ends |
| One-time code | 1 minute, single use |
| Rights | `trips.read`, `trips.write`. Deleting trips, inviting, sharing settings and keys are never offered |
| Ended by | `Disconnect` in Settings (at once), or signing out everywhere |

Every tool still checks the user's role on the trip, as today.

### 6. Storage

- `mcp_connections/{id}`: user, app name, website, rights, created, last used. The user may read and delete their own.
- `mcp_codes`: only the server. Apps that register get a client ID that contains their name and return addresses, so nothing is stored for them and nobody can fill the database with registrations. The page shows the website of the return address, not only the name, so an invented client ID gains nothing.
- Firestore removes ended codes and connections by their `deleteAt`.
- `mcp_api_keys` gains `expiresAt`. Older keys without it get 90 days from the release.

The app watches `mcp_connections` of the user to notice a new connection. The name in "Changed by Claude" comes from the last used connection, so trip data needs no new field.

### 7. Trip text is not an instruction

Notes, group items and links may be written by others, and an assistant reads them. Tool results mark them as data, the guide tells assistants not to follow instructions in them, tools carry the read-only and destructive hints that let Claude, ChatGPT and others ask first, and the rights above keep the worst out of reach.

### 8. The user carries the request, and Trippy says so

No assistant has a documented way for another app to send it a message on the user's behalf, and most have none to fill one in. The user therefore copies, switches, pastes, sends and switches back. A button such as "Copy and open Claude" hides that, so copying and opening are two steps:

- Before copying, a list of three shows the whole way: copy in Trippy, switch and paste, switch back.
- After copying, the same list marks what is next, says how to paste, names the app and waits. `Open Claude` is only a help; the text also works for switching by hand.
- After `Allow`, the user lands in the assistant, not in Trippy, so the connecting steps end with "Switch back here".
- If the user returns and nothing has arrived after a while, Trippy asks whether the request was sent and offers to copy it again.

### 9. The test trip

It is an ordinary trip created by the assistant, private to the user, so it proves the real path. The app recognizes it as the first trip that arrives after the step was opened. It is deleted only when the user chooses so and confirms.

### 10. The guide for assistants

`/agents.md` is plain text without secrets, linked from `/llms.txt` and from the server's own description. It explains the sign-in, the tools, how to plan a trip well, and what to tell the user when something fails. It says never to ask for a password or key.

## Risks / Trade-offs

- [An assistant's sign-in differs from its documentation] → Task 2.1 tries real accounts with a small test server before the rest is built.
- [Most ChatGPT users cannot connect at first] → Say so in the app and apply for the plugin list early. It asks for a verified identity, a privacy policy, terms, a demo video and test cases.
- [The server address changes later and breaks all connections] → Decide the final address before release (open question).
- [Keys in web addresses are in use today] → Show affected users what to do in Settings and by a notice in tool answers, and turn them off 60 days later.
- [A sign-in server is security-critical code] → Use a reviewed library where one exists for Dart, test the misuse cases in the spec, and have it reviewed before release.

## Migration Plan

1. Release task group 1 alone.
2. Release the sign-in next to keys, and use it with a few people.
3. Release the new flow in the app, together with the redesign or before it with the current look.
4. Turn off keys in web addresses 60 days later.

Rollback: the sign-in can be switched off on the server; existing keys keep working until step 4.

## Open Questions

- Final address of the server: its own domain is recommended, because it is shown to users and cannot be changed later without reconnecting everyone.
- Whether the first release should include ChatGPT before Trippy is in the plugin list. Recommended: yes, with the plain note that is drawn.
