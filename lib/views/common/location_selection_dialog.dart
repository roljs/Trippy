import 'package:flutter/material.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../ui/ui.dart';

class LocationSelectionResult {
  final String location;
  final String? stayId;
  final bool isHome;

  const LocationSelectionResult({
    required this.location,
    this.stayId,
    this.isHome = false,
  });
}

class LocationSelectionDialog extends StatefulWidget {
  final List<Stay> stays;
  final List<Activity> dayActivities;
  final List<Activity>? allActivities;
  final List<Flight> dayFlights;
  final List<Flight>? allFlights;
  final List<DateTime>? tripDays;
  final DateTime? initialDate;
  final String? currentActivityId;

  const LocationSelectionDialog({
    super.key,
    required this.stays,
    required this.dayActivities,
    this.allActivities,
    this.dayFlights = const [],
    this.allFlights,
    this.tripDays,
    this.initialDate,
    this.currentActivityId,
  });

  static Future<LocationSelectionResult?> show({
    required BuildContext context,
    required List<Stay> stays,
    required List<Activity> dayActivities,
    List<Activity>? allActivities,
    List<Flight> dayFlights = const [],
    List<Flight>? allFlights,
    List<DateTime>? tripDays,
    DateTime? initialDate,
    String? currentActivityId,
  }) {
    return showEditor<LocationSelectionResult>(
      context,
      (_) => LocationSelectionDialog(
        stays: stays,
        dayActivities: dayActivities,
        allActivities: allActivities,
        dayFlights: dayFlights,
        allFlights: allFlights,
        tripDays: tripDays,
        initialDate: initialDate,
        currentActivityId: currentActivityId,
      ),
    );
  }

  @override
  State<LocationSelectionDialog> createState() =>
      _LocationSelectionDialogState();
}

enum _Kind {
  stays('Stays', PlanKind.stay),
  activities('Activities', PlanKind.attraction),
  airports('Airports', PlanKind.flight),
  rides('Rides', PlanKind.transport);

  final String label;
  final PlanKind look;
  const _Kind(this.label, this.look);
}

/// A place of the trip that can be chosen
class _Place {
  final Key key;
  final _Kind kind;
  final PlanKind? look;
  final String title;
  final String detail;
  final String location;
  final String? stayId;

  /// The days it belongs to
  final bool Function(DateTime day) isOn;

  const _Place({
    required this.key,
    required this.kind,
    this.look,
    required this.title,
    required this.detail,
    required this.location,
    this.stayId,
    required this.isOn,
  });
}

DateTime _dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

class _LocationSelectionDialogState extends State<LocationSelectionDialog> {
  final _search = TextEditingController();
  final _chosenDay = GlobalKey();
  _Kind _kind = _Kind.stays;

  /// Null for all days
  late DateTime? _day = _dayOf(widget.initialDate ??
      widget.dayActivities.firstOrNull?.date ??
      widget.allActivities?.firstOrNull?.date ??
      widget.tripDays?.firstOrNull ??
      widget.stays.firstOrNull?.checkInDate ??
      widget.dayFlights.firstOrNull?.departureTime ??
      widget.allFlights?.firstOrNull?.departureTime ??
      DateTime.now());
  late final List<_Place> _places = _collect();
  late final List<DateTime> _days = _findDays();

  List<Activity> get _activities => widget.allActivities ?? widget.dayActivities;
  List<Flight> get _flights => widget.allFlights ?? widget.dayFlights;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _chosenDay.currentContext;
      if (chip != null) Scrollable.ensureVisible(chip, alignment: .5);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<DateTime> _findDays() {
    if (widget.tripDays?.isNotEmpty ?? false) {
      return widget.tripDays!.map(_dayOf).toList();
    }
    return {
      ?_day,
      for (final a in _activities) _dayOf(a.date),
      for (final s in widget.stays) ...[
        _dayOf(s.checkInDate),
        _dayOf(s.checkOutDate),
      ],
      for (final f in _flights) ...[
        _dayOf(f.departureTime),
        _dayOf(f.arrivalTime),
      ],
    }.toList()
      ..sort();
  }

  List<_Place> _collect() {
    final places = <_Place>[
      for (final stay in widget.stays)
        _Place(
          key: ValueKey('location_picker_stay_${stay.id}'),
          kind: _Kind.stays,
          title: stay.name,
          detail: stay.address?.trim() ?? '',
          location: switch (stay.address?.trim()) {
            final address? when address.isNotEmpty => address,
            _ => stay.name,
          },
          stayId: stay.id,
          isOn: (day) =>
              !day.isBefore(_dayOf(stay.checkInDate)) &&
              !day.isAfter(_dayOf(stay.checkOutDate)),
        ),
    ];
    for (final a in _activities) {
      if (a.id == widget.currentActivityId) continue;
      bool isOn(DateTime day) => _dayOf(a.date) == day;
      if (a.category == ActivityCategory.transport) {
        for (final (end, note, place) in [
          ('from', '1/2 - From', a.effectiveFromLocation?.trim() ?? ''),
          ('to', '2/2 - To', a.effectiveToLocation?.trim() ?? ''),
        ]) {
          if (place.isEmpty) continue;
          places.add(_Place(
            key: ValueKey('location_picker_transport_${a.id}_$end'),
            kind: _Kind.rides,
            title: '${a.title} ($note)',
            detail: place,
            location: place,
            isOn: isOn,
          ));
        }
      } else if (a.locations.length > 1) {
        for (final (i, location) in a.locations.indexed) {
          if (location.trim().isEmpty) continue;
          places.add(_Place(
            key: ValueKey('location_picker_act_${a.id}_$i'),
            kind: _Kind.activities,
            look: PlanKind.of(a.category),
            title: '${a.title} (${i + 1}/${a.locations.length})',
            detail: location.trim(),
            location: location.trim(),
            isOn: isOn,
          ));
        }
      } else {
        final location =
            [?a.location?.trim(), ...a.locations.map((l) => l.trim())]
                .where((l) => l.isNotEmpty)
                .firstOrNull;
        places.add(_Place(
          key: ValueKey('location_picker_act_${a.id}'),
          kind: _Kind.activities,
          look: PlanKind.of(a.category),
          title: a.title,
          detail: location ?? a.startTime,
          location: location ?? a.title,
          isOn: isOn,
        ));
      }
    }
    final airports = <String, List<(String, DateTime)>>{};
    for (final f in _flights) {
      final name = '${f.airline} ${f.flightNumber}'.trim();
      for (final (airport, verb, time) in [
        (f.departureAirport.trim(), 'Departure', f.departureTime),
        (f.arrivalAirport.trim(), 'Arrival', f.arrivalTime),
      ]) {
        if (airport.isEmpty) continue;
        airports
            .putIfAbsent(airport, () => [])
            .add((name.isEmpty ? verb : '$verb, $name', _dayOf(time)));
      }
    }
    airports.forEach((airport, uses) => places.add(_Place(
          key: ValueKey('location_picker_airport_$airport'),
          kind: _Kind.airports,
          title: airport,
          detail: {for (final (use, _) in uses) use}.join(' · '),
          location: airport,
          isOn: (day) => uses.any((use) => use.$2 == day),
        )));
    return places;
  }

  void _choose(LocationSelectionResult result) => Navigator.pop(context, result);

  Widget _row(_Place place) => RowEntry(
        key: place.key,
        leading: KindIcon(place.look ?? place.kind.look),
        title: place.title,
        subtitle: place.detail,
        subtitleLines: 1,
        end: const SizedBox.shrink(),
        onTap: () => _choose(LocationSelectionResult(
            location: place.location, stayId: place.stayId)),
      );

  @override
  Widget build(BuildContext context) {
    final typed = _search.text.trim();
    final words = typed.toLowerCase();
    // What was typed is looked for in the whole trip
    final found = [
      for (final place in _places)
        if (typed.isNotEmpty
            ? '${place.title} ${place.detail}'.toLowerCase().contains(words)
            : place.kind == _kind && (_day == null || place.isOn(_day!)))
          place,
    ];
    final home = RowEntry(
      key: const ValueKey('quick_select_home_chip'),
      icon: Icons.home_outlined,
      title: 'Home',
      subtitle: 'Your home address',
      end: const SizedBox.shrink(),
      onTap: () => _choose(
          const LocationSelectionResult(location: 'Home', isHome: true)),
    );
    return SheetFrame(
      key: const ValueKey('location_selection_dialog'),
      title: 'Choose a location',
      tabs: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SearchBox(
              key: const ValueKey('location_picker_search'),
              controller: _search,
              hint: 'Search or type an address',
              onChanged: (_) => setState(() {}),
            ),
          ),
          if (typed.isEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(spacing: 8, children: [
                TideChip('All days',
                    key: const ValueKey('location_picker_all_days'),
                    outlined: true,
                    selected: _day == null,
                    onTap: () => setState(() => _day = null)),
                for (final (i, day) in _days.indexed)
                  KeyedSubtree(
                    key: day == _day ? _chosenDay : null,
                    child: TideChip(DateFormatters.weekdayAndNumber.format(day),
                        key: ValueKey('location_picker_day_${i + 1}'),
                        outlined: true,
                        selected: day == _day,
                        onTap: () => setState(() => _day = day)),
                  ),
              ]),
            ),
        ],
      ),
      children: [
        if (typed.isNotEmpty)
          RowBlock(children: [
            RowEntry(
              key: const ValueKey('location_picker_use_typed'),
              icon: Icons.place_outlined,
              title: 'Use "$typed"',
              end: const SizedBox.shrink(),
              onTap: () => _choose(LocationSelectionResult(location: typed)),
            ),
            if ('home'.contains(words)) home,
          ])
        else ...[
          RowBlock(children: [home]),
          Segments<_Kind>(
            items: {for (final kind in _Kind.values) kind: kind.label},
            selected: _kind,
            onChanged: (kind) => setState(() => _kind = kind),
            compact: true,
          ),
        ],
        if (found.isNotEmpty)
          RowBlock(children: [for (final place in found) _row(place)])
        else if (typed.isEmpty)
          Padding(
            padding: const EdgeInsets.all(TideSpace.s4),
            child: Text(
              'No ${_kind.label.toLowerCase()} on ${_day == null ? 'this trip' : 'this day'} yet',
              textAlign: TextAlign.center,
              style: TideText.body.copyWith(color: context.tide.inkMuted),
            ),
          ),
      ],
    );
  }
}
