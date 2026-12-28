import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/attachment_picker/attachment_picker.dart';
import '../../models/models.dart';
import '../../state/travel_documents.dart';
import '../ui/ui.dart';
import 'docs_view.dart';
import 'document_parts.dart';
import 'pick_passport_sheet.dart';

typedef _Choice = ({TravelDocumentKind kind, String title});

/// What can be chosen. The last one asks for a name.
const _choices = <String, _Choice>{
  'Visa': (kind: TravelDocumentKind.visa, title: ''),
  'Entry form': (kind: TravelDocumentKind.entryForm, title: 'Entry form'),
  'ETA': (kind: TravelDocumentKind.entryForm, title: 'ETA'),
  'Entry letter': (kind: TravelDocumentKind.entryForm, title: 'Entry letter'),
  'Insurance': (kind: TravelDocumentKind.insurance, title: ''),
  'Vaccination card': (
    kind: TravelDocumentKind.other,
    title: 'Vaccination card'
  ),
  'Another document': (kind: TravelDocumentKind.other, title: ''),
};

/// Adds or changes a visa, entry form or other document of the open trip.
/// Passports are chosen in [PickPassportSheet].
class AddDocumentSheet extends ConsumerStatefulWidget {
  final TravelDocument? document;
  final String? travelerId;
  final String? country;
  final TravelDocumentKind kind;
  final String title;

  const AddDocumentSheet(
      {super.key,
      this.document,
      this.travelerId,
      this.country,
      this.kind = TravelDocumentKind.visa,
      this.title = ''});

  static Future<void> show(BuildContext context,
          {TravelDocument? document,
          String? travelerId,
          String? country,
          TravelDocumentKind kind = TravelDocumentKind.visa,
          String title = ''}) =>
      showEditor(
          context,
          (_) => AddDocumentSheet(
              document: document,
              travelerId: travelerId,
              country: country,
              kind: kind,
              title: title));

  @override
  ConsumerState<AddDocumentSheet> createState() => _AddDocumentSheetState();
}

class _AddDocumentSheetState extends ConsumerState<AddDocumentSheet> {
  late TravelDocumentKind _kind = widget.document?.kind ?? widget.kind;
  late final _title =
      TextEditingController(text: widget.document?.title ?? widget.title);
  late String? _travelerId = widget.document?.travelerId ??
      widget.travelerId ??
      ref.read(activeTripDocumentsProvider)?.travelers.firstOrNull?.id;
  late final Set<String> _countries = {
    ...?widget.document?.countries,
    ?widget.country,
  };
  late DateTime? _until = widget.document?.validUntil;
  PickedAttachmentFile? _file;
  final _newId = const Uuid().v4();
  TravelDocument? _saved;
  bool _checked = false;
  bool _busy = false;
  late final String _start = _signature;

  @override
  void initState() {
    super.initState();
    _start;
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  String get _signature => [
        _kind, _title.text, _travelerId, ..._countries, _until, _file?.name, //
      ].join('\u0000');

  String get _choiceName =>
      _choices.entries
          .where((e) =>
              e.value.kind == _kind &&
              (e.value.title.isEmpty ||
                  sameTitle(e.value.title, _title.text)))
          .firstOrNull
          ?.key ??
      _kind.label;

  bool get _asksName =>
      _kind == TravelDocumentKind.other && _choiceName == 'Another document';

  String? get _titleError =>
      _checked && _asksName && _title.text.trim().isEmpty
          ? 'Give it a name'
          : null;

  Future<void> _pickKind() async {
    final name = await showEditor<String>(
      context,
      (context) => SheetFrame(title: 'Kind of document', children: [
        RowBlock(children: [
          RowEntry(
            key: const ValueKey('kind_passport'),
            icon: Icons.badge_outlined,
            title: 'Passport',
            onTap: () => Navigator.pop(context, 'Passport'),
          ),
          for (final MapEntry(:key, :value) in _choices.entries)
            RowEntry(
              key: ValueKey('kind_$key'),
              icon: documentIcon(value.kind),
              title: key,
              selected: key == _choiceName,
              onTap: () => Navigator.pop(context, key),
            ),
        ]),
      ]),
    );
    if (name == null || !mounted) return;
    if (name == 'Passport') {
      final navigator = Navigator.of(context);
      final traveler = _travelerId!;
      navigator.pop();
      await PickPassportSheet.show(navigator.context,
          travelerId: traveler, country: _countries.firstOrNull);
      return;
    }
    final choice = _choices[name]!;
    setState(() {
      _kind = choice.kind;
      _title.text = choice.title;
    });
  }

  Future<void> _save(String tripId) async {
    setState(() => _checked = true);
    if (_titleError != null) return;
    setState(() => _busy = true);
    final server = ref.read(travelDocumentServerProvider);
    final fields = {
      'title': _title.text.trim(),
      'countries': _countries.toList(),
      'isForWholeTrip': _countries.isEmpty,
      'validUntil': TravelDocument.dateText(_until),
    };
    final file = _file;
    final done = await attemptWithDocuments(context, () async {
      final known = _saved ?? widget.document;
      final made = _saved = known != null
          ? await server.change(known.id, fields)
          : await server.addToTrip(tripId, _kind, fields,
              travelerId: _travelerId!, id: _newId);
      if (file != null) await server.setFile(made.id, file.bytes, file.name);
    }, failed: 'The document could not be saved', done: 'Document saved');
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(activeTripDocumentsProvider);
    if (docs == null || docs.travelers.isEmpty) {
      return const SheetFrame(title: 'Travel document', children: [
        Text('You can\'t change the documents of this trip any more.'),
      ]);
    }
    final old = widget.document;
    if (docs.travelers.every((t) => t.id != _travelerId)) {
      _travelerId = docs.travelers.first.id;
    }
    // Once it is saved, only its file is still to come
    final isNew = old == null && _saved == null;
    return SheetFrame(
      title: old == null ? 'Add travel document' : 'Change ${old.name}',
      hasChanges: () => !_busy && _signature != _start,
      footer: BusyButton(
        key: const ValueKey('document_save'),
        label: 'Save',
        busyLabel: 'Saving',
        busy: _busy,
        onPressed: () => _save(docs.trip.id),
      ),
      children: [
        if (old == null)
          ChoiceField(
            key: const ValueKey('document_kind'),
            label: 'Kind',
            value: _choiceName,
            onTap: _busy || !isNew ? null : _pickKind,
          ),
        if (_asksName)
          TextField(
            key: const ValueKey('document_title'),
            controller: _title,
            // Stays while the name happens to be one of the list
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
                labelText: 'Name',
                hintText: 'Such as Travel permit',
                errorText: _titleError),
          ),
        if (docs.travelers.length > 1 && isNew) ...[
          const GroupTitle('For'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in docs.travelers)
              TideChip(t.name,
                  key: ValueKey('document_for_${t.id}'),
                  outlined: true,
                  selected: t.id == _travelerId,
                  onTap: () => setState(() => _travelerId = t.id)),
          ]),
        ],
        const GroupTitle('Counts for'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          TideChip('Whole trip',
              key: const ValueKey('document_whole_trip'),
              outlined: true,
              selected: _countries.isEmpty,
              onTap: () => setState(_countries.clear)),
          for (final v in docs.visits)
            TideChip(v.name,
                key: ValueKey('document_in_${v.code}'),
                outlined: true,
                selected: _countries.contains(v.code),
                onTap: () => setState(() => _countries.contains(v.code)
                    ? _countries.remove(v.code)
                    : _countries.add(v.code))),
        ]),
        DocumentDateField(
          key: const ValueKey('document_until'),
          label: 'Valid until',
          hint: 'Optional',
          value: _until,
          isOptional: true,
          onChanged: (day) => setState(() => _until = day),
        ),
        DocumentFileField(
          picked: _file,
          document: old,
          enabled: !_busy,
          onChanged: (file) => setState(() => _file = file),
        ),
        const NoteBanner(
          icon: Icons.lock_outline_rounded,
          title: 'Private to this trip',
          text: 'Its traveler, Editors and coordinators can open it. Other '
              'travelers never can.',
        ),
      ],
    );
  }
}
