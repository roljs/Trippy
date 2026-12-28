import 'package:flutter/material.dart';

import '../ui/ui.dart';
import '../coordination/whose_trip.dart';
import 'notes_view.dart';

enum ItemTab { details, notes, docs }

/// The `Details | Notes | Docs & Links (N)` switch at the top of the sheets.
class ItemTabs extends StatelessWidget {
  final ItemTab selected;
  final int docsCount;
  final ValueChanged<ItemTab> onChanged;

  const ItemTabs(
      {super.key,
      required this.selected,
      required this.docsCount,
      required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: context.tide.line))),
        child: Row(children: [
          _tab(context, ItemTab.details, 'Details', 3),
          _tab(context, ItemTab.notes, 'Notes', 3),
          _tab(context, ItemTab.docs,
              docsCount == 0 ? 'Docs & Links' : 'Docs & Links ($docsCount)', 5),
        ]),
      );

  Widget _tab(BuildContext context, ItemTab tab, String label, int flex) {
    final c = context.tide;
    final on = tab == selected;
    return Expanded(
      flex: flex,
      child: Semantics(
        button: true,
        selected: on,
        child: InkWell(
          key: ValueKey('sheet_tab_${tab.name}'),
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            onChanged(tab);
          },
          child: Container(
            constraints: const BoxConstraints(minHeight: TideSpace.touch),
            alignment: Alignment.center,
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                    color: on ? c.primary : Colors.transparent, width: 3),
              ),
            ),
            child: Text(label,
                textAlign: TextAlign.center,
                style: TideText.bodyStrong
                    .copyWith(color: on ? c.primary : c.inkMuted)),
          ),
        ),
      ),
    );
  }
}

/// What the other two tabs hold, on the Details tab.
class ItemResources extends StatelessWidget {
  final String notes;
  final int documents;
  final int links;
  final ValueChanged<ItemTab> onOpen;

  const ItemResources(
      {super.key,
      required this.notes,
      required this.documents,
      required this.links,
      required this.onOpen});

  @override
  Widget build(BuildContext context) => RowBlock(children: [
        RowEntry(
          key: const ValueKey('open_notes'),
          icon: Icons.notes_rounded,
          title: 'Notes',
          subtitle: notes.trim().isEmpty
              ? 'Tips, codes, what to remember'
              : notesPreview(notes),
          onTap: () => onOpen(ItemTab.notes),
        ),
        RowEntry(
          key: const ValueKey('open_docs'),
          icon: Icons.attach_file_rounded,
          title: 'Docs & Links',
          subtitle: documents + links == 0
              ? 'Tickets, confirmations, web pages'
              : [
                  if (documents > 0)
                    '$documents ${documents == 1 ? 'document' : 'documents'}',
                  if (links > 0) '$links ${links == 1 ? 'link' : 'links'}',
                ].join(', '),
          onTap: () => onOpen(ItemTab.docs),
        ),
      ]);
}

/// The sheet of a trip, flight, stay or activity with its three tabs.
class ItemSheet extends StatefulWidget {
  final String title;
  final Widget? note;
  final List<Widget> actions;

  /// The fields. What is typed there is kept while another tab is open.
  final List<Widget> details;
  final String notes;

  /// Notes that were changed. [onSaveNotes] has saved them already if there
  /// is one.
  final ValueChanged<String> onNotesChanged;

  /// Saves only the notes. Null as long as the item itself is not saved.
  final Future<void> Function(String notes)? onSaveNotes;
  final int documents;
  final int links;
  final Widget docs;
  final bool canEdit;
  final Widget? footer;
  final bool Function()? hasChanges;
  final ItemTab initialTab;

  const ItemSheet(
      {super.key,
      required this.title,
      this.note,
      this.actions = const [],
      required this.details,
      required this.notes,
      required this.onNotesChanged,
      this.onSaveNotes,
      required this.documents,
      required this.links,
      required this.docs,
      this.canEdit = true,
      this.footer,
      this.hasChanges,
      this.initialTab = ItemTab.details});

  @override
  State<ItemSheet> createState() => ItemSheetState();
}

class ItemSheetState extends State<ItemSheet> {
  late ItemTab _tab = widget.initialTab;

  void open(ItemTab tab) => setState(() => _tab = tab);

  Future<void> _editNotes() async {
    final notes = await openNotesEditor(context,
        title: widget.title,
        notes: widget.notes,
        onSave: widget.onSaveNotes);
    if (notes != null) widget.onNotesChanged(notes);
  }

  @override
  Widget build(BuildContext context) {
    final edit = widget.canEdit ? _editNotes : null;
    return SheetFrame(
      title: widget.title,
      note: WhoseTrip(note: widget.note),
      actions: widget.actions,
      tabs: ItemTabs(
          selected: _tab,
          docsCount: widget.documents + widget.links,
          onChanged: open),
      footer: _tab == ItemTab.notes
          ? editNotesFooter(widget.notes, edit) ?? widget.footer
          : widget.footer,
      hasChanges: widget.hasChanges,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Visibility(
              visible: _tab == ItemTab.details,
              maintainState: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final child in widget.details) ...[
                    child,
                    const SizedBox(height: TideSpace.s3),
                  ],
                  ItemResources(
                      notes: widget.notes,
                      documents: widget.documents,
                      links: widget.links,
                      onOpen: open),
                ],
              ),
            ),
            if (_tab == ItemTab.notes)
              NotesTab(notes: widget.notes, onEdit: edit),
            if (_tab == ItemTab.docs) widget.docs,
          ],
        ),
      ],
    );
  }
}
