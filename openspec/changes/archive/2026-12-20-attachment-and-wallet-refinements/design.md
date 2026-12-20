# Design: Attachment and Travel Wallet Refinements

## Decisions

### D1. Automatic saving writes one attachment, not the form
`saveAttachment` takes the item as it is stored now and adds or changes one attachment on it. Anything else typed in the open editor stays unsaved until Save Changes, and Cancel still discards it. Writing the whole form would save half-finished edits.

### D2. Only where there is something to save to
`editableItemProvider` gives the stored item if the user may change it. New items, and suggestions that are not in the trip yet, have none: there the attachment is saved with the item, and the app says so. Group Items of another party do not offer uploads.

### D3. Saved before it is named
The file is saved with its default name as soon as it is uploaded. A name from the prompt replaces it. If saving fails, the attachment stays in the editor and Save Changes tries again.

### D4. No section by source
The wallet section depends only on the document's type. Documents without a type get the default of their item, so untouched boarding passes stay under flights.
