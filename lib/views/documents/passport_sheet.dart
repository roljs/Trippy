import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/attachment_picker/attachment_picker.dart';
import '../../core/utils/countries.dart';
import '../../models/models.dart';
import '../../state/travel_documents.dart';
import '../common/country_picker.dart';
import '../../services/documents/passport_reader.dart';
import '../ui/ui.dart';
import 'document_parts.dart';

final passportReaderProvider =
    Provider<PassportReader>((ref) => const PassportReader());

/// Where a new passport goes: to the account, for [personName] or the user if
/// empty, or only to a trip
sealed class PassportPlace {}

class InAccount extends PassportPlace {
  final String personName;
  InAccount({this.personName = ''});
}

class InTrip extends PassportPlace {
  final String tripId;
  final String travelerId;
  final String travelerName;

  /// All of them if null
  final List<String>? countries;
  InTrip(this.tripId,
      {required this.travelerId, required this.travelerName, this.countries});
}

/// Adds a passport, changes the details of one, or puts a new passport in the
/// place of an old one. Closes with the saved passport.
class PassportSheet extends ConsumerStatefulWidget {
  final PassportPlace? place;
  final TravelDocument? passport;
  final bool isReplacing;

  const PassportSheet.add(PassportPlace this.place, {super.key})
      : passport = null,
        isReplacing = false;
  const PassportSheet.change(TravelDocument this.passport,
      {super.key, this.isReplacing = false})
      : place = null;

  static Future<TravelDocument?> showAdd(
          BuildContext context, PassportPlace place) =>
      showEditor(context, (_) => PassportSheet.add(place));

  static Future<TravelDocument?> showChange(
          BuildContext context, TravelDocument passport,
          {bool isReplacing = false}) =>
      showEditor(context,
          (_) => PassportSheet.change(passport, isReplacing: isReplacing));

  @override
  ConsumerState<PassportSheet> createState() => _PassportSheetState();
}

class _PassportSheetState extends ConsumerState<PassportSheet> {
  late final _name = TextEditingController(text: widget.passport?.fullName);
  final _number = TextEditingController();
  late String? _nationality = widget.passport?.nationality;
  late String? _issuedBy = widget.passport?.issuingCountry;
  DateTime? _born;
  late DateTime? _issuedOn =
      widget.isReplacing ? null : widget.passport?.issuedOn;
  late DateTime? _until =
      widget.isReplacing ? null : widget.passport?.validUntil;
  PickedAttachmentFile? _file;

  /// The same however often saving is tried
  final _newId = const Uuid().v4();
  TravelDocument? _saved;
  bool _inTrips = true;
  bool _checked = false;
  bool _busy = false;
  bool _isReading = false;

  /// Whether the details were read from the picture. Null if nobody tried.
  bool? _isRead;

  /// The number and birth date that are saved now. Loaded before they can be
  /// changed, so that saving never empties them by accident.
  PassportSecrets? _before;
  bool _secretsFailed = false;
  late String _start;

  bool get _hasSecrets =>
      widget.passport != null &&
      (widget.passport!.hasNumber || widget.passport!.hasBirthDate);

  @override
  void initState() {
    super.initState();
    if (_hasSecrets) _loadSecrets();
    _start = _signature;
  }

  @override
  void dispose() {
    _name.dispose();
    _number.dispose();
    super.dispose();
  }

  Future<void> _loadSecrets() async {
    setState(() => _secretsFailed = false);
    try {
      final found =
          await ref.read(travelDocumentFilesProvider).secrets(widget.passport!);
      if (!mounted) return;
      setState(() {
        _before = found;
        _born = found.birthDate;
        if (!widget.isReplacing) _number.text = found.number ?? '';
        _start = _signature;
      });
    } catch (e) {
      debugPrint('The details could not be loaded: ${e.runtimeType}');
      if (mounted) setState(() => _secretsFailed = true);
    }
  }

  String get _signature => [
        _name.text, _number.text, _nationality, _issuedBy, _born, _issuedOn, //
        _until, _file?.name,
      ].join('\u0000');

  bool get _canChangeSecrets => !_hasSecrets || _before != null;

  String? get _nationalityError =>
      _checked && _nationality == null ? 'Choose a country' : null;
  String? get _untilError => !_checked
      ? null
      : _until == null
          ? 'Add the date'
          : _issuedOn != null && !_until!.isAfter(_issuedOn!)
              ? 'Must be after it was issued'
              : null;

  Map<String, Object?> get _fields => {
        'fullName': _name.text.trim(),
        'nationality': _nationality,
        'issuingCountry': _issuedBy,
        'issuedOn': TravelDocument.dateText(_issuedOn),
        'validUntil': TravelDocument.dateText(_until),
        if (_canChangeSecrets) ...{
          'number': _number.text.trim(),
          'birthDate': TravelDocument.dateText(_born),
        },
        if (widget.place case InAccount(:final personName))
          'personName': personName,
      };

  Future<void> _save(bool isUsed) async {
    setState(() => _checked = true);
    if (_nationalityError != null || _untilError != null) return;
    setState(() => _busy = true);
    final server = ref.read(travelDocumentServerProvider);
    final file = _file;
    final inTrips = isUsed && _inTrips;
    final done = await attemptWithDocuments(context, () async {
      final known = _saved ?? widget.passport;
      final made = known != null
          ? await server.change(known.id, _fields,
              // The file goes there with the details
              inTrips: inTrips && file == null)
          : switch (widget.place!) {
              InAccount() => await server.addPassport(_fields, id: _newId),
              final InTrip place => await server.addToTrip(
                  place.tripId,
                  TravelDocumentKind.passport,
                  {..._fields, 'countries': ?place.countries},
                  travelerId: place.travelerId,
                  id: _newId),
            };
      _saved = made;
      if (file != null) {
        _saved = await server.setFile(made.id, file.bytes, file.name,
            inTrips: inTrips);
      }
    }, failed: 'The passport could not be saved', done: 'Passport saved');
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) Navigator.pop(context, _saved);
  }

  /// Fills in what the picture says. Whatever is not certain stays as it is.
  Future<void> _useFile(PickedAttachmentFile? file) async {
    final reader = ref.read(passportReaderProvider);
    final isPicture =
        file != null && !file.name.toLowerCase().endsWith('.pdf');
    final reads = isPicture && reader.canRead && _canChangeSecrets;
    setState(() {
      _file = file;
      _isRead = null;
      _isReading = reads;
    });
    if (!reads) return;
    final found = await reader.read(file.bytes);
    // Another picture was chosen meanwhile, or none
    if (!mounted || _file != file) return;
    setState(() {
      _isReading = false;
      _isRead = found != null;
      if (found == null) return;
      _name.text = found.fullName;
      _number.text = found.number;
      _nationality = found.nationality ?? _nationality;
      _issuedBy = found.issuingCountry ?? _issuedBy;
      _born = found.birthDate;
      _until = found.validUntil;
    });
  }

  Future<void> _pickCountry(
      String title, String? selected, ValueChanged<String> onPicked) async {
    final code = await pickCountry(context, title: title, selected: selected);
    if (code != null && mounted) setState(() => onPicked(code));
  }

  @override
  Widget build(BuildContext context) {
    final old = widget.passport;
    final uses = old == null || old.tripId != null
        ? const <PassportUse>[]
        : ref.watch(passportUsesProvider(old.id)).value ?? const [];
    final today = DateUtils.dateOnly(DateTime.now());
    final place = widget.place;
    return SheetFrame(
      title: old == null
          ? 'Add passport'
          : widget.isReplacing
              ? 'New passport'
              : 'Change passport',
      hasChanges: () => !_busy && _signature != _start,
      footer: BusyButton(
        key: const ValueKey('passport_save'),
        label: 'Save passport',
        busyLabel: 'Saving',
        busy: _busy,
        onPressed: () => _save(uses.isNotEmpty),
      ),
      children: [
        if (place case InTrip(:final travelerName))
          Text('For $travelerName, only in this trip. It isn\'t saved to an '
              'account.')
        else if (place case InAccount(:final personName)
            when personName.isNotEmpty)
          Text('For $personName'),
        DocumentFileField(
          picked: _file,
          document: widget.isReplacing ? null : old,
          enabled: !_busy,
          ofPassport: true,
          onChanged: _useFile,
        ),
        if (_isReading)
          const Row(spacing: TideSpace.s3, children: [
            SizedBox.square(
                dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            Expanded(child: Text('Reading the details on this phone')),
          ])
        else if (_isRead == true)
          const NoteBanner(
            key: ValueKey('passport_read'),
            icon: Icons.fact_check_outlined,
            title: 'Check the details',
            text: 'They were read from the picture, on this phone. The issue '
                'date isn\'t among them.',
          )
        else if (_isRead == false)
          const NoteBanner(
            key: ValueKey('passport_not_read'),
            tone: NoteTone.warn,
            title: 'The details couldn\'t be read',
            text: 'The picture is kept. Type the details, or take it again '
                'with the two lines at the bottom sharp and without glare.',
          ),
        TextField(
          key: const ValueKey('passport_name'),
          controller: _name,
          maxLength: 200,
          buildCounter: _noCounter,
          textCapitalization: TextCapitalization.words,
          autocorrect: false,
          decoration: const InputDecoration(
              labelText: 'Full name', hintText: 'As in the passport'),
        ),
        ChoiceField(
          key: const ValueKey('passport_nationality'),
          label: 'Nationality',
          value: _nationality == null ? null : Country.nameOf(_nationality!),
          hint: 'Choose a country',
          error: _nationalityError,
          onTap: () => _pickCountry('Nationality', _nationality, (code) {
            if (_issuedBy == null || _issuedBy == _nationality) {
              _issuedBy = code;
            }
            _nationality = code;
          }),
        ),
        if (_canChangeSecrets) ...[
          TextField(
            key: const ValueKey('passport_number_field'),
            controller: _number,
            maxLength: 50,
            buildCounter: _noCounter,
            // Keyboards would learn it
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Passport number'),
          ),
          DocumentDateField(
            key: const ValueKey('passport_born'),
            label: 'Date of birth',
            value: _born,
            last: today,
            isOptional: true,
            onChanged: (day) => setState(() => _born = day),
          ),
        ] else if (_secretsFailed)
          NoteBanner(
            tone: NoteTone.warn,
            title: 'The number couldn\'t be loaded',
            text: 'It stays as it is unless you try again.',
            action: TextButton(
                onPressed: _loadSecrets, child: const Text('Try again')),
          )
        else
          const LinearProgressIndicator(),
        ChoiceField(
          key: const ValueKey('passport_issuer'),
          label: 'Issued by',
          value: _issuedBy == null ? null : Country.nameOf(_issuedBy!),
          hint: 'Choose a country',
          onTap: () => _pickCountry(
              'Issued by', _issuedBy, (code) => _issuedBy = code),
        ),
        DocumentDateField(
          key: const ValueKey('passport_issued_on'),
          label: 'Issued on',
          hint: 'Optional',
          value: _issuedOn,
          last: today,
          isOptional: true,
          onChanged: (day) => setState(() => _issuedOn = day),
        ),
        DocumentDateField(
          key: const ValueKey('passport_until'),
          label: 'Valid until',
          value: _until,
          error: _untilError,
          onChanged: (day) => setState(() => _until = day),
        ),
        if (uses.isNotEmpty)
          RowBlock(children: [
            SwitchEntry(
              switchKey: const ValueKey('passport_in_trips'),
              title: uses.length == 1
                  ? 'Change it in ${uses.single.title} too'
                  : 'Change it in ${uses.length} trips too',
              subtitle: uses.length == 1
                  ? null
                  : uses.map((use) => use.title).join(', '),
              value: _inTrips,
              onChanged: _busy ? null : (on) => setState(() => _inTrips = on),
            ),
          ]),
      ],
    );
  }
}

Widget? _noCounter(BuildContext context,
        {required int currentLength,
        required bool isFocused,
        required int? maxLength}) =>
    null;
