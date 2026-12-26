# Proposal: Let Assistants Add Files

## Why

Assistants can only add links. A QR code, boarding pass or booking PDF that they have as a file cannot get into Trippy.

## What Changes

- `trippy_upload_attachment` adds a file to a flight, stay, activity or trip: from a public address, as base64, or as a file that ChatGPT passes.
- `trippy_create_upload_link` gives a link that takes one file for one item, for assistants that can run commands. AI models cannot reliably write out larger files as base64.
- `trippy_add_link` also accepts the trip itself, as its description already said.
- On a group item of another party, a file goes to the own party's details of that item.

## Decisions

- An upload link works once and for 15 minutes, only for the item it was made for. Only its hash is stored, in `mcp_codes`, which the database already cleans up. The user's right to change the trip is checked again when the file arrives. Ending the assistant's connection does not end a link that is already open.
- Addresses are downloaded with the same protection as descriptions of apps: only public addresses, only https, checked at every redirect.
- The content decides the type of a file, not its name. Web pages (often a sign-in page) and SVG, which the app cannot show, are refused.

## Impact

- **MCP server**: two tools and `/upload/`. It now also writes to file storage.
- **App, Firestore and Storage rules, offline caching, JSON export**: no change; the files are like those uploaded in the app.
