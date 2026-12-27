import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/plan_actions.dart';
import '../../state/trip_providers.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'group_item_controls_section.dart';
import 'group_party_details_section.dart';
import 'item_tabs.dart';
import 'modification_source_badge.dart';
import 'open_editors.dart';
import 'plan_editor.dart';

class AddStaySheet extends ConsumerStatefulWidget {
  final Stay? stayToEdit;
  final DateTime? initialCheckInDate;
  final DateTime? initialCheckOutDate;
  final ItemTab initialTab;

  const AddStaySheet({
    super.key,
    this.stayToEdit,
    this.initialCheckInDate,
    this.initialCheckOutDate,
    this.initialTab = ItemTab.details,
  });

  @override
  ConsumerState<AddStaySheet> createState() => _AddStaySheetState();
}

class _AddStaySheetState extends ConsumerState<AddStaySheet>
    with PlanEditor<AddStaySheet> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _code = TextEditingController();

  // Only for a night in the air
  final _airline = TextEditingController();
  final _number = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();

  late StayType _type;
  late DateTime _checkIn;
  late DateTime _checkOut;
  TimeOfDay _timeIn = const TimeOfDay(hour: 15, minute: 0);
  TimeOfDay _timeOut = const TimeOfDay(hour: 11, minute: 0);
  bool _addsEntries = true;

  Stay? get _edited => widget.stayToEdit;

  @override
  Object? get original => _edited;

  @override
  GroupItemType get type => GroupItemType.stay;

  @override
  AttachmentCategory get documentCategory =>
      AttachmentCategory.hotelConfirmation;

  List<TextEditingController> get _controllers =>
      [_name, _address, _code, _airline, _number, _from, _to];

  @override
  List<Object?> get fields => [
        for (final c in _controllers) c.text,
        _type,
        _checkIn,
        _checkOut,
        _timeIn,
        _timeOut,
      ];

  @override
  void initState() {
    super.initState();
    final edit = _edited;
    if (edit != null) {
      _type = edit.type;
      _name.text = edit.name;
      _address.text = edit.address ?? '';
      _code.text = edit.confirmationCode ?? '';
      notes = edit.notes ?? '';
      links = [...edit.links];
      attachments = [...edit.attachments];
      attachmentMeta = edit.attachmentMeta;
      _checkIn = edit.checkInDate;
      _checkOut = edit.checkOutDate;
      _timeIn = parseTime(edit.checkInTime) ?? _timeIn;
      _timeOut = parseTime(edit.checkOutTime) ?? _timeOut;
      visibleToGroup = edit.isVisibleToGroup;
      final flight = edit.overnightFlight;
      if (flight != null) {
        _airline.text = flight.airline;
        _number.text = flight.flightNumber;
        _from.text = flight.departureAirport;
        _to.text = flight.arrivalAirport;
      }
    } else {
      _type = StayType.hotel;
      final trip = ref.read(activeTripProvider);
      visibleToGroup = trip?.groupDefaultVisibility.defaultItemVisible ?? true;
      _checkIn =
          widget.initialCheckInDate ?? trip?.startDate ?? DateTime.now();
      _checkOut = widget.initialCheckOutDate ??
          DateTime(_checkIn.year, _checkIn.month, _checkIn.day + 1);
    }
    startEditor();
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _inAir => _type == StayType.overnightFlight;

  int get _nights => DateTime.utc(_checkOut.year, _checkOut.month, _checkOut.day)
      .difference(DateTime.utc(_checkIn.year, _checkIn.month, _checkIn.day))
      .inDays;

  String? get _nameError {
    if (!checked) return null;
    if (_inAir) {
      return _number.text.trim().isEmpty
          ? 'Add the flight number to save.'
          : null;
    }
    return _name.text.trim().isEmpty ? 'Add a name to save.' : null;
  }

  String? get _datesError =>
      checked && _nights < 1 ? 'Pick a day after check-in.' : null;

  // ---------- Check-in and check-out on the timeline

  List<Activity> get _linked => _edited == null
      ? const []
      : [
          for (final a in ref.read(activeTripActivitiesProvider).value ??
              const <Activity>[])
            if (a.stayId == _edited!.id ||
                _edited!.linkedActivityIds.contains(a.id))
              a,
        ];

  Activity? get _entryIn => _linked.where((a) {
        final title = a.title.toLowerCase();
        return title.contains('check-in') ||
            title.contains('check in') ||
            a.id.endsWith('_in');
      }).firstOrNull;

  Activity? get _entryOut => _linked.where((a) {
        final title = a.title.toLowerCase();
        return title.contains('check-out') ||
            title.contains('checkout') ||
            title.contains('check out') ||
            a.id.endsWith('_out');
      }).firstOrNull;

  /// Adds the entry for a new stay, or moves the one there is along with the
  /// stay. Returns its id.
  Future<String?> _storeEntry(Stay stay, {required bool arriving}) async {
    final existing = arriving ? _entryIn : _entryOut;
    if (existing == null && (_edited != null || !_addsEntries)) return null;
    final title = '${arriving ? 'Check-in' : 'Check-out'}: ${stay.name}';
    final date = arriving ? stay.checkInDate : stay.checkOutDate;
    final time = storedTime(arriving ? _timeIn : _timeOut);
    final place = stay.address ?? stay.name;
    if (existing == null) {
      final id =
          'act_${DateTime.now().millisecondsSinceEpoch + (arriving ? 0 : 1)}'
          '_${arriving ? 'in' : 'out'}';
      await ref.read(tripRepositoryProvider).addActivity(Activity(
            id: id,
            tripId: stay.tripId,
            date: date,
            startTime: time,
            title: title,
            category: ActivityCategory.stay,
            location: place,
            bookingStatus: BookingStatus.booked,
            confirmationRef: stay.confirmationCode,
            notes: stay.notes,
            stayId: stay.id,
          ));
      return id;
    }
    final own = existing.notes ?? '';
    await ref.read(planActionsProvider).save(existing.copyWith(
          stayId: stay.id,
          date: date,
          startTime: time,
          title: title,
          location: place,
          bookingStatus: BookingStatus.booked,
          confirmationRef: stay.confirmationCode,
          // Notes the user wrote for the check-in itself stay.
          notes: own.isEmpty || own == _edited?.notes ? stay.notes : null,
        ));
    return existing.id;
  }

  Flight _nightFlight(Trip trip) {
    final before = _edited?.overnightFlight;
    DateTime on(DateTime day, DateTime? time, int hour) => DateTime(day.year,
        day.month, day.day, time?.hour ?? hour, time?.minute ?? 0);
    final leaves = on(_checkIn, before?.departureTime, 21);
    final lands = on(_checkOut, before?.arrivalTime, 14);
    final airline =
        _airline.text.trim().isEmpty ? 'Airline' : _airline.text.trim();
    return before?.copyWith(
          airline: airline,
          flightNumber: _number.text.trim(),
          departureAirport: _from.text.trim(),
          arrivalAirport: _to.text.trim(),
          departureTime: leaves,
          arrivalTime: lands,
          isOvernight: true,
        ) ??
        Flight(
          id: 'flt_${DateTime.now().millisecondsSinceEpoch}',
          tripId: trip.id,
          airline: airline,
          flightNumber: _number.text.trim(),
          departureAirport: _from.text.trim(),
          arrivalAirport: _to.text.trim(),
          departureTime: leaves,
          arrivalTime: lands,
          isOvernight: true,
        );
  }

  Future<void> _save(Trip trip) async {
    setState(() => checked = true);
    if (_nameError != null || _datesError != null) return;
    final edit = _edited;
    String? text(String value) => value.trim().isEmpty ? null : value.trim();
    final stay = Stay(
      id: edit?.id ?? 'stay_${DateTime.now().millisecondsSinceEpoch}',
      tripId: edit != null && edit.ownedByCoordinators
          ? edit.tripId
          : trip.id,
      type: _type,
      name: _inAir
          ? 'Flight ${_number.text.trim()} (Overnight)'
          : _name.text.trim(),
      address: text(_address.text),
      checkInDate: _checkIn,
      checkInTime: storedTime(_timeIn),
      checkOutDate: _checkOut,
      checkOutTime: storedTime(_timeOut),
      confirmationCode: text(_code.text),
      notes: text(notes),
      links: links,
      attachments: attachments,
      attachmentMeta: attachmentMeta.keepFor(attachments),
      overnightFlight: _inAir ? _nightFlight(trip) : null,
      linkedActivityIds: edit?.linkedActivityIds ?? const [],
      isVisibleToGroup: visibleToGroup,
      groupId: edit?.groupId,
      ownerTripId: edit?.ownerTripId,
      ownedByCoordinators: edit?.ownedByCoordinators ?? false,
      ownerPartyName: edit?.ownerPartyName,
      participantTripIds: edit?.participantTripIds,
      excludedTripIds: edit?.excludedTripIds ?? const [],
      promotedAt: edit?.promotedAt,
    );
    await save(stay.name, stay, () async {
      final entries = _inAir
          ? const <String?>[]
          : [
              await _storeEntry(stay, arriving: true),
              await _storeEntry(stay, arriving: false),
            ];
      final complete = stay.copyWith(
          linkedActivityIds:
              {...stay.linkedActivityIds, ...entries.nonNulls}.toList());
      await (edit == null
          ? ref.read(tripRepositoryProvider).addStay(complete)
          : ref.read(planActionsProvider).save(complete));
    });
  }

  Future<void> _pickDates(Trip trip) async {
    final first = DateUtils.addDaysToDate(trip.startDate, -2);
    final last = DateUtils.addDaysToDate(trip.endDate, 2);
    final range = await showDateRangePicker(
      context: context,
      firstDate: _checkIn.isBefore(first) ? _checkIn : first,
      lastDate: _checkOut.isAfter(last) ? _checkOut : last,
      initialDateRange: _checkOut.isBefore(_checkIn)
          ? null
          : DateTimeRange(start: _checkIn, end: _checkOut),
      helpText: _inAir ? 'Night flight' : 'Nights you stay',
      saveText: 'Done',
    );
    if (range == null) return;
    setState(() {
      _checkIn = range.start;
      _checkOut = range.end;
    });
  }

  // ---------- Layout

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(activeTripProvider);
    if (trip == null) return const SizedBox.shrink();
    ref.watch(activeTripActivitiesProvider);
    final edit = _edited;
    final editable = canEdit;
    final group = edit != null && edit.isGroupItem;

    return ItemSheet(
      title: edit?.name ?? 'Add stay',
      initialTab: widget.initialTab,
      canEdit: editable,
      note: edit == null || !edit.isModifiedByMcp
          ? null
          : Align(
              alignment: Alignment.centerLeft,
              child: ModificationSourceBadge(
                  lastModifiedAt: edit.lastModifiedAt,
                  lastModifiedSource: edit.lastModifiedSource),
            ),
      hasChanges: () => editable && hasChanges,
      notes: notes,
      onNotesChanged: changeNotes,
      onSaveNotes: notesSaver,
      documents: attachments.length,
      links: links.length,
      docs: docs,
      footer: editable ? footer(() => _save(trip)) : null,
      details: [
        if (group && !editable)
          SharedItemNote(owner: ownerOf(edit), type: type),
        if (editable) ..._form(trip) else ..._facts(edit!),
        GroupItemControlsSection(
          itemType: type,
          item: edit,
          isVisibleToGroup: visibleToGroup,
          onVisibilityChanged: (v) => setState(() => visibleToGroup = v),
          quickAddLabel: 'Add my check-in',
          onQuickAdd: group
              ? () => openActivityEditor(
                    context,
                    date: edit.checkInDate,
                    title: 'Check-in: ${edit.name}',
                    category: ActivityCategory.stay,
                  )
              : null,
        ),
        if (group)
          GroupPartyDetailsSection(
              groupId: edit.groupId!, itemType: type, itemId: edit.id),
        if (edit != null && editable) deleteButton('Delete stay'),
      ],
    );
  }

  List<Widget> _facts(Stay s) {
    final address = s.address ?? '';
    final code = s.confirmationCode ?? '';
    return [
      RowBlock(children: [
        if (address.isNotEmpty)
          FactRow(Icons.location_on_outlined, address, address: address),
        FactRow(
          Icons.calendar_today_outlined,
          '${DateFormatters.dayHeader.format(s.checkInDate)} – '
          '${DateFormatters.dayHeader.format(s.checkOutDate)}',
          subtitle: [
            nightsText(s.nights),
            if (s.checkInTime?.isNotEmpty ?? false)
              'check in from ${DateFormatters.formatTimeString(s.checkInTime!)}',
            if (s.checkOutTime?.isNotEmpty ?? false)
              'check out by ${DateFormatters.formatTimeString(s.checkOutTime!)}',
          ].join(', '),
        ),
        if (code.isNotEmpty)
          FactRow(Icons.confirmation_number_outlined, code,
              subtitle: 'Booking code', copies: code),
      ]),
    ];
  }

  List<Widget> _form(Trip trip) {
    final linked = _linked;
    return [
      Segments<StayType>(
        key: const ValueKey('stay_type'),
        items: {
          StayType.hotel: 'Hotel',
          StayType.rental: 'Rental',
          StayType.overnightFlight: 'Night flight',
          if (_edited?.type == StayType.nightTrain)
            StayType.nightTrain: 'Night train',
        },
        selected: _type,
        onChanged: (t) => setState(() => _type = t),
      ),
      if (_inAir) ...[
        FieldPair(
          TextField(
            controller: _airline,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
                labelText: 'Airline', hintText: 'Such as TAP'),
          ),
          TextField(
            key: const ValueKey('stay_flight_number_field'),
            controller: _number,
            textCapitalization: TextCapitalization.characters,
            onChanged: checked ? (_) => setState(() {}) : null,
            decoration: InputDecoration(
                labelText: 'Flight number',
                hintText: 'Such as TP202',
                errorText: _nameError),
          ),
        ),
        LocationField(
            controller: _from,
            label: 'From',
            hint: 'City or code',
            date: _checkIn),
        LocationField(
            controller: _to,
            label: 'To',
            hint: 'City or code',
            date: _checkOut),
      ] else ...[
        TextField(
          key: const ValueKey('stay_name_field'),
          controller: _name,
          autofocus: _edited == null,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          onChanged: checked ? (_) => setState(() {}) : null,
          decoration: InputDecoration(
              labelText: 'Name',
              hintText: 'Name of the hotel or rental',
              errorText: _nameError),
        ),
        LocationField(
            controller: _address, label: 'Address', date: _checkIn),
      ],
      FieldPair(
        DateField(
            key: const ValueKey('stay_check_in_date'),
            label: _inAir ? 'Departs' : 'Check in',
            value: _checkIn,
            onTap: () => _pickDates(trip)),
        _inAir
            ? DateField(
                key: const ValueKey('stay_check_out_date'),
                label: 'Arrives',
                value: _checkOut,
                error: _datesError,
                onTap: () => _pickDates(trip))
            : TimeField(
                key: const ValueKey('stay_check_in_time'),
                label: 'Time',
                value: _timeIn,
                onChanged: (t) => setState(() => _timeIn = t)),
      ),
      if (!_inAir) ...[
        if (_nights > 0) FieldNote(nightsText(_nights)),
        FieldPair(
          DateField(
              key: const ValueKey('stay_check_out_date'),
              label: 'Check out',
              value: _checkOut,
              error: _datesError,
              onTap: () => _pickDates(trip)),
          TimeField(
              key: const ValueKey('stay_check_out_time'),
              label: 'Time',
              value: _timeOut,
              onChanged: (t) => setState(() => _timeOut = t)),
        ),
      ],
      TextField(
        key: const ValueKey('stay_code_field'),
        controller: _code,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(labelText: 'Booking code'),
      ),
      if (_edited == null && !_inAir && PlanReceiver.of(context) == null)
        RowBlock(children: [
          SwitchEntry(
            key: const ValueKey('add_check_in_out'),
            title: 'Add check-in and check-out',
            subtitle: 'They move along when you change the stay',
            value: _addsEntries,
            onChanged: (v) => setState(() => _addsEntries = v),
          ),
        ]),
      if (_edited != null)
        RowBlock(children: [
          for (final a in linked)
            LinkedPlan(a,
                owner: _edited,
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 8)),
          RowEntry(
            key: const ValueKey('link_activity'),
            icon: Icons.add_link_rounded,
            title: 'Link an activity',
            subtitle: 'Check-in and check-out move along with the stay',
            onTap: () => linkPlanTo(context, ref, _edited!),
          ),
        ]),
    ];
  }
}
