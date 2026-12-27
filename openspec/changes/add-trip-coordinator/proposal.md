# Proposal: Trip Coordinator and Logistics

## Why

In a group trip, every party plans its own trip. A travel agent, or the one friend who organizes everything, cannot plan for the others, and has no place that shows who arrives when, who sleeps where and what is still missing.

## What Changes

- Creating a group asks who plans the individual trips. "Each traveler" keeps today's flow. "I do, as Trip Coordinator" asks for the travelers' names, with optional emails, and creates one trip for each traveler or for people who share a trip.
- The coordinator owns these trips and can plan them before anyone is invited. Travelers become Editors when they accept. The coordinator can later make a traveler the owner and keep coordinating.
- Someone who plans their own trip can let the coordinator manage it, when joining or later, and can end this at any time. It is off unless they turn it on.
- The coordinator can appoint co-managers, who can plan every coordinated trip of the group.
- **Logistics** shows all trips of the group in one place: what is missing, travel, stays by night, and days. Tapping an item asks whose trip to open, and opens that item there.
- Travel is sorted into Getting there, In between and Going home from each traveler's own journey, so people may join and leave in different countries.
- One plan can be added to several trips at once, as a copy for each or as one shared plan that the coordinators own. Arrivals, rooms and days can be shared as text.
- My Trips keeps coordinated trips apart from the user's own.
- **AI assistants can do all of this through MCP**: create groups, add travelers, plan their trips, manage shared plans and read Logistics.

## Decisions

- Invitations open in the coordinator's own mail app with a prepared message, or are shared as a link or code. Trippy does not send email itself.
- An invitation to a coordinated trip is personal: it works once, for 30 days, and can be canceled.
- Trips made for travelers always belong to the group owner, also when a co-manager adds them.
- Coordinating needs an account, because a guest who signs out would lose everybody's trips.
- A group with coordinated trips can only be handed to a co-manager, so nobody gets access that travelers were not told about.
- A trip can have more than one named traveler, such as a couple.
- Plans in trips that the coordinator creates start as Private, so travelers do not see each other's plans until the coordinator shares them.
- Through MCP, changes that give somebody else access or ownership, or delete a group or a trip, are prepared by the assistant and confirmed by the user in Trippy.
- The coordinator can link a trip of their own to the group like anyone else.

## Out of Scope

- Countries, passports, visas and the Documents view: change `add-travel-documents`.
- Prices, payments and splitting a total: a later change.
- Sending email from Trippy, client lists across groups, and agency branding.

## Impact

- **Web, Android, iOS**: new screens; existing group flows stay as they are for groups without a coordinator.
- **Firestore**: new optional fields on trips and groups, and a private subcollection for emails. No data migration. Older app versions ignore the new fields.
- **Depends on** `protect-group-trips`, which is released first.
- **Security rules**: coordinators and co-managers get access through the trip's members. **Rules must be deployed before the app.**
- **Storage rules**: no change; access follows trip membership.
- **MCP server**: new tools for groups, travelers, shared plans and Logistics. Existing tools keep their contracts, and answers name the travelers. The server checks all permissions itself, because Firestore rules do not apply to it.
- **Offline**: coordinated trips are ordinary trips and are cached like them. Creating a group, inviting and handing over need a connection.
- **JSON export and import**: traveler names are included; coordinators and emails are not. Old files still import.
