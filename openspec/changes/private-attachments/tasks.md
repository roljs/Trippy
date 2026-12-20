# Tasks: Private Attachments

## 1. Storage rules (by the `firestore-rules-author` specialist)

- [x] 1.1 Rewrite `storage.rules`. Verified with `test/rules/storage_rules.test.mjs` in the Storage emulator: 9 of 9, covering owner, editor, viewer, former member, group member, outsider and signed out.

## 2. App

- [x] 2.1 Record the uploader, report failed uploads, check the size. Verified with `test/views/attachment_upload_test.dart`.
- [x] 2.2 Hide Upload and Paste from viewers. Verified in the same file.
- [x] 2.3 Run the app's upload code with the Firebase SDK against the emulators as owner, viewer and outsider (`test/e2e/emulator_app.dart`, `?run=uploads`).
- [x] 2.4 `flutter analyze` without issues; `flutter test` 449 of 449.

## 3. Release

- [ ] 3.1 Grant the Storage service account its role.
- [ ] 3.2 Release 1.0.1+28: Storage rules, web; build the Android bundle. Check the live rules and that signed-out requests are refused.
