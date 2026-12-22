import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  /// Asks for both ends, with what is known already filled in.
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

  /// Tried to open directions without both ends
  bool _incomplete = false;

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
      setState(() => _incomplete = true);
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

  Widget _field(String label, String end, TextEditingController controller,
          {required bool isFrom}) =>
      TextFormField(
        key: ValueKey('directions_${end}_field'),
        controller: controller,
        minLines: 1,
        maxLines: 2,
        onChanged: (_) {
          if (_incomplete) setState(() {});
        },
        decoration: InputDecoration(
          labelText: label,
          hintText: 'Place or address',
          errorText: _incomplete && controller.text.trim().isEmpty
              ? 'Add a place'
              : null,
          suffixIcon: IconButton(
            key: ValueKey('directions_${end}_location_picker_button'),
            tooltip: 'Choose from your plans',
            icon: const Icon(Icons.place_outlined, size: 22),
            onPressed: () => _pickLocation(isFrom: isFrom),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
        key: const ValueKey('activity_directions_dialog'),
        title: const Text('Directions'),
        scrollable: true,
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field('From', 'from', _fromController, isFrom: true),
              Center(
                child: TextButton.icon(
                  key: const ValueKey('reverse_directions_button'),
                  onPressed: _swapLocations,
                  icon: const Icon(Icons.swap_vert_rounded, size: 20),
                  label: const Text('Swap'),
                ),
              ),
              _field('To', 'to', _toController, isFrom: false),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            key: const ValueKey('show_directions_button'),
            onPressed: _showDirections,
            icon: const Icon(Icons.map_outlined, size: 20),
            label: const Text('Open in Maps'),
          ),
        ],
      );
}
