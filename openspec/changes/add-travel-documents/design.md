# Design: Countries and Travel Documents

Mockups: `docs/design/ux-overhaul/coordinator.html`.

## Context

Passports are the most sensitive data in Trippy. Two things that are fine for tickets are not fine for them:

- Files are opened through download links that work without signing in.
- The trip document can be read by all members of its group.

## Decision 1: Countries of a day

`trips/{id}.dayCountries: {"YYYY-MM-DD": ["KH", "TH"]}`, ISO 3166-1 alpha-2 codes (Kosovo: `XK`), the main country first. `dayLocations` keeps the free names. The list is in the app and the MCP server, with other common names for searching.

A missing main country is worked out in this order:

1. the country of that night's stay
2. the country the traveler leaves, if the night is on a plane or train
3. the country of the night before, on the last day
4. a country name in the day's existing places
5. a town or airport in the day's existing places
6. the country of the last arrival that was not a change of planes
7. the country of the trip's destination

The day on which the trip starts counts as the country the traveler leaves from.

If none gives a country from the list, the day shows "Choose a country". Inferred countries are not saved until someone checks or changes them, so opening a trip as a Viewer or offline writes nothing. Names in `dayLocations` that are countries become countries on that first save.

The app asks to check only trips that need it: several countries, or days without one. The question is above the itinerary.

A layover is not a visit. It can be added by hand, for example for a transit visa.

## Decision 2: Two places for passports, and a copy between them

| Path | Holds | Who reads |
|---|---|---|
| `users/{uid}/travel_people/{id}` | name, whether it is the user | the user |
| `users/{uid}/passports/{id}` | person, full name, nationality, issuing country, issue and end date, whether number, birth date and file are there | the user |
| `trips/{id}/travel_documents/{id}` | kind, `travelerId`, `travelerUserId?`, countries, the same details for passports, `sourceUserId` and `sourcePassportId` | Owner and Editors of the trip, and the traveler it is for |
| `travel_document_secrets/{id}` | number, birth date, file path, and which document it belongs to | only the server |
| `trip_groups/{id}/entry_rules/{country}` | visa needed per nationality, how long a passport must be valid, other documents needed | members of the group |
| `trips/{id}/entry_rules/{country}` | the same for one trip, and exceptions per traveler | members of the trip |

Nationality belongs to a passport, not to a person: a person with two passports has two, and the one used decides whether a visa is needed.

A copy was chosen over a reference: trip rules stay simple, documents work offline, and a trip does not break when an account changes. When its owner replaces a passport, the app offers to update trips that are not over. When they remove it, the app offers to remove it from these too.

Exceptions for one traveler are only on the trip, never on the group, where other travelers could read them. A group's rules show which nationalities matter, without names.

A traveler can always add, change and remove their own documents, also as Viewer. When they leave a trip or are removed, passports they shared from their account are removed from it. When someone gets access to a trip that has passports, such as a new co-manager, its travelers see that once.

Peers in the group cannot read `travel_documents`. A trip's `travelerId` comes from `trips.travelers` of `add-trip-coordinator`. Trips without that list have one traveler per joined member, with the user's ID as `travelerId`; a list made later keeps these IDs.

## Decision 3: Passport pictures and numbers go through the server

What is stored is encrypted by Google, but that does not protect against the ways a passport really leaks: links, backups, browsers and people with too much access.

- **Firebase makes a permanent link for a file whenever someone who may read it asks for one, and that link skips the rules.** A co-manager could keep it after being removed. So Storage rules refuse every direct read and write under `travel_documents/`, and the files have no link token.
- **Firestore's offline copy stays after sign-out, and Google advises against relying on clearing it.** So number and birth date are not in documents that the app reads. They are in `travel_document_secrets/{id}`, which no client can read.
- The existing server gets `/travel-documents/{id}`: read, add, replace and remove. It checks the Firebase sign-in, then the trip's current roles, and for coordinators also that they still coordinate the group. Answers are marked `no-store`.
- Accepted are JPEG, PNG, WebP, HEIC and PDF up to 25 MB, checked by content. Location and camera data are removed from pictures.
- Logs hold who opened which document and when, never its content.
- Adding, replacing and opening needs the server. If it cannot be reached, the app says so and offers to try again; a copy saved on the phone still opens.

Who can still reach them: the people named in the app, and whoever administers Trippy's Google Cloud project. Encrypting so that even administrators cannot read them was considered and left out: travelers could lose their documents with their key, and sharing with coordinators and adding by assistants would not work.

## Decision 4: What counts as complete

For each traveler and country:

- **Passport**: chosen, has a file, and is valid until the last day in the country plus the time that the entry rule asks for. Without a rule: until the last day in the country.
- **Visa**: `needed`, `not needed` or `not set`. Needed is complete with a file whose end date, if given, is not before the last day in the country. `Not set` is shown as open, never as complete.
- **Own country**: if the passport's nationality is the country, no visa is needed.
- **Other documents**: complete with a file.

The trip's own entry rule wins over the group's. The dates come from the trip's own days, so they differ between travelers.

## Decision 5: Reading the picture

The two lines at the bottom of a passport (MRZ, ICAO 9303) hold name, nationality, issuing country, number, birth date and end date, with check digits. On-device text recognition reads them; nothing is sent to a server. Details are filled in only if the check digits match, and the user confirms them. The issue date is not in these lines and is typed.

Chosen: ML Kit text recognition v2 on Android (`com.google.mlkit:text-recognition:16.0.1`), checked on December 27, 2026:

- **Privacy**: its terms say that input and output are processed on the device and not sent. It sends Google figures about its use (device model, app version, speed, size of the input, errors, and an identifier of the installation), which the Data safety form of Google Play must mention.
- **Size**: the version with its model in the app adds about 4 MB per processor type, works at once and offline, and sends no identifier of the device, only one of the installation. The smaller version (260 KB) downloads its model through Google Play services first.
- **License**: use is free under the Google APIs Terms of Service.
- **No Flutter package**: the available one only reads pictures from a file and would raise the requirements of the iOS app. A few lines in `MainActivity.kt` take the picture as bytes, so no copy of a passport is written for it.

Not on iPhone or the web yet: details are typed there. iPhone needs its own native code, which can only be built and tried on a Mac.

The `camera` package shows a frame for the page. Its copy of the picture is deleted at once, and nothing goes to the gallery.

## Decision 6: Assistants

| Tool | Does |
|---|---|
| `trippy_set_day_locations` | Also takes the main country and other countries, by name or code, for one or several days |
| `trippy_list_travel_documents` | Documents of a trip or passports of the user's account: kind, countries, nationality, end date, and what is missing |
| `trippy_save_travel_document` | Adds or changes a passport, visa or other document, in a trip or in the user's own account |
| `trippy_delete_travel_document` | Removes one. For an account passport, says in which coming trips it is still used |
| `trippy_use_passport` | Chooses an account passport for one or all countries of a trip |
| `trippy_set_entry_rules` | Visa needed by nationality, exceptions for a traveler, validity and other documents, for a trip or a group |
| `trippy_get_logistics` | New views `countries` and `documents` |

- Files come through the existing upload and upload link tools with the new target `travel_document`, and are stored without a download link. The same tools send files with the category Visa or ID / Passport there instead of to the trip's attachments.
- No answer has a passport number, birth date, file or file address. An assistant can set these and is told only that they are there.
- `trippy_use_passport` works only with the user's own account. Its answer says who can open the passport in that trip. If anybody else can, the user confirms it in Trippy, with the link of `add-trip-coordinator`, Decision 9.
- Entry rules have a `source` field, so that a rule an assistant looked up shows where it came from. Rules set by an assistant are marked "Set by an assistant, please check" until a person confirms them.
- The server checks permissions itself, as described in `add-trip-coordinator`, Decision 9. Without that change, only group tools and views are missing.
- Read-only connections cannot add or change anything.

## Decision 7: What was decided while building

- Clients never write travel documents. Everything goes through the server, which also checks who may see what when it reads. Entry rules are written by the app itself, under rules.
- There is no list of people in an account (`travel_people`). A passport says whose it is with `personName`, empty for the user.
- A document counts for `countries`, or for all with `isForWholeTrip`. A visa that an assistant adds names its countries, unless the trip has only one.
- `knownUserIds` on a document holds who could open it when its traveler last looked. Docs tells the traveler when somebody was added.
- `toCheck` on an entry rule maps what an assistant set to its source, until a person saves the rule.
- `tidy` removes what has no place in a trip any more. The app asks for it after deleting a trip or removing somebody, and `bin/tidy_travel_documents.dart` does it for all trips once a day. It is safe to run at any time, and by default only reports. A trip that fails does not stop the others. The program is in the image of the MCP server and runs as a Cloud Run job, started by Cloud Scheduler.
- Only files that Trippy stored for that trip can be moved to Docs. Others have to be added again.
- An ETA or an entry letter also fulfills "Entry form".
- Private documents open only inside Trippy, never in another app.
- Overview, and "missing" for assistants, mention travel documents only once the group has some, or has said what a country needs. Otherwise every trip in one's own country would show a missing passport. Countries and Documents always show everything.
- Overview counts each document once, also if several countries need it, and says what is wrong with it. Countries and Documents show the same total.
- Messages about failures appear on top of an open form, not behind it. This also applies to other forms that use `attempt`.
- `test/e2e/passport_reader_app.dart` checks reading, the camera and the encrypted copies on an Android phone or emulator, with the ICAO specimen.
- After signing out on the web the page loads again, as the offline copy of the database can only be cleared then.
- An assistant of a Viewer cannot change documents, also not the Viewer's own. The Viewer can in the app.

## Offline

On phones, pictures, numbers and birth dates of saved trips are kept encrypted, with the key in Android Keystore or iOS Keychain, (AES-256-GCM; on iPhone by Apple's CryptoKit, so that the app needs no encryption papers) and are left out of Android and iCloud backups. Today Android backs up the app's files, including saved attachments, because the manifest does not say otherwise. On the web they are never kept on the device; Docs shows what exists and says that opening needs a connection.

Sign-out removes all saved files, which it does not do today, and clears Firestore's offline copy. If changes were not sent yet, it warns first. When access to a trip ended, its saved documents are removed the next time the app is online.

## Migration

- No bulk migration. Existing attachments with the categories Visa or ID / Passport stay where they are. Docs offers to move them, which stores the file under the new path and deletes the old file with its link. Until then the old link works for everyone who has it, so Docs shows this offer first. The category picker of ordinary attachments leads to Docs for these two categories.
- Account deletion also deletes `passports`, their secrets and files, and in every trip the documents whose `sourceUserId` or `travelerUserId` is the user. The server does this, because the app cannot find them all. Deleting a trip deletes its documents, secrets and files.

## Risks

- **People rely on Trippy for entry rules.** The app says that it does not know them, and keeps "not set" visible.
- **Passport copies stay in old trips.** The server removes them 30 days after the trip ends, with a daily job. Visas and other documents stay until someone removes them. Docs says when.
- **A phone is offline when access ends.** What it saved stays readable there until it is online again. This cannot be prevented.
- **Someone photographs or copies a passport they may open.** The app names everyone who can, before sharing and afterwards.
- **A wrong country is inferred.** Trips are checked once, and the day shows its country.
