import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/airport_timezone_helper.dart';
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

class AddFlightSheet extends ConsumerStatefulWidget {
  final Flight? flightToEdit;
  final ItemTab initialTab;

  const AddFlightSheet(
      {super.key, this.flightToEdit, this.initialTab = ItemTab.details});

  @override
  ConsumerState<AddFlightSheet> createState() => _AddFlightSheetState();
}

class _AddFlightSheetState extends ConsumerState<AddFlightSheet>
    with PlanEditor<AddFlightSheet> {
  final _airline = TextEditingController();
  final _number = TextEditingController();
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _terminal = TextEditingController();
  final _gate = TextEditingController();
  final _seat = TextEditingController();
  final _code = TextEditingController();

  late DateTime _departs;
  late DateTime _arrives;
  bool _addsRideThere = false;
  bool _addsRideBack = false;

  Flight? get _edited => widget.flightToEdit;

  @override
  Object? get original => _edited;

  @override
  GroupItemType get type => GroupItemType.flight;

  @override
  AttachmentCategory get documentCategory => AttachmentCategory.boardingPass;

  List<TextEditingController> get _controllers =>
      [_airline, _number, _from, _to, _terminal, _gate, _seat, _code];

  @override
  List<Object?> get fields => [
        for (final c in _controllers) c.text,
        _departs,
        _arrives,
        _addsRideThere,
        _addsRideBack,
      ];

  @override
  void initState() {
    super.initState();
    final edit = _edited;
    if (edit != null) {
      _airline.text = edit.airline;
      _number.text = edit.flightNumber;
      _from.text = edit.departureAirport;
      _to.text = edit.arrivalAirport;
      _terminal.text = edit.terminal ?? '';
      _gate.text = edit.gate ?? '';
      _seat.text = edit.seat ?? '';
      _code.text = edit.bookingRef ?? '';
      notes = edit.notes ?? '';
      links = [...edit.links];
      attachments = [...edit.attachments];
      attachmentMeta = edit.attachmentMeta;
      _departs = edit.departureTime;
      _arrives = edit.arrivalTime;
      visibleToGroup = edit.isVisibleToGroup;
    } else {
      final trip = ref.read(activeTripProvider);
      visibleToGroup = trip?.groupDefaultVisibility.defaultItemVisible ?? true;
      final start = trip?.startDate ?? DateTime.now();
      _departs = DateTime(start.year, start.month, start.day, 10);
      _arrives = DateTime(start.year, start.month, start.day, 14);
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

  String? get _airlineError =>
      checked && _airline.text.trim().isEmpty ? 'Add the airline to save.' : null;

  // ---------- Rides to and from the airport

  List<Activity> get _rides => _edited == null
      ? const []
      : [
          for (final a in ref.read(activeTripActivitiesProvider).value ??
              const <Activity>[])
            if (a.flightId == _edited!.id ||
                _edited!.linkedActivityIds.contains(a.id))
              a,
        ];

  Activity? get _rideThere => _rides.where((a) {
        final title = a.title.toLowerCase();
        return title.contains('to airport') ||
            title.contains('hotel to') ||
            a.transportDirection == 'to_airport' ||
            a.id.contains('dep_xfer');
      }).firstOrNull;

  Activity? get _rideBack => _rides.where((a) {
        final title = a.title.toLowerCase();
        return title.contains('airport to') ||
            title.contains('to hotel') ||
            a.transportDirection == 'from_airport' ||
            a.id.contains('arr_xfer');
      }).firstOrNull;

  /// Adds the ride, or moves the one there is along with the flight. Returns
  /// its id.
  Future<String?> _storeRide(Flight flight, {required bool there}) async {
    final existing = there ? _rideThere : _rideBack;
    if (existing == null && !(there ? _addsRideThere : _addsRideBack)) {
      return null;
    }
    final edit = _edited;
    final airport = there ? flight.departureAirport : flight.arrivalAirport;
    final time = there
        ? flight.departureTime.subtract(const Duration(hours: 2))
        : flight.arrivalTime.add(const Duration(minutes: 45));
    final name = airport.isEmpty ? (there ? 'Departure' : 'Arrival') : airport;
    final title = there
        ? 'Transport: Hotel to $name Airport'
        : 'Transport: $name Airport to Hotel';
    final about = there
        ? 'Ground transfer to airport for flight ${flight.airline} '
            '${flight.flightNumber}'
        : 'Ground transfer from airport to hotel after flight '
            '${flight.airline} ${flight.flightNumber}';
    final repo = ref.read(tripRepositoryProvider);
    if (existing == null) {
      final id = 'act_${DateTime.now().millisecondsSinceEpoch + (there ? 0 : 1)}'
          '_${there ? 'dep' : 'arr'}_xfer';
      await repo.addActivity(Activity(
        id: id,
        tripId: flight.tripId,
        flightId: flight.id,
        date: DateUtils.dateOnly(time),
        startTime: storedTime(TimeOfDay.fromDateTime(time)),
        title: title,
        category: ActivityCategory.transport,
        location: '$name Airport',
        notes: about,
        bookingStatus: BookingStatus.planned,
      ));
      return id;
    }
    final moved = there
        ? flight.departureTime != edit?.departureTime ||
            airport != edit?.departureAirport
        : flight.arrivalTime != edit?.arrivalTime ||
            airport != edit?.arrivalAirport;
    if (moved) {
      // What the user wrote themself stays.
      final ours = existing.title.startsWith('Transport:');
      await ref.read(planActionsProvider).save(existing.copyWith(
            flightId: flight.id,
            date: DateUtils.dateOnly(time),
            startTime: storedTime(TimeOfDay.fromDateTime(time)),
            title: ours ? title : null,
            location: ours ? '$name Airport' : null,
            notes: (existing.notes ?? '').isEmpty ||
                    existing.notes!.startsWith('Ground transfer ')
                ? about
                : null,
          ));
    }
    return existing.id;
  }

  Future<void> _save(Trip? trip) async {
    setState(() => checked = true);
    if (_airlineError != null) return;
    final edit = _edited;
    String? text(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final flight = Flight(
      id: edit?.id ?? 'flt_${DateTime.now().millisecondsSinceEpoch}',
      tripId: edit != null && edit.ownedByCoordinators
          ? edit.tripId
          : trip?.id ?? edit?.tripId ?? '',
      airline: _airline.text.trim(),
      flightNumber: _number.text.trim(),
      departureAirport: _from.text.trim(),
      arrivalAirport: _to.text.trim(),
      departureTime: _departs,
      arrivalTime: _arrives,
      isOvernight: !DateUtils.isSameDay(_departs, _arrives),
      isNightStay: edit?.isNightStay ?? false,
      isMainArrival: edit?.isMainArrival ?? false,
      isMainDeparture: edit?.isMainDeparture ?? false,
      terminal: text(_terminal),
      gate: text(_gate),
      seat: text(_seat),
      bookingRef: text(_code),
      notes: notes.trim().isEmpty ? null : notes.trim(),
      links: links,
      attachments: attachments,
      attachmentMeta: attachmentMeta.keepFor(attachments),
      linkedActivityIds: edit?.linkedActivityIds ?? const [],
      isVisibleToGroup: visibleToGroup,
      groupId: edit?.groupId,
      journeyPart: edit?.journeyPart,
      ownerTripId: edit?.ownerTripId,
      ownedByCoordinators: edit?.ownedByCoordinators ?? false,
      ownerPartyName: edit?.ownerPartyName,
      participantTripIds: edit?.participantTripIds,
      excludedTripIds: edit?.excludedTripIds ?? const [],
      promotedAt: edit?.promotedAt,
    );
    await save(flightName(flight), flight, () async {
      final there = await _storeRide(flight, there: true);
      final back = await _storeRide(flight, there: false);
      final complete = flight.copyWith(
          linkedActivityIds:
              {...flight.linkedActivityIds, ?there, ?back}.toList());
      await (edit == null
          ? ref.read(tripRepositoryProvider).addFlight(complete)
          : ref.read(planActionsProvider).save(complete));
    });
  }

  // ---------- Times

  Future<void> _pickDate({required bool departing}) async {
    final value = departing ? _departs : _arrives;
    final picked = await showDatePicker(
      context: context,
      initialDate: value,
      firstDate: DateTime(value.year - 5),
      lastDate: DateTime(value.year + 10),
    );
    if (picked == null) return;
    DateTime on(DateTime day, DateTime time) =>
        DateTime(day.year, day.month, day.day, time.hour, time.minute);
    setState(() {
      if (!departing) {
        _arrives = on(picked, _arrives);
        return;
      }
      // Landing moves along with the day of the flight.
      final days = DateUtils.dateOnly(picked)
          .difference(DateUtils.dateOnly(_departs))
          .inHours;
      _departs = on(picked, _departs);
      _arrives = on(
          DateUtils.addDaysToDate(_arrives, (days / 24).round()), _arrives);
    });
  }

  void _setTime(TimeOfDay time, {required bool departing}) => setState(() {
        DateTime on(DateTime day) => DateTime(
            day.year, day.month, day.day, time.hour, time.minute);
        if (departing) {
          _departs = on(_departs);
        } else {
          _arrives = on(_arrives);
        }
      });

  // ---------- Layout

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(activeTripProvider);
    final edit = _edited;
    if (trip == null && edit == null) return const SizedBox.shrink();
    ref.watch(activeTripActivitiesProvider);
    final editable = canEdit;
    final group = edit != null && edit.isGroupItem;

    return ItemSheet(
      title: edit == null ? 'Add flight' : flightName(edit),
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
        if (editable) ..._form() else ..._facts(edit!),
        GroupItemControlsSection(
          itemType: type,
          item: edit,
          isVisibleToGroup: visibleToGroup,
          onVisibilityChanged: (v) => setState(() => visibleToGroup = v),
          quickAddLabel: 'Add my airport transfer',
          onQuickAdd: group
              ? () => openActivityEditor(
                    context,
                    date: edit.departureTime,
                    title: 'Airport Transfer: ${edit.departureAirport}',
                    category: ActivityCategory.transport,
                  )
              : null,
        ),
        if (group)
          GroupPartyDetailsSection(
              groupId: edit.groupId!, itemType: type, itemId: edit.id),
        if (edit != null && editable) deleteButton('Delete flight'),
      ],
    );
  }

  String get _duration => durationText(AirportTimezoneHelper.calculateDuration(
        departureTime: _departs,
        departureAirport: _from.text.trim(),
        arrivalTime: _arrives,
        arrivalAirport: _to.text.trim(),
      ));

  List<Widget> _facts(Flight f) => [
        RowBlock(children: [
          FactRow(Icons.flight_takeoff_rounded, f.departureAirport,
              subtitle: '${DateFormatters.dayHeader.format(f.departureTime)}, '
                  '${DateFormatters.time12.format(f.departureTime)}',
              address: f.departureAirport),
          FactRow(Icons.schedule_rounded, durationText(f.duration),
              subtitle: 'In the air'),
          FactRow(Icons.flight_land_rounded, f.arrivalAirport,
              subtitle: '${DateFormatters.dayHeader.format(f.arrivalTime)}, '
                  '${DateFormatters.time12.format(f.arrivalTime)}',
              address: f.arrivalAirport),
          for (final (label, value) in [
            ('Terminal', f.terminal),
            ('Gate', f.gate),
            ('Seat', f.seat),
            ('Booking code', f.bookingRef),
          ])
            if (value != null && value.isNotEmpty)
              FactRow(Icons.confirmation_number_outlined, value,
                  subtitle: label, copies: value),
        ]),
      ];

  List<Widget> _form() {
    final there = _rideThere, back = _rideBack;
    final others = [
      for (final a in _rides)
        if (a.id != there?.id && a.id != back?.id) a,
    ];
    String airport(TextEditingController c, String fallback) =>
        c.text.trim().isEmpty ? fallback : c.text.trim();
    TextField field(TextEditingController c, String label,
            {String? hint, Key? key}) =>
        TextField(
          key: key,
          controller: c,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(labelText: label, hintText: hint),
        );

    return [
      FieldPair(
        TextField(
          key: const ValueKey('flight_airline_field'),
          controller: _airline,
          textInputAction: TextInputAction.next,
          textCapitalization: TextCapitalization.words,
          onChanged: checked ? (_) => setState(() {}) : null,
          decoration: InputDecoration(
              labelText: 'Airline',
              hintText: 'Such as TAP',
              errorText: _airlineError),
        ),
        field(_number, 'Flight number',
            hint: 'Such as TP202',
            key: const ValueKey('flight_number_field')),
      ),
      LocationField(
        controller: _from,
        label: 'From',
        hint: 'City or code',
        date: _departs,
        onChanged: (_) => setState(() {}),
      ),
      FieldPair(
        DateField(
            key: const ValueKey('flight_departs_date'),
            label: 'Departs',
            value: _departs,
            onTap: () => _pickDate(departing: true)),
        TimeField(
            key: const ValueKey('flight_departs_time'),
            label: 'Time',
            value: TimeOfDay.fromDateTime(_departs),
            onChanged: (t) => _setTime(t, departing: true)),
      ),
      FieldNote(_duration),
      LocationField(
        controller: _to,
        label: 'To',
        hint: 'City or code',
        date: _arrives,
        onChanged: (_) => setState(() {}),
      ),
      FieldPair(
        DateField(
            key: const ValueKey('flight_arrives_date'),
            label: 'Arrives',
            value: _arrives,
            onTap: () => _pickDate(departing: false)),
        TimeField(
            key: const ValueKey('flight_arrives_time'),
            label: 'Time',
            value: TimeOfDay.fromDateTime(_arrives),
            onChanged: (t) => _setTime(t, departing: false)),
      ),
      FieldPair(field(_terminal, 'Terminal', hint: 'Not known yet'),
          field(_gate, 'Gate', hint: 'Not known yet')),
      FieldPair(field(_seat, 'Seat'), field(_code, 'Booking code')),
      if (PlanReceiver.of(context) == null)
        RowBlock(children: [
        for (final ride in [?there, ?back, ...others])
          LinkedPlan(ride,
              owner: _edited,
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 8)),
        if (there == null)
          SwitchEntry(
            key: const ValueKey('add_departure_transfer'),
            title: 'Add transfer to ${airport(_from, 'the airport')}',
            subtitle: 'On your timeline 2 hours before departure',
            value: _addsRideThere,
            onChanged: (v) => setState(() => _addsRideThere = v),
          ),
        if (back == null)
          SwitchEntry(
            key: const ValueKey('add_arrival_transfer'),
            title: 'Add transfer from ${airport(_to, 'the airport')}',
            subtitle: 'On your timeline 45 minutes after landing',
            value: _addsRideBack,
            onChanged: (v) => setState(() => _addsRideBack = v),
          ),
        if (_edited != null)
          RowEntry(
            key: const ValueKey('link_transfer'),
            icon: Icons.add_link_rounded,
            title: 'Link a transfer',
            subtitle: 'A ride that is already in your plans',
            onTap: () => linkPlanTo(context, ref, _edited!),
          ),
      ]),
    ];
  }
}
