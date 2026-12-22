# UX Overhaul: Mockups and Decisions

The plan is in [`openspec/changes/ux-overhaul`](../../openspec/changes/ux-overhaul/proposal.md).

## Mockups

| Gate | Mockup | Status |
| --- | --- | --- |
| A. Direction and navigation | [`gate-a.html`](ux-overhaul/gate-a.html) ([private page](https://claude.ai/artifact/U8UnBK5tixMPn1rXKJ27xE)) | Decided |
| B. Components | [`gate-b.html`](ux-overhaul/gate-b.html) ([private page](https://claude.ai/artifact/B9vjwRu3C5J1Vnmjjdn7QU)) | Approved |
| B. Category and city colors | [Private page](https://claude.ai/artifact/Hcs5UhUu3yTJk4kXSBvMA5) only | Decided: Mineral |
| B. Headers, documents, notes, trip picture | [`gate-b-screens.html`](ux-overhaul/gate-b-screens.html) ([private page](https://claude.ai/artifact/SvijAtVrpgy1xHoXv69Xyx)) | Approved |
| C. All screens | [`gate-c.html`](ux-overhaul/gate-c.html) ([private page](https://claude.ai/artifact/GPjzyTugo4J1YfTKiunCaE)) | Approved |
| C. Clickable prototype | [`prototype.html`](ux-overhaul/prototype.html) ([private page](https://claude.ai/artifact/Ufv7DckZq7UZmddVkjJsL5)) | Approved; two people to try it |

To view the pages from Gate B on locally, start the `mockups` entry in `.claude/launch.json`. They share `tokens.css`, `components.css` and `parts.js` with the later screens. `node docs/design/ux-overhaul/check-contrast.mjs` checks the colors.

Text at 200%: hour rows grow with the text, short timeline items show only their title, and hour labels, bottom bar labels and the profile initial stop growing at 130%.

Screenshots of the current app are in [`ux-overhaul/current`](ux-overhaul/current). Still missing there: Compact, Calendar and Map views, groups, photos, sign-in and Settings.

## Gate log

| Date | Gate | Decision |
| --- | --- | --- |
| 2026-12-20 | Tool | HTML mockups instead of Figma |
| 2026-12-20 | A | Direction: Tide, with destination pictures on the Trips screen |
| 2026-12-20 | A | Navigation: four destinations (Day, Itinerary, Plans, Trips) instead of six tabs |
| 2026-12-20 | A | Name `Plans` for Flights, Stays and Activities; day strip instead of arrows and dropdown |
| 2026-12-20 | B | Feedback on the components: labels inside form fields, a more subtle danger color, own photos for trips next to the six drawings, a separate experience for notes |
| 2026-12-20 | B | Picture header: identical to Tide when folded, no prominent icon |
| 2026-12-20 | B | Components, notes, `Docs & Links`, trip picture and the picture header approved, except the category and city colors |
| 2026-12-20 | B | Category and city colors: Mineral. Gate B approved |
| 2026-12-20 | C | Prototype looks good, but the most important use was missing: Trippy with an AI assistant. Two first-start flows drawn: with the assistant, and by hand. The plan for sign-in is in [`connect-ai-assistants`](../../openspec/changes/connect-ai-assistants/proposal.md), the draft guide for assistants in [`agents-guide-draft.md`](agents-guide-draft.md). |
| 2026-12-20 | C | Assistant flow: favor the assistant people already have; suggest Muse or Claude Duet with store links to those without one |
| 2026-12-20 | C | Assistant flow: keep the permission page; make clear that users copy, switch, paste and switch back themselves |
| 2026-12-20 | C | All new flows and screens approved. Gate C approved |
| 2026-12-21 | Build | Allow page: who asks is shown below the title instead of at the bottom, where it was hidden on low windows |

## Ideas out of scope

- Notes longer than 5,000 characters (needs a change of the Firestore rules).
