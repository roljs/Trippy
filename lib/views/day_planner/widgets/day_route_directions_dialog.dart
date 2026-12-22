import 'package:flutter/material.dart';
import '../../../core/utils/date_formatters.dart';
import '../../../core/utils/home_location_helper.dart';
import '../../../core/utils/map_launcher_helper.dart';
import '../../../data/repositories/trip_repository.dart';
import '../../../models/models.dart';
import '../../ui/ui.dart';

enum RouteStopType { wakeUp, activity, sleepAt }

class RouteStopItem {
  final String id;
  final RouteStopType type;
  final String name;
  final Activity? activity;
  final int? locationIndex;
  String initialLocation;
  String currentLocation;
  bool isSelected;
  bool isLocationDirty;
  bool isSaving;

  RouteStopItem({
    required this.id,
    required this.type,
    required this.name,
    this.activity,
    this.locationIndex,
    required this.initialLocation,
    required this.currentLocation,
    this.isSelected = true,
    this.isLocationDirty = false,
    this.isSaving = false,
  });
}

class DayRouteDirectionsDialog extends StatefulWidget {
  final Trip trip;
  final DateTime date;
  final int dayNumber;
  final String wakeUpTitle;
  final String wakeUpLocation;
  final String sleepAtTitle;
  final String sleepAtLocation;
  final List<Activity> dayActivities;
  final String? configuredHomeAddress;
  final TripRepository? repo;

  const DayRouteDirectionsDialog({
    super.key,
    required this.trip,
    required this.date,
    required this.dayNumber,
    required this.wakeUpTitle,
    required this.wakeUpLocation,
    required this.sleepAtTitle,
    required this.sleepAtLocation,
    required this.dayActivities,
    this.configuredHomeAddress,
    this.repo,
  });

  static Future<void> show({
    required BuildContext context,
    required Trip trip,
    required DateTime date,
    required int dayNumber,
    required String wakeUpTitle,
    required String wakeUpLocation,
    required String sleepAtTitle,
    required String sleepAtLocation,
    required List<Activity> dayActivities,
    String? configuredHomeAddress,
    TripRepository? repo,
  }) {
    return showEditor<void>(
      context,
      (_) => DayRouteDirectionsDialog(
        trip: trip,
        date: date,
        dayNumber: dayNumber,
        wakeUpTitle: wakeUpTitle,
        wakeUpLocation: wakeUpLocation,
        sleepAtTitle: sleepAtTitle,
        sleepAtLocation: sleepAtLocation,
        dayActivities: dayActivities,
        configuredHomeAddress: configuredHomeAddress,
        repo: repo,
      ),
    );
  }

  @override
  State<DayRouteDirectionsDialog> createState() =>
      _DayRouteDirectionsDialogState();
}

class _DayRouteDirectionsDialogState extends State<DayRouteDirectionsDialog> {
  late final List<RouteStopItem> _stops;
  final Map<String, TextEditingController> _controllers = {};
  bool _showTransportStops = false;

  /// The stop whose address is being changed
  RouteStopItem? _open;

  @override
  void initState() {
    super.initState();
    _stops = [];

    // 1. Wake up at location
    final wakeUpLoc = widget.wakeUpLocation.trim();
    _stops.add(
      RouteStopItem(
        id: 'stop_wakeup',
        type: RouteStopType.wakeUp,
        name: 'Wake up at: ${widget.wakeUpTitle}',
        initialLocation: wakeUpLoc,
        currentLocation: wakeUpLoc,
      ),
    );

    // 2. Activities of the day, sorted chronologically (including transport)
    final sortedActivities = widget.dayActivities.toList()
      ..sort((a, b) => a.startDateTime.compareTo(b.startDateTime));

    for (final act in sortedActivities) {
      if (act.category == ActivityCategory.transport) {
        final fromLoc = act.effectiveFromLocation?.trim() ?? '';
        final toLoc = act.effectiveToLocation?.trim() ?? '';

        _stops.add(
          RouteStopItem(
            id: 'stop_act_${act.id}_0',
            type: RouteStopType.activity,
            name: '${act.title} (1/2)',
            activity: act,
            locationIndex: 0,
            initialLocation: fromLoc,
            currentLocation: fromLoc,
          ),
        );
        _stops.add(
          RouteStopItem(
            id: 'stop_act_${act.id}_1',
            type: RouteStopType.activity,
            name: '${act.title} (2/2)',
            activity: act,
            locationIndex: 1,
            initialLocation: toLoc,
            currentLocation: toLoc,
          ),
        );
      } else if (act.locations.length > 1) {
        for (int i = 0; i < act.locations.length; i++) {
          final loc = act.locations[i].trim();
          _stops.add(
            RouteStopItem(
              id: 'stop_act_${act.id}_$i',
              type: RouteStopType.activity,
              name: '${act.title} (${i + 1}/${act.locations.length})',
              activity: act,
              locationIndex: i,
              initialLocation: loc,
              currentLocation: loc,
            ),
          );
        }
      } else {
        final actLoc = act.location?.trim() ??
            (act.locations.isNotEmpty ? act.locations.first.trim() : '');
        _stops.add(
          RouteStopItem(
            id: 'stop_act_${act.id}',
            type: RouteStopType.activity,
            name: act.title,
            activity: act,
            locationIndex: 0,
            initialLocation: actLoc,
            currentLocation: actLoc,
          ),
        );
      }
    }

    // 3. Sleep at location
    final sleepAtLoc = widget.sleepAtLocation.trim();
    _stops.add(
      RouteStopItem(
        id: 'stop_sleepat',
        type: RouteStopType.sleepAt,
        name: 'Sleep at: ${widget.sleepAtTitle}',
        initialLocation: sleepAtLoc,
        currentLocation: sleepAtLoc,
      ),
    );

    // Iteration #33 Requirement 1:
    // Avoid preselecting any locations from activities of type Transport.
    // Non-transport stops preselect up to 10 stops, skipping consecutive duplicates.
    int selectedCount = 0;
    String? previousLocation;

    for (int i = 0; i < _stops.length; i++) {
      final stop = _stops[i];
      final isTransport =
          stop.activity?.category == ActivityCategory.transport;

      if (isTransport) {
        stop.isSelected = false;
        _controllers[stop.id] =
            TextEditingController(text: stop.currentLocation);
        continue;
      }

      final rawLoc = stop.currentLocation.trim();
      final resolvedLoc = rawLoc.isEmpty
          ? ''
          : HomeLocationHelper.resolveLocationForDirections(
              rawLoc,
              widget.configuredHomeAddress,
            ).trim().toLowerCase();

      bool shouldSelect = false;
      if (selectedCount < 10) {
        if (selectedCount == 0) {
          shouldSelect = true;
        } else {
          final isSameAsPrevious = resolvedLoc.isNotEmpty &&
              previousLocation != null &&
              previousLocation.isNotEmpty &&
              resolvedLoc == previousLocation;

          if (!isSameAsPrevious) {
            shouldSelect = true;
          }
        }
      }

      stop.isSelected = shouldSelect;
      if (shouldSelect) {
        selectedCount++;
        previousLocation = resolvedLoc;
      }
      _controllers[stop.id] =
          TextEditingController(text: stop.currentLocation);
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<RouteStopItem> get _visibleStops => _showTransportStops
      ? _stops.toList()
      : _stops
          .where((s) => s.activity?.category != ActivityCategory.transport)
          .toList();

  int get _selectedCount => _visibleStops.where((s) => s.isSelected).length;

  Future<void> _saveActivityLocation(RouteStopItem item) async {
    if (item.activity == null || widget.repo == null) return;
    setState(() => item.isSaving = true);

    try {
      final newLoc = item.currentLocation.trim();
      final Activity updated;
      if (item.activity!.category == ActivityCategory.transport) {
        if (item.locationIndex == 0) {
          final to = item.activity!.effectiveToLocation ?? '';
          updated = item.activity!.copyWith(
            fromLocation: newLoc,
            location: to.isNotEmpty ? '$newLoc → $to' : newLoc,
          );
        } else {
          final from = item.activity!.effectiveFromLocation ?? '';
          updated = item.activity!.copyWith(
            toLocation: newLoc,
            location: from.isNotEmpty ? '$from → $newLoc' : newLoc,
          );
        }
      } else if (item.activity!.locations.length > 1 && item.locationIndex != null) {
        final updatedLocations = List<String>.from(item.activity!.locations);
        if (item.locationIndex! < updatedLocations.length) {
          updatedLocations[item.locationIndex!] = newLoc;
        }
        updated = item.activity!.copyWith(
          locations: updatedLocations,
          location:
              updatedLocations.isNotEmpty ? updatedLocations.first : newLoc,
        );
      } else {
        updated = item.activity!.copyWith(location: newLoc);
      }
      await widget.repo!.updateActivity(updated);
      if (mounted) {
        setState(() {
          item.initialLocation = newLoc;
          item.isLocationDirty = false;
          item.isSaving = false;
          _open = null;
        });
        showMessage(context, 'Address of ${item.name} saved');
      }
    } catch (_) {
      if (mounted) {
        setState(() => item.isSaving = false);
        showMessage(context, 'The address couldn\'t be saved. Try again.');
      }
    }
  }

  void _showRouteDirections() {
    final selectedStops = _visibleStops
        .where((s) => s.isSelected && s.currentLocation.trim().isNotEmpty)
        .toList();

    if (selectedStops.length < 2) {
      showMessage(context, 'Choose at least 2 stops with an address.');
      return;
    }

    Navigator.of(context).pop();

    final origin = HomeLocationHelper.resolveLocationForDirections(
      selectedStops.first.currentLocation,
      widget.configuredHomeAddress,
    );
    final destination = HomeLocationHelper.resolveLocationForDirections(
      selectedStops.last.currentLocation,
      widget.configuredHomeAddress,
    );

    final waypoints = <String>[];
    for (int i = 1; i < selectedStops.length - 1; i++) {
      final resolved = HomeLocationHelper.resolveLocationForDirections(
        selectedStops[i].currentLocation,
        widget.configuredHomeAddress,
      );
      if (resolved.isNotEmpty) {
        waypoints.add(resolved);
      }
    }

    MapLauncherHelper.openMultiStopDirections(
      origin: origin,
      destination: destination,
      waypoints: waypoints,
    );
  }

  void _toggle(RouteStopItem item) {
    if (!item.isSelected && _selectedCount >= 10) {
      showMessage(context, 'Google Maps takes up to 10 stops.');
      return;
    }
    setState(() => item.isSelected = !item.isSelected);
  }

  /// [to] is the place in the list without the stop that moves.
  void _move(int from, int to) => setState(() {
        final visible = _visibleStops;
        final item = visible.removeAt(from);
        _stops.remove(item);
        _stops.insert(
            to < visible.length
                ? _stops.indexOf(visible[to])
                : _stops.indexOf(visible.last) + 1,
            item);
      });

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    // A list of its own, since moving changes it
    final stops = _visibleStops.toList();
    final transport = _stops
        .where((s) => s.activity?.category == ActivityCategory.transport)
        .length;
    return SheetFrame(
      key: const ValueKey('day_route_directions_dialog'),
      title: 'Directions for ${DateFormatters.dayOfWeek.format(widget.date)}',
      body: ReorderableListView.builder(
        buildDefaultDragHandles: false,
        padding: const EdgeInsets.all(TideSpace.s4),
        header: Padding(
          padding: const EdgeInsets.only(bottom: TideSpace.s3),
          child: Text(
            'Up to 10 stops open in Google Maps. $_selectedCount chosen.',
            style: TideText.body.copyWith(color: c.inkMuted),
          ),
        ),
        footer: transport == 0
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: TideSpace.s3),
                child: RowBlock(children: [
                  SwitchEntry(
                    switchKey:
                        const ValueKey('day_route_show_transport_toggle'),
                    title: 'Show trains, trams and transfers',
                    subtitle: '$transport stops you can add',
                    value: _showTransportStops,
                    onChanged: (show) =>
                        setState(() => _showTransportStops = show),
                  ),
                ]),
              ),
        itemCount: stops.length,
        onReorderItem: _move,
        itemBuilder: (context, index) => _stop(context, stops, index),
      ),
      footer: SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          key: const ValueKey('show_day_route_directions_button'),
          onPressed: _showRouteDirections,
          icon: const Icon(Icons.map_outlined, size: 20),
          label: const Text('Open in Google Maps'),
        ),
      ),
    );
  }

  Widget _stop(BuildContext context, List<RouteStopItem> stops, int index) {
    final c = context.tide;
    final item = stops[index];
    final on = item.isSelected;
    final number = stops.take(index + 1).where((s) => s.isSelected).length;
    final text = on ? c.ink : c.inkMuted;
    final corner = Radius.circular(
        index == 0 || index == stops.length - 1 ? TideRadius.card : 0);
    final address = item.currentLocation.trim();
    return Material(
      key: ValueKey(item.id),
      color: c.surface,
      shape: RoundedRectangleBorder(
        // Two of them meet between the stops
        side: BorderSide(color: c.line, width: .5),
        borderRadius: BorderRadius.vertical(
          top: index == 0 ? corner : Radius.zero,
          bottom: index == stops.length - 1 ? corner : Radius.zero,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        Row(children: [
          Expanded(
            child: InkWell(
              key: ValueKey('route_stop_${item.id}'),
              onTap: () =>
                  setState(() => _open = _open == item ? null : item),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 0, 10),
                child: Row(children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: on ? c.primary : c.other,
                    child: Text(on ? '$number' : '–',
                        textScaler: TextScaler.noScaling,
                        style: TideText.label.copyWith(
                            color: on ? c.onPrimary : c.onOther)),
                  ),
                  const SizedBox(width: TideSpace.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name,
                            style: TideText.bodyStrong.copyWith(color: text)),
                        Text(
                          !on
                              ? 'Left out'
                              : address.isEmpty
                                  ? 'Add an address to include it'
                                  : address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TideText.detail.copyWith(
                              color: on && address.isEmpty
                                  ? c.danger
                                  : c.inkMuted),
                        ),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ),
          IconButton(
            key: ValueKey('route_stop_checkbox_${item.id}'),
            isSelected: on,
            tooltip: on ? 'Leave out ${item.name}' : 'Include ${item.name}',
            icon: Icon(Icons.add_circle_outline_rounded, color: c.primary),
            selectedIcon:
                Icon(Icons.remove_circle_outline_rounded, color: c.inkMuted),
            onPressed: () => _toggle(item),
          ),
          ReorderableDragStartListener(
            index: index,
            child: Tooltip(
              message: 'Move ${item.name}',
              child: MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: SizedBox.square(
                  dimension: TideSpace.touch,
                  child: Icon(Icons.drag_handle_rounded, color: c.inkMuted),
                ),
              ),
            ),
          ),
        ]),
        if (_open == item)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                TextFormField(
                  key: ValueKey('route_stop_location_field_${item.id}'),
                  controller: _controllers[item.id],
                  decoration: const InputDecoration(labelText: 'Address'),
                  onChanged: (value) => setState(() {
                    item.currentLocation = value;
                    item.isLocationDirty = item.activity != null &&
                        value.trim() != item.initialLocation.trim();
                  }),
                ),
                if (item.isLocationDirty && widget.repo != null) ...[
                  const SizedBox(height: TideSpace.s2),
                  TextButton(
                    key: ValueKey('save_route_location_${item.id}'),
                    onPressed: item.isSaving
                        ? null
                        : () => _saveActivityLocation(item),
                    child: Text(item.isSaving
                        ? 'Saving…'
                        : 'Save to ${item.activity!.title}'),
                  ),
                ],
              ],
            ),
          ),
      ]),
    );
  }
}
