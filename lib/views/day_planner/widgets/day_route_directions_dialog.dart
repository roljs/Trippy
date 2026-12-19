import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/home_location_helper.dart';
import '../../../core/utils/map_launcher_helper.dart';
import '../../../data/repositories/trip_repository.dart';
import '../../../models/models.dart';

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
    return showDialog<void>(
      context: context,
      builder: (ctx) => DayRouteDirectionsDialog(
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
      ? _stops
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
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Location saved for "${item.name}"'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => item.isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save location: $e')),
        );
      }
    }
  }

  void _showRouteDirections() {
    final selectedStops = _visibleStops
        .where((s) => s.isSelected && s.currentLocation.trim().isNotEmpty)
        .toList();

    if (selectedStops.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Please select at least 2 stops with valid addresses for directions.'),
          duration: Duration(seconds: 2),
        ),
      );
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

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 600;
    final visibleStops = _visibleStops;

    return Dialog(
      key: const ValueKey('day_route_directions_dialog'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 40,
        vertical: 24,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isMobile ? double.infinity : 580,
          maxHeight: 680,
        ),
        child: Padding(
          padding: EdgeInsets.all(isMobile ? 12 : 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primaryContainer.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.map_rounded,
                        color: AppColors.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Day ${widget.dayNumber} Route Directions',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          'Select & reorder up to 10 stops for Google Maps route ($_selectedCount/10 selected)',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('day_route_close_button'),
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Iteration #33 Requirement 1:
              // Toggle at top allowing to show or hide locations from Transport Activities (hidden by default)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.transportContainer.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: AppColors.transport.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.directions_car_rounded,
                        size: 16, color: AppColors.transport),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Show Transport activities',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Switch.adaptive(
                      key: const ValueKey('day_route_show_transport_toggle'),
                      value: _showTransportStops,
                      activeTrackColor: AppColors.primary,
                      onChanged: (val) {
                        setState(() => _showTransportStops = val);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),

              // Info Banner
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300, width: 0.8),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        size: 16, color: AppColors.textSecondary),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Drag handles to change order. Edit locations and tap 💾 to save changes to activities.',
                        style: TextStyle(
                            fontSize: 11, color: AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Stops Reorderable List
              Expanded(
                child: ReorderableListView.builder(
                  buildDefaultDragHandles: false,
                  itemCount: visibleStops.length,
                  onReorderItem: (oldIndex, newIndex) {
                    setState(() {
                      final item = visibleStops[oldIndex];
                      final realOldIndex = _stops.indexOf(item);
                      _stops.removeAt(realOldIndex);
                      if (newIndex >= visibleStops.length) {
                        _stops.add(item);
                      } else {
                        final target = visibleStops[
                            newIndex > oldIndex ? newIndex - 1 : newIndex];
                        final realTargetIndex = _stops.indexOf(target);
                        _stops.insert(
                            newIndex > oldIndex
                                ? realTargetIndex + 1
                                : realTargetIndex,
                            item);
                      }
                    });
                  },
                  itemBuilder: (context, index) {
                    final item = visibleStops[index];
                    final controller = _controllers[item.id]!;

                    return _buildStopTile(
                      key: ValueKey(item.id),
                      item: item,
                      controller: controller,
                      index: index,
                      isMobile: isMobile,
                    );
                  },
                ),
              ),

              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),

              // Action buttons (Iteration #33 Req 2: "Directions" instead of "Show Directions")
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const ValueKey('show_day_route_directions_button'),
                    onPressed: _showRouteDirections,
                    icon: const Icon(Icons.directions_rounded, size: 18),
                    label: const Text('Directions'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStopTile({
    required Key key,
    required RouteStopItem item,
    required TextEditingController controller,
    required int index,
    required bool isMobile,
  }) {
    IconData icon;
    Color iconColor;
    switch (item.type) {
      case RouteStopType.wakeUp:
        icon = Icons.wb_sunny_rounded;
        iconColor = const Color(0xFFD97706);
        break;
      case RouteStopType.sleepAt:
        icon = Icons.bedtime_rounded;
        iconColor = const Color(0xFF4F46E5);
        break;
      case RouteStopType.activity:
        if (item.activity?.category == ActivityCategory.transport) {
          icon = Icons.directions_car_rounded;
          iconColor = AppColors.transport;
        } else {
          icon = Icons.place_rounded;
          iconColor = AppColors.primary;
        }
        break;
    }

    final saveButton = (item.isLocationDirty && item.activity != null)
        ? IconButton(
            key: ValueKey('save_route_location_${item.id}'),
            icon: item.isSaving
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_rounded,
                    size: 18, color: AppColors.primary),
            tooltip: 'Save location to activity',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: item.isSaving ? null : () => _saveActivityLocation(item),
          )
        : null;

    final checkbox = Checkbox(
      key: ValueKey('route_stop_checkbox_${item.id}'),
      value: item.isSelected,
      activeColor: AppColors.primary,
      visualDensity: VisualDensity.compact,
      onChanged: (bool? val) {
        if (val == true && _selectedCount >= 10) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content:
                  Text('Google Maps supports a maximum of 10 route stops.'),
              duration: Duration(seconds: 2),
            ),
          );
          return;
        }
        setState(() => item.isSelected = val ?? false);
      },
    );

    final dragHandle = ReorderableDragStartListener(
      index: index,
      child: const MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Icon(Icons.drag_indicator_rounded,
              size: 20, color: AppColors.textMuted),
        ),
      ),
    );

    // Iteration #33 Requirement 2:
    // Optimize for mobile UI: Maximize horizontal space given to the Activity and location text,
    // placing other controls on a separate line vertically.
    if (isMobile) {
      return Card(
        key: key,
        margin: const EdgeInsets.symmetric(vertical: 4),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: item.isSelected
                ? AppColors.primary.withValues(alpha: 0.4)
                : Colors.grey.shade200,
          ),
        ),
        color: item.isSelected ? Colors.white : Colors.grey.shade50,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Line 1: Controls (Drag handle, Checkbox, Icon, Stop badge, Save button)
              Row(
                children: [
                  dragHandle,
                  checkbox,
                  Icon(icon, size: 16, color: iconColor),
                  const SizedBox(width: 6),
                  Text(
                    'Stop ${index + 1}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: iconColor,
                    ),
                  ),
                  const Spacer(),
                  ?saveButton,
                ],
              ),
              // Line 2: Activity Title & Location field (Full width!)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: item.isSelected
                            ? AppColors.textPrimary
                            : AppColors.textMuted,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    TextFormField(
                      key: ValueKey('route_stop_location_field_${item.id}'),
                      controller: controller,
                      style: const TextStyle(fontSize: 12),
                      decoration: const InputDecoration(
                        hintText: 'Enter address / location',
                        isDense: true,
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      ),
                      onChanged: (val) {
                        setState(() {
                          item.currentLocation = val;
                          item.isLocationDirty = item.activity != null &&
                              val.trim() != item.initialLocation.trim();
                        });
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Desktop/Tablet inline row
    return Card(
      key: key,
      margin: const EdgeInsets.symmetric(vertical: 4),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: item.isSelected
              ? AppColors.primary.withValues(alpha: 0.4)
              : Colors.grey.shade200,
        ),
      ),
      color: item.isSelected ? Colors.white : Colors.grey.shade50,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            dragHandle,
            checkbox,
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.name,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: item.isSelected
                          ? AppColors.textPrimary
                          : AppColors.textMuted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  TextFormField(
                    key: ValueKey('route_stop_location_field_${item.id}'),
                    controller: controller,
                    style: const TextStyle(fontSize: 12),
                    decoration: const InputDecoration(
                      hintText: 'Enter address / location',
                      isDense: true,
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    ),
                    onChanged: (val) {
                      setState(() {
                        item.currentLocation = val;
                        item.isLocationDirty = item.activity != null &&
                            val.trim() != item.initialLocation.trim();
                      });
                    },
                  ),
                ],
              ),
            ),
            if (saveButton != null) ...[
              const SizedBox(width: 4),
              saveButton,
            ],
          ],
        ),
      ),
    );
  }
}
