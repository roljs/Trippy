# Proposal: Countries and Travel Documents

## Why

A trip over several countries needs passports that are valid long enough, visas and entry forms. Trippy keeps files, but does not know which country they are for, what is missing, or which countries a trip visits: the places of a day are free text. A coordinator has to check every traveler by hand.

## What Changes

- Every day has one main country from a fixed list, then any other countries or free place names. Trippy fills in existing trips and asks once to check them.
- **Passports** are kept in the user's account with nationality, details and a picture, for the user and people they look after. They are used in trips, one or different ones per country.
- **Docs**, a fourth tab in Plans, shows per country and traveler the passport used, and visas, entry forms, ETAs, letters and other documents. A document or passport can also be added for one trip only.
- Whether a visa is needed is set by people, once per nationality and country. Trippy does not claim to know entry rules.
- Logistics gets **Countries**, a table of countries and travelers, and **Documents**, a table of travel documents and booking documents.
- **AI assistants can do all of this through MCP**: set countries, add and change passports, visas and other documents, choose the passport for a country, set what a country needs, and read Countries and Documents. They never get passport numbers, birth dates or files back.
- On Android phones, the details of a passport are read from its picture, on the phone itself. This comes last and can be released later.

## Decisions

- The tab is called `Docs`. Files of one flight, stay or activity stay under its `Docs & Links`.
- A trip gets a copy of a passport only when its owner chooses to use it there. The account's passports are never readable by anyone else.
- The list of countries is ISO 3166-1, plus Kosovo.
- Viewers of a trip do not see travel documents, except their own.
- Passport pictures, numbers and birth dates are only reachable through Trippy's server, which checks access each time. They never have a link and are never kept in a browser.
- Passport copies are removed from a trip 30 days after it ends. The account keeps its passports.
- A traveler can always take back a passport they put in a trip.
- Through MCP, using an account passport in a trip that others can open is confirmed by the user in Trippy, as with other changes to access.

## Out of Scope

- Looking up visa rules, applying for visas, and reminders by notification.
- Reading passport pictures on the web, and reading visas.
- Costs.

## Impact

- **Web, Android, iOS**: new Docs tab and Passports page; the places dialog of a day changes. New dependencies only for reading pictures.
- **Firestore**: `dayCountries` on trips and new subcollections. `dayLocations` stays, so older app versions keep working, but do not show the countries.
- **Security and Storage rules**: new paths, stricter than for other files. Storage rules refuse all direct access to travel documents. **Rules and server must be deployed before the app.**
- **Release**: needs a privacy policy that covers passports, matching data declarations in the app stores, a daily cleanup job, and a log of access to these files in Google Cloud.
- **Offline**: on phones, travel documents of a saved trip are available offline, encrypted, and are removed on sign-out. On the web, pictures and passport details need a connection.
- **MCP server**: new tools, and new views in `trippy_get_logistics`; `trippy_set_day_locations` accepts countries. Existing calls keep working.
- **JSON export and import**: countries are included. Passports and travel documents are left out, and the app says so. Old files still import.

## Dependency

Countries and Documents in Logistics need `add-trip-coordinator`. Everything else works for any trip without it. All of it needs `protect-group-trips`.
