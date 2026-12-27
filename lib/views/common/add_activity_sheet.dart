import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../core/utils/home_location_helper.dart';
import '../../core/utils/map_launcher_helper.dart';
import '../../core/utils/new_day_place.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/plan_actions.dart';
import '../../state/trip_providers.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import 'activity_directions_dialog.dart';
import 'group_item_controls_section.dart';
import 'group_party_details_section.dart';
import 'item_tabs.dart';
import 'modification_source_badge.dart';
import 'open_editors.dart';
import 'plan_editor.dart';

class AddActivitySheet extends ConsumerStatefulWidget {
  final Activity? activityToEdit;
  final DateTime? initialDate;
  final String? initialTitle;
  final ActivityCategory? initialCategory;
  final TimeOfDay? initialStartTime;
  final TimeOfDay? initialEndTime;
  final String? initialMealType;
  final ItemTab initialTab;

  const AddActivitySheet({
    super.key,
    this.activityToEdit,
    this.initialDate,
    this.initialTitle,
    this.initialCategory,
    this.initialStartTime,
    this.initialEndTime,
    this.initialMealType,
    this.initialTab = ItemTab.details,
  });

  @override
  ConsumerState<AddActivitySheet> createState() => _AddActivitySheetState();
}

class _AddActivitySheetState extends ConsumerState<AddActivitySheet>
    with PlanEditor<AddActivitySheet> {
  final _title = TextEditingController();

  /// One or more. Only sights and other activities can have several.
  final List<TextEditingController> _places = [];
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _code = TextEditingController();

  late ActivityCategory _category;
  late BookingStatus _status;
  late DateTime _date;
  TimeOfDay _start = const TimeOfDay(hour: 10, minute: 0);
  TimeOfDay? _end;
  String? _stayId;
  String? _flightId;
  String? _mealType;

  /// 'to_airport' or 'from_airport'
  String? _direction;
  String? _fromStayId;
  String? _toStayId;
  bool _isTransfer = false;

  Activity? get _edited => widget.activityToEdit;

  @override
  Object? get original => _edited;

  @override
  GroupItemType get type => GroupItemType.activity;

  @override
  AttachmentCategory get documentCategory => AttachmentCategory.ticket;

  @override
  List<Object?> get fields => [
        _title.text,
        for (final p in _places) p.text,
        _from.text,
        _to.text,
        _code.text,
        _category,
        _status,
        _date,
        _start,
        _end,
        _stayId,
        _flightId,
        _mealType,
        _direction,
        _isTransfer,
      ];

  @override
  void initState() {
    super.initState();
    final edit = _edited;
    if (edit != null) {
      _title.text = edit.title;
      for (final place in edit.allLocations) {
        _places.add(TextEditingController(text: place));
      }
      _code.text = edit.confirmationRef ?? '';
      notes = edit.notes ?? '';
      links = [...edit.links];
      attachments = [...edit.attachments];
      attachmentMeta = edit.attachmentMeta;
      _category = edit.category;
      _status = edit.bookingStatus;
      _date = edit.date;
      _stayId = edit.stayId;
      _flightId = edit.flightId;
      _isTransfer = edit.flightId != null;
      _mealType = edit.mealType;
      _from.text = edit.effectiveFromLocation ?? '';
      _to.text = edit.effectiveToLocation ?? '';
      _direction = edit.transportDirection;
      if (_direction == null && edit.flightId != null) {
        if (edit.isToAirport) {
          _direction = 'to_airport';
        } else if (edit.isFromAirport) {
          _direction = 'from_airport';
        }
      }
      _fromStayId = edit.fromStayId;
      _toStayId = edit.toStayId;
      visibleToGroup = edit.isVisibleToGroup;
      _start = parseTime(edit.startTime) ?? _start;
      _end = parseTime(edit.endTime);
    } else {
      final title = widget.initialTitle ?? '';
      _title.text = title;
      _category = widget.initialCategory ?? ActivityCategory.attraction;
      _status = BookingStatus.planned;
      _mealType = widget.initialMealType ?? _mealIn(title);
      final trip = ref.read(activeTripProvider);
      visibleToGroup = trip?.groupDefaultVisibility.defaultItemVisible ?? true;
      _date = widget.initialDate ?? trip?.startDate ?? DateTime.now();
      _start = widget.initialStartTime ?? _start;
      _end = widget.initialEndTime;
    }
    if (_places.isEmpty) _places.add(TextEditingController());
    startEditor();
  }

  @override
  void dispose() {
    for (final c in [_title, ..._places, _from, _to, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  static String? _mealIn(String title) {
    final text = title.toLowerCase();
    if (text.contains('breakfast') || text.contains('desayuno')) {
      return 'breakfast';
    }
    if (text.contains('lunch') || text.contains('almuerzo')) return 'lunch';
    if (text.contains('dinner') || text.contains('cena')) return 'dinner';
    return null;
  }

  List<Stay> get _stays => [
        for (final s in ref.read(activeTripStaysProvider).value ??
            const <Stay>[])
          if (s.type != StayType.overnightFlight) s,
      ];

  List<Flight> get _flights =>
      ref.read(activeTripFlightsProvider).value ?? const [];

  Stay? get _stay => _category == ActivityCategory.stay
      ? _stays.where((s) => s.id == _stayId).firstOrNull
      : null;

  Flight? get _flight => _category == ActivityCategory.transport && _isTransfer
      ? _flights.where((f) => f.id == _flightId).firstOrNull
      : null;

  bool get _severalPlaces =>
      _category == ActivityCategory.attraction ||
      _category == ActivityCategory.custom;

  /// Booking details belong to the stay or flight if there is one
  bool get _hasBooking =>
      _category != ActivityCategory.stay && _stay == null && _flight == null;

  String? get _titleError =>
      checked && _title.text.trim().isEmpty ? 'Add a title to save.' : null;

  /// Until 6 AM it is taken as the night after the day.
  bool get _endsNextDay {
    final end = _end;
    if (end == null) return false;
    return _minutes(end) <= _minutes(_start) && end.hour < 6;
  }

  String? get _endError {
    final end = _end;
    if (!checked || end == null || _endsNextDay) return null;
    return _minutes(end) <= _minutes(_start)
        ? 'Pick an end time after ${formatTime(_start)}.'
        : null;
  }

  static int _minutes(TimeOfDay time) => time.hour * 60 + time.minute;

  // ---------- Filling in from a stay or flight

  void _fillFromStay(Stay stay, {required bool arriving}) => setState(() {
        _title.text = '${arriving ? 'Check-in' : 'Check-out'}: ${stay.name}';
        _date = arriving ? stay.checkInDate : stay.checkOutDate;
        _start = parseTime(arriving ? stay.checkInTime : stay.checkOutTime) ??
            TimeOfDay(hour: arriving ? 15 : 11, minute: 0);
        _end = null;
        _places.first.text = stay.address ?? stay.name;
        _code.text = stay.confirmationCode ?? '';
        if (notes.trim().isEmpty) notes = stay.notes ?? '';
        _status = BookingStatus.booked;
      });

  void _fillFromFlight(Flight flight, {required bool toAirport}) =>
      setState(() {
        final airport =
            toAirport ? flight.departureAirport : flight.arrivalAirport;
        final code = airport.contains('(') && airport.contains(')')
            ? airport.substring(airport.indexOf('(') + 1, airport.indexOf(')'))
            : airport.split(' ').first;
        final title = _title.text.toLowerCase();
        if (title.isEmpty ||
            title.startsWith('transport:') ||
            title.contains(toAirport ? 'airport to hotel' : 'hotel to')) {
          _title.text = toAirport
              ? 'Transport: Hotel to $code Airport'
              : 'Transport: $code Airport to Hotel';
        }
        final time = toAirport
            ? flight.departureTime.subtract(const Duration(hours: 2))
            : flight.arrivalTime.add(const Duration(minutes: 45));
        _direction = toAirport ? 'to_airport' : 'from_airport';
        if (toAirport) {
          _toStayId = null;
          _to.text = airport;
        } else {
          _fromStayId = null;
          _from.text = airport;
        }
        _date = DateUtils.dateOnly(time);
        _start = TimeOfDay.fromDateTime(time);
        _end = null;
        final name = '${flight.airline} ${flight.flightNumber}';
        if (notes.trim().isEmpty || notes.startsWith('Ground transfer ')) {
          notes = toAirport
              ? 'Ground transfer to airport for flight $name'
              : 'Ground transfer from airport to hotel after flight $name';
        }
        _status = BookingStatus.planned;
      });

  void _changeCategory(ActivityCategory category) {
    setState(() => _category = category);
    final stays = _stays;
    if (category == ActivityCategory.stay &&
        _stayId == null &&
        stays.isNotEmpty) {
      _stayId = stays.first.id;
      _fillFromStay(stays.first, arriving: true);
    }
  }

  // ---------- Saving

  Activity _build(Trip trip) {
    final edit = _edited;
    final ride = _category == ActivityCategory.transport;
    final from = _from.text.trim(), to = _to.text.trim();
    final stay = _stay;
    final List<String> places = ride
        ? const []
        : stay != null
            ? [stay.address ?? stay.name]
            : [
                for (final c in _severalPlaces ? _places : _places.take(1))
                  if (c.text.trim().isNotEmpty) c.text.trim(),
              ];
    final route = [
      if (from.isNotEmpty) from,
      if (to.isNotEmpty) to,
    ];
    return Activity(
      id: edit?.id ?? 'act_${DateTime.now().millisecondsSinceEpoch}',
      tripId: edit != null && edit.ownedByCoordinators
          ? edit.tripId
          : trip.id,
      date: _date,
      startTime: storedTime(_start),
      endTime: _end == null ? null : storedTime(_end!),
      title: _title.text.trim(),
      category: _category,
      locations: places,
      location: ride
          ? (route.isEmpty ? null : route.join(' → '))
          : places.firstOrNull,
      fromLocation: ride && from.isNotEmpty ? from : null,
      toLocation: ride && to.isNotEmpty ? to : null,
      transportDirection:
          ride && _isTransfer && _flightId != null ? _direction : null,
      fromStayId: ride ? _fromStayId : null,
      toStayId: ride ? _toStayId : null,
      bookingStatus: _status,
      confirmationRef: _code.text.trim().isEmpty ? null : _code.text.trim(),
      ticketUrl: edit?.ticketUrl,
      cost: edit?.cost,
      isCompleted: edit?.isCompleted ?? false,
      notes: notes.trim().isEmpty ? null : notes.trim(),
      links: links,
      attachments: attachments,
      attachmentMeta: attachmentMeta.keepFor(attachments),
      stayId: _category == ActivityCategory.stay ? _stayId : null,
      flightId: ride && _isTransfer ? _flightId : null,
      mealType: _mealType,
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
  }

  Future<void> _save(Trip trip) async {
    setState(() => checked = true);
    if (_titleError != null || _endError != null) return;
    final activity = _build(trip);
    final place = _category == ActivityCategory.transport
        ? activity.toLocation ?? activity.fromLocation ?? ''
        : activity.primaryLocation ?? '';
    final added = newPlaceForDay(
        trip: trip,
        date: _date,
        place: place,
        stays: _stays,
        flights: _flights);
    var addsPlace = false;
    if (added != null && PlanReceiver.of(context) == null) {
      final day = DateFormatters.dayOfWeek.format(_date);
      addsPlace = await confirm(
        context,
        title: 'Add ${added.city} to $day?',
        text: '${activity.title} is in ${added.city}, which isn\'t among the '
            'day\'s places yet.',
        action: 'Add ${added.city}',
        cancel: 'No, thanks',
      );
      if (!mounted) return;
    }
    final repo = ref.read(tripRepositoryProvider);
    await save(
      activity.title,
      activity,
      () => Future.wait([
        _edited == null
            ? repo.addActivity(activity)
            : ref.read(planActionsProvider).save(activity),
        ..._linkWrites(activity, trip),
        if (addsPlace)
          repo.updateDayLocations(trip.id, _date, added!.dayLocations),
      ]),
    );
  }

  /// The flight and the stay know what is linked to them, too.
  Iterable<Future<void>> _linkWrites(Activity activity, Trip trip) sync* {
    final actions = ref.read(planActionsProvider);
    bool isOurs(Object item) {
      final owner = ownerOf(item);
      return !owner.isGroupItem ||
          owner.isOf(trip.id,
              coordinates: ref.read(coordinatesActiveGroupProvider));
    }

    List<String> ids(List<String> now, bool linked) => linked
        ? {...now, activity.id}.toList()
        : now.where((id) => id != activity.id).toList();

    for (final f in _flights) {
      final linked = f.id == activity.flightId;
      if (linked == f.linkedActivityIds.contains(activity.id) ||
          (!linked && f.id != _edited?.flightId) ||
          !isOurs(f)) {
        continue;
      }
      yield actions.save(
          f.copyWith(linkedActivityIds: ids(f.linkedActivityIds, linked)));
    }
    for (final s in _stays) {
      final linked = s.id == activity.stayId;
      if (linked == s.linkedActivityIds.contains(activity.id) ||
          (!linked && s.id != _edited?.stayId) ||
          !isOurs(s)) {
        continue;
      }
      yield actions.save(
          s.copyWith(linkedActivityIds: ids(s.linkedActivityIds, linked)));
    }
  }

  // ---------- Layout

  @override
  Widget build(BuildContext context) {
    final trip = ref.watch(activeTripProvider);
    if (trip == null) return const SizedBox.shrink();
    ref.watch(activeTripStaysProvider);
    ref.watch(activeTripFlightsProvider);
    ref.watch(activeTripActivitiesProvider);
    final edit = _edited;
    final editable = canEdit;
    final group = edit != null && edit.isGroupItem;

    return ItemSheet(
      title: edit?.title ?? 'Add activity',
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
      actions: [
        if (edit != null)
          IconButton(
            key: const ValueKey('navigate_to_day_planner_button'),
            icon: const Icon(Icons.view_day_outlined),
            tooltip: 'Show in Day',
            onPressed: () async {
              if (hasChanges && !await SheetFrame.confirmDiscard(context)) {
                return;
              }
              if (!context.mounted) return;
              Navigator.pop(context);
              showInDay(ref, edit.date, edit.startTime);
            },
          ),
      ],
      hasChanges: () => editable && hasChanges,
      notes: notes,
      onNotesChanged: changeNotes,
      onSaveNotes: notesSaver,
      documents: attachments.length,
      links: links.length,
      docs: docs,
      footer: editable ? footer(() => _save(trip)) : _directions(trip),
      details: [
        if (group && !editable)
          SharedItemNote(owner: ownerOf(edit), type: type),
        if (!editable) ..._facts(edit!) else ..._form(trip),
        GroupItemControlsSection(
          itemType: type,
          item: edit,
          isVisibleToGroup: visibleToGroup,
          onVisibilityChanged: (v) => setState(() => visibleToGroup = v),
        ),
        if (group)
          GroupPartyDetailsSection(
              groupId: edit.groupId!, itemType: type, itemId: edit.id),
        if (edit != null && editable) deleteButton('Delete activity'),
      ],
    );
  }

  Widget _directions(Trip trip) => OutlinedButton.icon(
        icon: const Icon(Icons.directions_outlined),
        label: const Text('Directions'),
        onPressed: () => _openDirections(trip),
      );

  Future<void> _openDirections(Trip trip) =>
      ActivityDirectionsDialog.openDirectionsForActivity(
        context: context,
        activity: canEdit ? _build(trip) : _edited!,
        dayActivities: [
          for (final a in ref.read(activeTripActivitiesProvider).value ??
              const <Activity>[])
            if (DateUtils.isSameDay(a.date, _date)) a,
        ],
        configuredHomeAddress: ref.read(userHomeLocationProvider),
      );

  List<Widget> _facts(Activity a) {
    final code = a.confirmationRef ?? '';
    final from = a.effectiveFromLocation ?? '';
    final to = a.effectiveToLocation ?? '';
    final ride = a.category == ActivityCategory.transport;
    return [
      RowBlock(children: [
        FactRow(Icons.calendar_today_outlined,
            DateFormatters.dayHeader.format(a.date),
            subtitle: activityTime(a)),
        if (ride) ...[
          if (from.isNotEmpty)
            FactRow(Icons.trip_origin_rounded, from,
                subtitle: 'From', address: from),
          if (to.isNotEmpty)
            FactRow(Icons.location_on_outlined, to,
                subtitle: 'To', address: to),
        ] else
          for (final place in a.allLocations)
            FactRow(Icons.location_on_outlined, place, address: place),
        if (a.bookingStatus != BookingStatus.planned || code.isNotEmpty)
          FactRow(Icons.confirmation_number_outlined,
              a.bookingStatus.displayName,
              subtitle: code.isEmpty ? null : code,
              copies: code.isEmpty ? null : code),
      ]),
    ];
  }

  List<Widget> _form(Trip trip) => [
        TextField(
          key: const ValueKey('activity_title_field'),
          controller: _title,
          autofocus: _edited == null && _title.text.isEmpty,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onChanged: checked ? (_) => setState(() {}) : null,
          decoration: InputDecoration(
              labelText: 'Title',
              hintText: 'Name of the activity',
              errorText: _titleError),
        ),
        DropdownButtonFormField<ActivityCategory>(
          key: ValueKey('activity_category_dropdown_$_category'),
          initialValue: _category,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Category'),
          items: [
            for (final c in ActivityCategory.values)
              DropdownMenuItem(value: c, child: Text(c.displayName)),
          ],
          onChanged: (c) => c == null ? null : _changeCategory(c),
        ),
        if (_category == ActivityCategory.dining) _meals(),
        if (_category == ActivityCategory.stay) ..._stayFields(),
        if (_category == ActivityCategory.transport) ..._transferFields(),
        _dayField(trip),
        FieldPair(
          TimeField(
            key: const ValueKey('activity_start_time'),
            label: 'Starts',
            value: _start,
            onChanged: (t) => setState(() => _start = t),
          ),
          TimeField(
            key: const ValueKey('activity_end_time'),
            label: _endsNextDay ? 'Ends the next day' : 'Ends',
            value: _end,
            suggested: TimeOfDay(
                hour: (_start.hour + 2) % 24, minute: _start.minute),
            error: _endError,
            onChanged: (t) => setState(() => _end = t),
          ),
        ),
        if (_category == ActivityCategory.transport)
          ..._route(trip)
        else if (_stay == null)
          ..._placeFields(trip),
        if (_hasBooking)
          _BookingFields(
            status: _status,
            code: _code,
            onStatus: (s) => setState(() => _status = s),
          ),
      ];

  Widget _dayField(Trip trip) {
    final days = trip.daysList;
    final known = days.any((d) => DateUtils.isSameDay(d, _date));
    final value = known
        ? days.firstWhere((d) => DateUtils.isSameDay(d, _date))
        : DateUtils.dateOnly(_date);
    return DropdownButtonFormField<DateTime>(
      key: ValueKey('activity_day_$value'),
      initialValue: value,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Day'),
      items: [
        if (!known)
          DropdownMenuItem(
              value: value,
              child: Text(
                  '${DateFormatters.dayHeader.format(value)}, outside the '
                  'trip',
                  overflow: TextOverflow.ellipsis)),
        for (final (i, day) in days.indexed)
          DropdownMenuItem(
              value: day,
              child: Text(
                  'Day ${i + 1}, ${DateFormatters.dayHeader.format(day)}')),
      ],
      onChanged: (d) => d == null ? null : setState(() => _date = d),
    );
  }

  Widget _meals() => Wrap(spacing: TideSpace.s2, children: [
        for (final (key, name) in const [
          ('breakfast', 'Breakfast'),
          ('lunch', 'Lunch'),
          ('dinner', 'Dinner'),
        ])
          TideChip(
            name,
            key: ValueKey('meal_$key'),
            outlined: true,
            selected: _mealType == key,
            onTap: () =>
                setState(() => _mealType = _mealType == key ? null : key),
          ),
      ]);

  List<Widget> _stayFields() {
    final stays = _stays;
    final stay = _stay;
    if (stays.isEmpty) {
      return const [
        NoteBanner(
          icon: Icons.bed_outlined,
          title: 'No stays yet',
          text: 'Add the stay first to link this to it, or type the address '
              'below.',
        ),
      ];
    }
    return [
      DropdownButtonFormField<String?>(
        key: ValueKey('activity_stay_$_stayId'),
        initialValue: stay?.id,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Stay'),
        items: [
          const DropdownMenuItem(value: null, child: Text('Not linked')),
          for (final s in stays)
            DropdownMenuItem(
              value: s.id,
              child: Text(
                '${s.name}, ${DateFormatters.shortDate.format(s.checkInDate)}'
                ' – ${DateFormatters.shortDate.format(s.checkOutDate)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (id) {
          setState(() => _stayId = id);
          final chosen = _stay;
          if (chosen != null) _fillFromStay(chosen, arriving: true);
        },
      ),
      if (stay != null) ...[
        ButtonRow(children: [
          OutlinedButton.icon(
            icon: const Icon(Icons.login_rounded),
            label: const Text('Check-in'),
            onPressed: () => _fillFromStay(stay, arriving: true),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Check-out'),
            onPressed: () => _fillFromStay(stay, arriving: false),
          ),
        ]),
        RowBlock(children: [
          RowEntry(
            leading: const KindIcon(PlanKind.stay, size: 36),
            title: stay.name,
            subtitle: 'Address and booking come from the stay',
            onTap: () => openStayEditor(context, stay: stay),
          ),
        ]),
      ],
    ];
  }

  List<Widget> _transferFields() {
    final flights = _flights;
    final flight = _flight;
    return [
      RowBlock(children: [
        SwitchEntry(
          key: const ValueKey('flight_transfer_switch'),
          title: 'Airport transfer',
          subtitle: 'Belongs to one of your flights',
          value: _isTransfer,
          onChanged: (on) => setState(() {
            _isTransfer = on;
            if (!on) {
              _flightId = null;
              _direction = null;
            }
          }),
        ),
        if (flight != null)
          RowEntry(
            leading: const KindIcon(PlanKind.flight, size: 36),
            title: 'Linked to ${flightName(flight)}',
            subtitle: '${flight.departureAirport} to ${flight.arrivalAirport}',
            onTap: () => openFlightEditor(context, flight: flight),
          ),
      ]),
      if (_isTransfer && flights.isEmpty)
        const NoteBanner(
          icon: Icons.flight_rounded,
          title: 'No flights yet',
          text: 'Add the flight first to link this ride to it.',
          tone: NoteTone.warn,
        ),
      if (_isTransfer && flights.isNotEmpty)
        DropdownButtonFormField<String?>(
          key: ValueKey('activity_flight_$_flightId'),
          initialValue: flight?.id,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Flight'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Not linked')),
            for (final f in flights)
              DropdownMenuItem(
                value: f.id,
                child: Text(
                  '${flightName(f)}, ${DateFormatters.shortDate.format(f.departureTime)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (id) {
            setState(() {
              _flightId = id;
              if (id == null) _direction = null;
            });
            final chosen = _flight;
            if (chosen != null) _fillFromFlight(chosen, toAirport: true);
          },
        ),
      if (flight != null)
        Segments<String>(
          key: const ValueKey('transfer_direction'),
          items: const {
            'to_airport': 'To the airport',
            'from_airport': 'From the airport',
          },
          selected: _direction ?? 'to_airport',
          onChanged: (d) =>
              _fillFromFlight(flight, toAirport: d == 'to_airport'),
        ),
    ];
  }

  List<Widget> _route(Trip trip) {
    final hasBoth =
        _from.text.trim().isNotEmpty && _to.text.trim().isNotEmpty;
    return [
      LocationField(
        controller: _from,
        label: 'From',
        date: _date,
        activityId: _edited?.id,
        pickerKey: const ValueKey('transport_from_location_picker_button'),
        onChanged: (_) => setState(() => _fromStayId = null),
        onPicked: (r) => WidgetsBinding.instance.addPostFrameCallback(
            (_) => mounted ? setState(() => _fromStayId = r.stayId) : null),
      ),
      LocationField(
        controller: _to,
        label: 'To',
        date: _date,
        activityId: _edited?.id,
        pickerKey: const ValueKey('transport_to_location_picker_button'),
        onChanged: (_) => setState(() => _toStayId = null),
        onPicked: (r) => WidgetsBinding.instance.addPostFrameCallback(
            (_) => mounted ? setState(() => _toStayId = r.stayId) : null),
      ),
      OutlinedButton.icon(
        key: const ValueKey('transport_get_directions_button'),
        icon: const Icon(Icons.directions_outlined),
        label: const Text('Directions'),
        onPressed: hasBoth
            ? () {
                final home = ref.read(userHomeLocationProvider);
                MapLauncherHelper.openDirections(
                  origin: HomeLocationHelper.resolveLocationForDirections(
                      _from.text.trim(), home),
                  destination: HomeLocationHelper.resolveLocationForDirections(
                      _to.text.trim(), home),
                );
              }
            : null,
      ),
    ];
  }

  List<Widget> _placeFields(Trip trip) {
    final shown = _severalPlaces ? _places : [_places.first];
    return [
      for (final (i, place) in shown.indexed)
        LocationField(
          key: ValueKey('location_field_$i'),
          controller: place,
          label: shown.length > 1 ? 'Location ${i + 1}' : 'Location',
          date: _date,
          activityId: _edited?.id,
          pickerKey: i == 0
              ? const ValueKey('standard_location_picker_button')
              : ValueKey('location_picker_button_$i'),
          onChanged: (_) => setState(() {}),
          removeKey: ValueKey('remove_location_button_$i'),
          onRemove: shown.length > 1
              ? () => setState(() => _places.removeAt(i).dispose())
              : null,
        ),
      ButtonRow(children: [
        if (shown.any((p) => p.text.trim().isNotEmpty))
          OutlinedButton.icon(
            key: const ValueKey('activity_directions_button'),
            icon: const Icon(Icons.directions_outlined),
            label: const Text('Directions'),
            onPressed: () => _openDirections(trip),
          ),
        if (_severalPlaces)
          OutlinedButton.icon(
            key: const ValueKey('add_location_input_button'),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add location'),
            onPressed: () =>
                setState(() => _places.add(TextEditingController())),
          ),
      ]),
    ];
  }
}

/// Whether it is booked, folded to one row until it matters
class _BookingFields extends StatefulWidget {
  final BookingStatus status;
  final TextEditingController code;
  final ValueChanged<BookingStatus> onStatus;

  const _BookingFields(
      {required this.status, required this.code, required this.onStatus});

  @override
  State<_BookingFields> createState() => _BookingFieldsState();
}

class _BookingFieldsState extends State<_BookingFields> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => SurfaceBlock(
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ListenableBuilder(
            listenable: widget.code,
            builder: (context, _) => RowEntry(
              key: const ValueKey('section_header_booking_status'),
              icon: Icons.confirmation_number_outlined,
              title: 'Booking',
              subtitle: [
                widget.status.displayName,
                if (widget.code.text.trim().isNotEmpty)
                  widget.code.text.trim(),
              ].join(', '),
              end: Icon(_open
                  ? Icons.expand_less_rounded
                  : Icons.expand_more_rounded),
              onTap: () => setState(() => _open = !_open),
            ),
          ),
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: TideSpace.s3,
                children: [
                  Segments<BookingStatus>(
                    items: {
                      for (final s in BookingStatus.values) s: s.displayName,
                    },
                    selected: widget.status,
                    onChanged: widget.onStatus,
                  ),
                  TextField(
                    key: const ValueKey('activity_code_field'),
                    controller: widget.code,
                    textInputAction: TextInputAction.done,
                    decoration:
                        const InputDecoration(labelText: 'Booking code'),
                  ),
                ],
              ),
            ),
        ]),
      );
}
