# Design: Private Attachments

## Decisions

### D1. Storage rules look up the trip
Files are at `trips/{tripId}/attachments/{file}`. Storage rules read `trips/{tripId}` with `firestore.get`, so access follows membership and roles at once. This needs `roles/firebaserules.firestoreServiceAgent` for `service-392329008088@gcp-sa-firebasestorage.iam.gserviceaccount.com`. Without it every request for a trip file is refused; links keep working.

*Alternative:* copying members into file metadata. Rejected: it would go stale when somebody leaves.

### D2. No direct access for linked groups
Storage rules cannot tell files on shared items from files on private ones. Group members open shared files by their link, as before.

### D3. Uploads before the trip exists
Files chosen in the Create Trip dialog go to `attachments/`, with the uploader's id as `owner` metadata. Nobody can list that folder. Older files there have no owner and open only by their link.

### D4. An upload either works or fails
`AttachmentUploadHelper` throws an `AttachmentUploadException` with a message for the user, and checks empty and too large files before sending them. The fallback that returned the file name is gone.

## Risks

- The permission can be missing in another Firebase project. `storage.rules` says so at the top.
- The emulator does not check the permission. One upload in production is needed to confirm it.
