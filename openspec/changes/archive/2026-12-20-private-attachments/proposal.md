# Proposal: Private Attachments

## Why

Attachments hold passports, visas and tickets. The Storage rules let any signed-in user, guests included, list, open, replace and delete every uploaded file that was not yet part of a trip, and the files of any trip whose id they knew.

## What Changes

- **Trip files**: only the trip's members can list and open them in storage; only its Owner and Editors can add and delete them. Files are never overwritten or changed.
- **Files uploaded while creating a trip**: only the person who uploaded them, recorded with the file, has access in storage.
- **Files of a user**: only that user.
- **Limits**: under 25 MB; images, PDFs and files without a specific type, which is what the app sends.
- **Failed uploads are reported.** So far the app said the file was attached and saved only its name.
- **Viewers are not offered Upload and Paste.**
- **New permission**: the Firebase Storage service account may read Firestore (role `roles/firebaserules.firestoreServiceAgent`), as the rules look up the trip.

### Out of Scope

- **Links to files.** The app stores a link with each attachment that opens it without signing in. Trip members need it, group members need it for shared items, and whoever received it can keep using it. Closing this needs another way to store and open attachments.
- **Links collected before this release** keep working until the links of existing files are replaced.
- **Deleting files** when an attachment or a trip is deleted. An imported copy of a trip uses the same files, which the app cannot see.

## Capabilities

### Modified Capabilities

- `notes-and-attachments`: who can open, add and delete files; failed uploads.

## Impact

- **Storage rules (BREAKING for direct clients)** and a Google Cloud permission. No Firestore change.
- **Web and Android**: upload errors, buttons for viewers. App versions before 1.0.1+27 cannot attach files while creating a trip.
- **MCP server, offline, JSON bundles**: unchanged. They use links.
