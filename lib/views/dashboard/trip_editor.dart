import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/code_generator.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../services/offline/attachment_cache_service.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../common/docs_and_links_section.dart';
import '../common/item_tabs.dart';
import 'transport_type.dart';
import '../ui/ui.dart';
import 'trip_photo_editor.dart';

/// Opens [trip], or a new one.
Future<void> openTripEditor(BuildContext context,
        {Trip? trip, ItemTab tab = ItemTab.details}) =>
    showEditor(context, (_) => TripEditor(trip: trip, initialTab: tab));

class TripEditor extends ConsumerStatefulWidget {
  final Trip? trip;
  final ItemTab initialTab;

  const TripEditor(
      {super.key, this.trip, this.initialTab = ItemTab.details});

  @override
  ConsumerState<TripEditor> createState() => _TripEditorState();
}

class _TripEditorState extends ConsumerState<TripEditor> {
  late final _title = TextEditingController(text: widget.trip?.title);
  late final _destination =
      TextEditingController(text: widget.trip?.destination);
  late final _start =
      TextEditingController(text: widget.trip?.startLocation ?? _home);
  late final _end =
      TextEditingController(text: widget.trip?.endLocation ?? _home);
  late DateTime? _from = widget.trip?.startDate;
  late DateTime? _to = widget.trip?.endDate;
  late String _notes = widget.trip?.notes ?? '';
  late List<String> _links = [...?widget.trip?.links];
  late List<String> _attachments = [...?widget.trip?.attachments];
  late Map<String, AttachmentMeta> _meta =
      widget.trip?.attachmentMeta ?? const {};
  MemberRole _role = MemberRole.editor;
  TransportType _arrival = TransportType.flight;
  TransportType _departure = TransportType.flight;
  bool _checked = false;
  bool _saving = false;
  bool _photoBusy = false;
  String? _failure;

  String? get _home {
    if (widget.trip != null) return null;
    final home = ref.read(userHomeLocationProvider);
    return home == null || home.trim().isEmpty ? null : 'Home';
  }

  /// What the fields said when the editor was opened
  late final String _before = _state;

  String get _state => [
        _title.text,
        _destination.text,
        _start.text,
        _end.text,
        _from,
        _to,
        if (widget.trip == null) _notes,
        _links,
        _arrival,
        _departure,
      ].join('\n');

  /// The trip as it is stored now.
  Trip? get _stored =>
      ref
          .read(userTripsProvider)
          .value
          ?.where((t) => t.id == widget.trip?.id)
          .firstOrNull ??
      widget.trip;

  bool get _canEdit =>
      widget.trip == null ||
      (_stored!.getRole(ref.read(currentUserIdProvider))?.canEdit ?? false);

  @override
  void initState() {
    super.initState();
    _before;
    _destination.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_title, _destination, _start, _end]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _titleError =>
      _checked && _title.text.trim().isEmpty ? 'Add a name to save.' : null;

  Future<void> _pickDates() async {
    final now = DateUtils.dateOnly(ref.read(currentTimeProvider));
    final first = DateTime(2000);
    final range = await showDateRangePicker(
      context: context,
      firstDate: first,
      lastDate: DateTime(now.year + 20),
      currentDate: now,
      initialDateRange: _from == null
          ? null
          : DateTimeRange(start: _from!, end: _to ?? _from!),
      helpText: 'Trip dates',
      saveText: 'Done',
    );
    if (range != null) {
      setState(() {
        _from = range.start;
        _to = range.end;
      });
    }
  }

  Future<void> _save() async {
    setState(() {
      _checked = true;
      _failure = null;
    });
    if (_title.text.trim().isEmpty || _from == null || _to == null) return;
    setState(() => _saving = true);
    try {
      final done = widget.trip == null
          ? await _create()
          : await _update().then((_) => 'Trip saved');
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      debugPrint('Could not save a trip: $e');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failure = 'The trip could not be saved. Check your connection and '
            'try again.';
      });
    }
  }

  String get _place => _destination.text.trim().isEmpty
      ? _title.text.trim()
      : _destination.text.trim();

  Future<void> _update() => ref.read(tripRepositoryProvider).updateTrip(
        _stored!.copyWith(
          title: _title.text.trim(),
          destination: _place,
          // Empty rather than null, which would keep the old value
          startLocation: _start.text.trim(),
          endLocation: _end.text.trim(),
          startDate: _from,
          endDate: _to,
          links: _links,
          attachments: _attachments,
          attachmentMeta: _meta.keepFor(_attachments),
          updatedAt: DateTime.now(),
          lastModifiedAt: DateTime.now(),
          lastModifiedSource: 'ui',
        ),
      );

  Future<void> _saveNotes(String notes) =>
      ref.read(tripRepositoryProvider).updateTrip(_stored!.copyWith(
            // Empty rather than null, which would keep the old notes
            notes: notes,
            updatedAt: DateTime.now(),
            lastModifiedAt: DateTime.now(),
            lastModifiedSource: 'ui',
          ));

  Future<String> _create() async {
    final userId = ref.read(currentUserIdProvider);
    final repo = ref.read(tripRepositoryProvider);
    final active = ref.read(activeTripIdProvider.notifier);
    String? text(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final now = DateTime.now();
    final trip = Trip(
      id: 'trip_${now.millisecondsSinceEpoch}',
      title: _title.text.trim(),
      destination: _place,
      startDate: _from!,
      endDate: _to!,
      ownerId: userId,
      inviteCode: CodeGenerator.generateInviteCode(),
      defaultInviteRole: _role,
      members: {userId: MemberRole.owner},
      startLocation: text(_start),
      endLocation: text(_end),
      notes: _notes.trim().isEmpty ? null : _notes.trim(),
      links: _links,
      attachments: _attachments,
      attachmentMeta: _meta.keepFor(_attachments),
      createdAt: now,
      updatedAt: now,
    );
    await repo.createTrip(trip);
    await _addPlaceholder(trip, arrival: true);
    await _addPlaceholder(trip, arrival: false);
    active.selectTrip(trip.id);
    return '${trip.title} is ready to plan';
  }

  /// The way there or back, to be filled in later
  Future<void> _addPlaceholder(Trip trip, {required bool arrival}) async {
    final repo = ref.read(tripRepositoryProvider);
    final method = arrival ? _arrival : _departure;
    final day = arrival ? trip.startDate : trip.endDate;
    DateTime at(int hour, int minute) =>
        DateTime(day.year, day.month, day.day, hour, minute);
    final key = arrival ? 'arr' : 'dep';
    if (method == TransportType.flight) {
      await repo.addFlight(Flight(
        id: 'flt_${key}_${trip.id}',
        tripId: trip.id,
        airline: arrival ? 'Arrival Airline (TBD)' : 'Return Airline (TBD)',
        flightNumber: 'FLIGHT TBD',
        departureAirport: arrival ? 'Origin City' : trip.destination,
        arrivalAirport: arrival ? trip.destination : 'Home City',
        departureTime: arrival ? at(8, 0) : at(18, 0),
        arrivalTime: arrival ? at(11, 30) : at(21, 30),
        bookingRef: 'PENDING',
        notes: arrival
            ? 'Primary arrival flight placeholder. Tap to update flight numbers and schedule.'
            : 'Return departure flight placeholder. Tap to update flight numbers and schedule.',
      ));
    } else {
      await repo.addActivity(Activity(
        id: 'act_${key}_${trip.id}',
        tripId: trip.id,
        date: day,
        startTime: arrival ? '11:30' : '18:00',
        title: '${arrival ? 'Arrival' : 'Departure'} by ${method.displayName}',
        category: ActivityCategory.transport,
        location: trip.destination,
        bookingStatus: BookingStatus.planned,
        notes: arrival
            ? 'Primary arrival transport placeholder. Tap to update details.'
            : 'Return departure transport placeholder. Tap to update details.',
      ));
    }
  }

  Future<void> _choosePhoto() async {
    final url = await pickTripPhoto(context, widget.trip!.id);
    if (url == null || !mounted) return;
    await _storePhoto(url, 'Your photo is on the trip');
  }

  Future<void> _removePhoto() async {
    if (await confirm(context,
        title: 'Remove the photo?',
        text: 'Everyone sees the drawing for the destination again.',
        action: 'Remove',
        destructive: true)) {
      // Empty rather than null, which would keep the photo
      await _storePhoto('', 'Photo removed');
    }
  }

  Future<void> _storePhoto(String url, String done) async {
    setState(() => _photoBusy = true);
    try {
      await ref
          .read(tripRepositoryProvider)
          .updateTrip(_stored!.copyWith(
            coverImageUrl: url,
            updatedAt: DateTime.now(),
            lastModifiedAt: DateTime.now(),
            lastModifiedSource: 'ui',
          ))
          .timeout(const Duration(seconds: 20));
      if (mounted) showMessage(context, done);
    } catch (e) {
      debugPrint('Could not store the trip photo: $e');
      if (mounted) {
        showMessage(context,
            'The picture could not be changed. Check your connection.');
      }
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(userTripsProvider);
    ref.watch(currentUserIdProvider);
    final trip = _stored;
    final canEdit = _canEdit;
    return ItemSheet(
      title: trip?.title ?? 'New trip',
      initialTab: widget.initialTab,
      canEdit: canEdit,
      details: canEdit ? _fields(trip) : _facts(trip!),
      notes: trip == null ? _notes : trip.notes ?? '',
      onNotesChanged: (notes) => setState(() => _notes = notes),
      onSaveNotes: trip == null ? null : _saveNotes,
      documents: _attachments.length,
      links: _links.length,
      docs: DocsAndLinksSection(
        links: _links,
        attachments: _attachments,
        attachmentMeta: _meta,
        tripId: trip?.id,
        canUpload: canEdit,
        canEdit: canEdit,
        onSaveAttachment: trip == null || !canEdit
            ? null
            : (attachment, {replaces, meta}) => saveAttachment(
                  ref.read(tripRepositoryProvider),
                  _stored!,
                  attachment,
                  replaces: replaces,
                  meta: meta,
                ),
        onLinksChanged: (links) => setState(() => _links = links),
        onAttachmentsChanged: (attachments) =>
            setState(() => _attachments = attachments),
        onAttachmentMetaChanged: (meta) => setState(() => _meta = meta),
      ),
      hasChanges: canEdit ? () => _state != _before && !_saving : null,
      footer: canEdit
          ? BusyButton(
              key: const ValueKey('save_trip'),
              label: trip == null ? 'Create trip' : 'Save',
              busyLabel: 'Saving',
              busy: _saving,
              onPressed: _save,
            )
          : null,
    );
  }

  Widget _picture(Trip? trip) => ClipRRect(
        borderRadius: BorderRadius.circular(TideRadius.control),
        child: SizedBox(
          height: 110,
          width: double.infinity,
          child: TripPicture(
              scene: TripScene.forDestination(_destination.text),
              photoUrl: trip?.coverImageUrl),
        ),
      );

  List<Widget> _facts(Trip trip) => [
        _picture(trip),
        RowBlock(children: [
          RowEntry(icon: Icons.place_outlined, title: trip.destination),
          RowEntry(
            icon: Icons.calendar_today_outlined,
            title: DateFormatters.tripDates(trip.startDate, trip.endDate,
                now: ref.read(currentTimeProvider)),
            subtitle: _length(trip.startDate, trip.endDate),
          ),
          if (trip.startLocation?.isNotEmpty ?? false)
            RowEntry(
                icon: Icons.home_outlined,
                title: trip.startLocation!,
                subtitle: 'Starting from'),
          if (trip.endLocation?.isNotEmpty ?? false)
            RowEntry(
                icon: Icons.home_outlined,
                title: trip.endLocation!,
                subtitle: 'Returning to'),
        ]),
      ];

  static String _length(DateTime from, DateTime to) {
    final days = DateTime.utc(to.year, to.month, to.day)
            .difference(DateTime.utc(from.year, from.month, from.day))
            .inDays +
        1;
    return days == 1 ? '1 day' : '$days days';
  }

  List<Widget> _fields(Trip? trip) {
    final hasPhoto = trip?.coverImageUrl?.isNotEmpty ?? false;
    final missingDates = _checked && _from == null;
    String day(DateTime? date) =>
        date == null ? '' : DateFormatters.fullDate.format(date);
    final picture = TintPanel(
      icon: Icons.image_outlined,
      title: 'Trip picture',
      children: [
        _picture(trip),
        if (trip == null)
          Text(
            'Follows the destination. You can use your own photo once the '
            'trip is created.',
            style: TideText.detail.copyWith(color: context.tide.inkMuted),
          )
        else
          ButtonRow(children: [
            OutlinedButton.icon(
              key: const ValueKey('trip_photo_choose'),
              onPressed: _photoBusy ? null : _choosePhoto,
              icon: const Icon(Icons.photo_outlined),
              label: Text(hasPhoto ? 'Change photo' : 'Use your own photo'),
            ),
            if (hasPhoto)
              TextButton(
                key: const ValueKey('trip_photo_remove'),
                style: dangerTextButton(context),
                onPressed: _photoBusy ? null : _removePhoto,
                child: const Text('Remove photo'),
              ),
          ]),
      ],
    );
    return [
      if (_failure != null)
        NoteBanner(
            icon: Icons.error_outline_rounded,
            tone: NoteTone.bad,
            title: _failure!),
      if (trip != null) picture,
      TextField(
        key: const ValueKey('trip_name_field'),
        controller: _title,
        autofocus: trip == null,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.next,
        onChanged: (_) {
          if (_checked) setState(() {});
        },
        decoration: InputDecoration(
            labelText: 'Name',
            hintText: 'Such as Summer in Italy',
            errorText: _titleError),
      ),
      TextField(
        key: const ValueKey('trip_destination_field'),
        controller: _destination,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(
            labelText: 'Destination',
            hintText: 'City, region or country',
            suffixIcon: Icon(Icons.place_outlined, size: 20)),
      ),
      FieldPair(
        ChoiceField(
          key: const ValueKey('trip_from_field'),
          label: 'From',
          value: day(_from),
          icon: Icons.calendar_today_outlined,
          error: missingDates ? 'Choose the dates.' : null,
          onTap: _pickDates,
        ),
        ChoiceField(
          key: const ValueKey('trip_to_field'),
          label: 'To',
          value: day(_to),
          icon: Icons.calendar_today_outlined,
          onTap: _pickDates,
        ),
      ),
      FieldPair(
        TextField(
          key: const ValueKey('trip_start_location_field'),
          controller: _start,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
              labelText: 'Starting from', hintText: 'City or address'),
        ),
        TextField(
          key: const ValueKey('trip_end_location_field'),
          controller: _end,
          decoration: const InputDecoration(
              labelText: 'Returning to', hintText: 'City or address'),
        ),
      ),
      if (trip == null) ...[
        FieldPair(
          _transport('Getting there', _arrival,
              (t) => setState(() => _arrival = t)),
          _transport('Getting back', _departure,
              (t) => setState(() => _departure = t)),
        ),
        const GroupTitle('People who join can'),
        Segments<MemberRole>(
          items: const {
            MemberRole.editor: 'Change plans',
            MemberRole.viewer: 'Only look',
          },
          selected: _role,
          onChanged: (role) => setState(() => _role = role),
        ),
        picture,
      ],
    ];
  }

  Widget _transport(String label, TransportType value,
          ValueChanged<TransportType> onChanged) =>
      Builder(
        builder: (context) => ChoiceField(
          label: label,
          value: value.displayName,
          onTap: () => showActions(
              context,
              [
                for (final type in TransportType.values)
                  MenuAction(
                      type.icon, type.displayName, () => onChanged(type),
                      checked: type == value),
              ],
              title: label),
        ),
      );
}

/// Whether the own photo of [trip] is on this device
Future<void> saveTripPhotoOffline(Trip trip) async {
  final url = trip.coverImageUrl;
  if (url == null || url.isEmpty) return;
  try {
    await AttachmentCacheService().downloadAndCache(url);
  } catch (e) {
    debugPrint('Could not save the trip photo: $e');
  }
}
