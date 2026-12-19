import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/home_location_helper.dart';
import '../../core/utils/map_launcher_helper.dart';
import '../../models/models.dart';
import '../../state/trip_providers.dart';
import 'location_selection_dialog.dart';

class ActivityDirectionsDialog extends ConsumerStatefulWidget {
  final Activity currentActivity;
  final List<Activity> dayActivities;
  final String? configuredHomeAddress;

  const ActivityDirectionsDialog({
    super.key,
    required this.currentActivity,
    required this.dayActivities,
    this.configuredHomeAddress,
  });

  /// Entrypoint:
  /// Iteration #31 Requirement 3:
  /// Directions on transport activities should not go directly to Google Maps,
  /// but show the "Get Directions" intermediate screen with From and To
  /// pre-selected based on the transport activity.
  static Future<void> openDirectionsForActivity({
    required BuildContext context,
    required Activity activity,
    required List<Activity> dayActivities,
    required String? configuredHomeAddress,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => ActivityDirectionsDialog(
        currentActivity: activity,
        dayActivities: dayActivities,
        configuredHomeAddress: configuredHomeAddress,
      ),
    );
  }

  @override
  ConsumerState<ActivityDirectionsDialog> createState() =>
      _ActivityDirectionsDialogState();
}

class _ActivityDirectionsDialogState
    extends ConsumerState<ActivityDirectionsDialog> {
  late final TextEditingController _fromController;
  late final TextEditingController _toController;

  @override
  void initState() {
    super.initState();
    if (widget.currentActivity.category == ActivityCategory.transport) {
      // Transport activity: pre-fill From and To with effective transport locations
      _fromController = TextEditingController(
        text: widget.currentActivity.effectiveFromLocation?.trim() ?? '',
      );
      _toController = TextEditingController(
        text: widget.currentActivity.effectiveToLocation?.trim() ?? '',
      );
    } else {
      // Non-transport:
      // 1. Prepopulate "To" with the location of the current activity
      final toInitial = widget.currentActivity.location?.trim() ??
          widget.currentActivity.effectiveToLocation?.trim() ??
          widget.currentActivity.effectiveFromLocation?.trim() ??
          '';
      _toController = TextEditingController(text: toInitial);

      // 2. Prepopulate "From" with the location of the previous non-transport activity of the day.
      // If there is no previous activity on that day, "From" is left empty.
      final sortedDayNonTransport = widget.dayActivities
          .where((a) => a.category != ActivityCategory.transport)
          .toList()
        ..sort((a, b) => a.startDateTime.compareTo(b.startDateTime));
      final currentIndex = sortedDayNonTransport
          .indexWhere((a) => a.id == widget.currentActivity.id);

      String fromInitial = '';
      if (currentIndex > 0) {
        for (int i = currentIndex - 1; i >= 0; i--) {
          final prev = sortedDayNonTransport[i];
          final loc = prev.location?.trim() ??
              prev.effectiveToLocation?.trim() ??
              prev.effectiveFromLocation?.trim();
          if (loc != null && loc.isNotEmpty) {
            fromInitial = loc;
            break;
          }
        }
      } else if (currentIndex == -1) {
        // If currentActivity was not in non-transport list, find previous by timestamp
        for (int i = sortedDayNonTransport.length - 1; i >= 0; i--) {
          final prev = sortedDayNonTransport[i];
          if (prev.startDateTime
              .isBefore(widget.currentActivity.startDateTime)) {
            final loc = prev.location?.trim() ??
                prev.effectiveToLocation?.trim() ??
                prev.effectiveFromLocation?.trim();
            if (loc != null && loc.isNotEmpty) {
              fromInitial = loc;
              break;
            }
          }
        }
      }
      _fromController = TextEditingController(text: fromInitial);
    }
  }

  @override
  void dispose() {
    _fromController.dispose();
    _toController.dispose();
    super.dispose();
  }

  void _swapLocations() {
    setState(() {
      final temp = _fromController.text;
      _fromController.text = _toController.text;
      _toController.text = temp;
    });
  }

  void _showDirections() {
    final from = _fromController.text.trim();
    final to = _toController.text.trim();

    if (from.isEmpty || to.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Please provide both From and To locations for directions.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    Navigator.of(context).pop();

    final origin = HomeLocationHelper.resolveLocationForDirections(
        from, widget.configuredHomeAddress);
    final destination = HomeLocationHelper.resolveLocationForDirections(
        to, widget.configuredHomeAddress);

    MapLauncherHelper.openDirections(
      origin: origin,
      destination: destination,
    );
  }

  Future<void> _pickLocation({required bool isFrom}) async {
    final trip = ref.read(activeTripProvider);
    final stays = ref.read(activeTripStaysProvider).value ?? [];
    final flights = ref.read(activeTripFlightsProvider).value ?? [];
    final allActs =
        ref.read(activeTripActivitiesProvider).value ?? widget.dayActivities;

    final result = await LocationSelectionDialog.show(
      context: context,
      stays: stays,
      dayActivities: widget.dayActivities,
      allActivities: allActs,
      dayFlights: flights.where((f) {
        final d = widget.currentActivity.date;
        return (f.departureTime.year == d.year &&
                f.departureTime.month == d.month &&
                f.departureTime.day == d.day) ||
            (f.arrivalTime.year == d.year &&
                f.arrivalTime.month == d.month &&
                f.arrivalTime.day == d.day);
      }).toList(),
      allFlights: flights,
      tripDays: trip?.daysList,
      initialDate: widget.currentActivity.date,
      currentActivityId: widget.currentActivity.id,
    );

    if (result != null) {
      setState(() {
        if (isFrom) {
          _fromController.text = result.location;
        } else {
          _toController.text = result.location;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 600;

    return Dialog(
      key: const ValueKey('activity_directions_dialog'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 40,
        vertical: 24,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isMobile ? double.infinity : 480,
        ),
        child: Padding(
          padding: EdgeInsets.all(isMobile ? 16 : 20),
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
                    child: const Icon(Icons.directions_rounded,
                        color: AppColors.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Get Directions',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          'For ${widget.currentActivity.title}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // From field (Iteration #33 Req 3: icons inside textbox removed)
              TextFormField(
                key: const ValueKey('directions_from_field'),
                controller: _fromController,
                decoration: InputDecoration(
                  labelText: 'From (Origin)',
                  hintText: 'Enter location or address',
                  suffixIcon: IconButton(
                    key: const ValueKey(
                        'directions_from_location_picker_button'),
                    tooltip:
                        'Select location from Stays, Activities, Airports, or Home',
                    icon: const Icon(Icons.more_horiz_rounded,
                        size: 20, color: AppColors.primary),
                    onPressed: () => _pickLocation(isFrom: true),
                  ),
                ),
              ),

              // Swap Button
              const SizedBox(height: 4),
              Center(
                child: IconButton(
                  key: const ValueKey('reverse_directions_button'),
                  tooltip: 'Swap From and To locations',
                  icon: const Icon(Icons.swap_vert_rounded,
                      color: AppColors.primary, size: 22),
                  onPressed: _swapLocations,
                ),
              ),
              const SizedBox(height: 4),

              // To field (Iteration #33 Req 3: prefix icon removed, old popup menu removed, only "..." picker)
              TextFormField(
                key: const ValueKey('directions_to_field'),
                controller: _toController,
                decoration: InputDecoration(
                  labelText: 'To (Destination)',
                  hintText: 'Enter location or address',
                  suffixIcon: IconButton(
                    key: const ValueKey(
                        'directions_to_location_picker_button'),
                    tooltip:
                        'Select location from Stays, Activities, Airports, or Home',
                    icon: const Icon(Icons.more_horiz_rounded,
                        size: 20, color: AppColors.primary),
                    onPressed: () => _pickLocation(isFrom: false),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Action buttons (Iteration #33 Req 3: "Directions" instead of "Show Directions")
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const ValueKey('show_directions_button'),
                    onPressed: _showDirections,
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
}
