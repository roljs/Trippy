# Proposal: Attachment and Travel Wallet Refinements

## Why

Feedback from using 1.0.1+28: the Travel Wallet is hidden in a menu outside the travel days, an uploaded file is lost when the user does not press Save Changes, a document marked `Other` still shows up under `Flights & Boarding Passes`, and Trip Details & Notes is the only editor without a `Docs & Links` tab.

## What Changes

- **Travel Wallet button next to the trip name** at every stage and screen size, before the trip sharing button. The menu entry is gone.
- **Attachments are saved right after the upload** on items that already exist, before the name prompt. Their name, type and pin are saved right away too. On a new item they are saved together with the item.
- **The type decides where a document is shown.** `Other` documents are in `Trip Docs & Other` (so far `Trip Docs`), whatever they are attached to.
- **Trip Details & Notes has the `Details` and `Docs & Links` tabs**, with the same document cards, types and pins as flights, stays and activities.
- Small fixes on the way: trip notes can be emptied, and the name prompt fits on phones.

### Out of Scope

- Saving links, or removing an attachment, without pressing Save Changes. Cancel still brings a removed attachment back.
- The Create Trip dialog.

## Capabilities

### Modified Capabilities

- `travel-wallet`, `trip-management`, `notes-and-attachments`.

## Impact

- **Web and Android**: top bar, editors, wallet filters.
- **Firestore rules, MCP server, offline, JSON bundles**: no change. Trip attachments use the `attachmentMeta` field that already exists.
