# Proposal: Documents Open Directly

## Why

Tapping a PDF opened a screen with only its name and a button to open it, and its card showed only an icon. On the day and the itinerary, nothing said that an activity has documents.

## What Changes

- The card of a PDF shows the top of its first page.
- Tapping a PDF shows its pages in the app: scroll, zoom, follow links, swipe to the next document. It works offline once saved.
- Files that are neither a picture nor a PDF open in their own app right away.
- A button in the viewer opens the document in another app.
- Activities, flights and stays with files or links have a small clip on the day and the itinerary, and activities also where they are linked to a flight or stay. The lists of flights and stays already show every document.
- The directions of the day have the same icon as other directions, no longer a map that looked like the itinerary.

## Decisions

- `pdfrx` draws the pages (PDFium) on every platform. 3.0.0 is the newest version for the Flutter version that the builds use.
- To draw a preview, the app gets the PDF if it is not saved yet. This also saves it for offline use. One PDF is handled at a time.
- PDFs that cannot be drawn, such as those with a password, keep the card with "Open document".
- The clip counts what is on the item itself, not the own details of a party on a group item: these are stored separately, and reading them for every item would be costly.

## Impact

- **App**: one new dependency. The website gets about 5 MB larger, loaded only when a PDF is shown.
- **MCP server, Firestore, Storage**: no change.
