import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';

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
    return showDialog<LocationSelectionResult>(
      context: context,
      builder: (ctx) => LocationSelectionDialog(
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

class _ActivityOption {
  final String title;
  final String subtitle;
  final String location;
  final Key key;

  const _ActivityOption({
    required this.title,
    required this.subtitle,
    required this.location,
    required this.key,
  });
}

class _LocationSelectionDialogState extends State<LocationSelectionDialog> {
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    final candidateDate = widget.initialDate ??
        widget.dayActivities.firstOrNull?.date ??
        widget.allActivities?.firstOrNull?.date ??
        widget.tripDays?.firstOrNull ??
        widget.stays.firstOrNull?.checkInDate ??
        widget.dayFlights.firstOrNull?.departureTime ??
        widget.allFlights?.firstOrNull?.departureTime ??
        DateTime.now();
    _selectedDate =
        DateTime(candidateDate.year, candidateDate.month, candidateDate.day);
  }

  List<Activity> get _effectiveAllActivities =>
      widget.allActivities ?? widget.dayActivities;

  List<Flight> get _effectiveAllFlights =>
      widget.allFlights ?? widget.dayFlights;

  List<DateTime> _computeDays() {
    if (widget.tripDays != null && widget.tripDays!.isNotEmpty) {
      return widget.tripDays!
          .map((d) => DateTime(d.year, d.month, d.day))
          .toList();
    }
    final dateSet = <DateTime>{};
    dateSet.add(DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day));
    for (final a in _effectiveAllActivities) {
      dateSet.add(DateTime(a.date.year, a.date.month, a.date.day));
    }
    for (final s in widget.stays) {
      dateSet.add(DateTime(s.checkInDate.year, s.checkInDate.month, s.checkInDate.day));
      dateSet.add(DateTime(s.checkOutDate.year, s.checkOutDate.month, s.checkOutDate.day));
    }
    for (final f in _effectiveAllFlights) {
      dateSet.add(DateTime(f.departureTime.year, f.departureTime.month, f.departureTime.day));
      dateSet.add(DateTime(f.arrivalTime.year, f.arrivalTime.month, f.arrivalTime.day));
    }
    final list = dateSet.toList()..sort();
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final currDate =
        DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);

    // Tab 1: Stays active on _selectedDate
    final staysForDay = widget.stays.where((s) {
      final start =
          DateTime(s.checkInDate.year, s.checkInDate.month, s.checkInDate.day);
      final end =
          DateTime(s.checkOutDate.year, s.checkOutDate.month, s.checkOutDate.day);
      return !currDate.isBefore(start) && !currDate.isAfter(end);
    }).toList();

    // Tab 2: Non-transport activities on _selectedDate
    final activitiesForDay = _effectiveAllActivities.where((a) {
      if (a.category == ActivityCategory.transport) return false;
      if (widget.currentActivityId != null && a.id == widget.currentActivityId) {
        return false;
      }
      return a.date.year == _selectedDate.year &&
          a.date.month == _selectedDate.month &&
          a.date.day == _selectedDate.day;
    }).toList();

    // Expand activities: multi-location activities get an entry per location
    final activityOptions = <_ActivityOption>[];
    for (final act in activitiesForDay) {
      if (act.locations.length > 1) {
        for (int i = 0; i < act.locations.length; i++) {
          final loc = act.locations[i].trim();
          if (loc.isNotEmpty) {
            activityOptions.add(_ActivityOption(
              title: '${act.title} (${i + 1}/${act.locations.length})',
              subtitle: loc,
              location: loc,
              key: ValueKey('location_picker_act_${act.id}_$i'),
            ));
          }
        }
      } else {
        final targetLoc = (act.location != null && act.location!.trim().isNotEmpty)
            ? act.location!.trim()
            : (act.locations.isNotEmpty ? act.locations.first.trim() : act.title);
        activityOptions.add(_ActivityOption(
          title: act.title,
          subtitle: (act.location != null && act.location!.isNotEmpty)
              ? act.location!
              : act.startTime,
          location: targetLoc,
          key: ValueKey('location_picker_act_${act.id}'),
        ));
      }
    }

    // Tab 3: Airports from flights departing or arriving on _selectedDate
    final flightsForDay = _effectiveAllFlights.where((f) {
      final dep = f.departureTime;
      final arr = f.arrivalTime;
      final isDep = dep.year == _selectedDate.year &&
          dep.month == _selectedDate.month &&
          dep.day == _selectedDate.day;
      final isArr = arr.year == _selectedDate.year &&
          arr.month == _selectedDate.month &&
          arr.day == _selectedDate.day;
      return isDep || isArr;
    }).toList();

    final airportMap = <String, List<String>>{};
    for (final f in flightsForDay) {
      final flightDesc = '${f.airline} ${f.flightNumber}'.trim();
      final dep = f.departureAirport.trim();
      if (dep.isNotEmpty) {
        airportMap.putIfAbsent(dep, () => []);
        final label =
            flightDesc.isNotEmpty ? 'Departure • $flightDesc' : 'Departure airport';
        if (!airportMap[dep]!.contains(label)) {
          airportMap[dep]!.add(label);
        }
      }
      final arr = f.arrivalAirport.trim();
      if (arr.isNotEmpty) {
        airportMap.putIfAbsent(arr, () => []);
        final label =
            flightDesc.isNotEmpty ? 'Arrival • $flightDesc' : 'Arrival airport';
        if (!airportMap[arr]!.contains(label)) {
          airportMap[arr]!.add(label);
        }
      }
    }
    final airports = airportMap.keys.toList();

    // Tab 4: Transport activities on _selectedDate
    final transportActivitiesForDay = _effectiveAllActivities.where((a) {
      if (a.category != ActivityCategory.transport) return false;
      if (widget.currentActivityId != null && a.id == widget.currentActivityId) {
        return false;
      }
      return a.date.year == _selectedDate.year &&
          a.date.month == _selectedDate.month &&
          a.date.day == _selectedDate.day;
    }).toList();

    final transportOptions = <_ActivityOption>[];
    for (final act in transportActivitiesForDay) {
      final fromLoc = act.effectiveFromLocation?.trim();
      if (fromLoc != null && fromLoc.isNotEmpty) {
        transportOptions.add(_ActivityOption(
          title: '${act.title} (1/2 - From)',
          subtitle: fromLoc,
          location: fromLoc,
          key: ValueKey('location_picker_transport_${act.id}_from'),
        ));
      }
      final toLoc = act.effectiveToLocation?.trim();
      if (toLoc != null && toLoc.isNotEmpty) {
        transportOptions.add(_ActivityOption(
          title: '${act.title} (2/2 - To)',
          subtitle: toLoc,
          location: toLoc,
          key: ValueKey('location_picker_transport_${act.id}_to'),
        ));
      }
    }

    // Days for dropdown navigation
    final days = _computeDays();
    final currentDayIndex = days.indexWhere((d) =>
        d.year == _selectedDate.year &&
        d.month == _selectedDate.month &&
        d.day == _selectedDate.day);
    final safeDayIndex = currentDayIndex >= 0 ? currentDayIndex : 0;
    final dayNumber = safeDayIndex + 1;

    final isMobile = MediaQuery.sizeOf(context).width < 600;

    return Dialog(
      key: const ValueKey('location_selection_dialog'),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 40,
        vertical: 24,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isMobile ? double.infinity : 480,
          maxHeight: 620,
        ),
        child: DefaultTabController(
          length: 4,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 16, 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primaryContainer.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.place_rounded,
                          color: AppColors.primary, size: 20),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Select Location',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'Pick from stays, day activities, airports, or Home',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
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
              ),

              // Day Filter Navigation Header (identical to Day Planner top day selector)
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      key: const ValueKey('location_picker_prev_day_button'),
                      icon: const Icon(Icons.chevron_left_rounded, size: 22),
                      tooltip: 'Previous Day',
                      visualDensity: VisualDensity.compact,
                      onPressed: safeDayIndex > 0
                          ? () => setState(
                              () => _selectedDate = days[safeDayIndex - 1])
                          : null,
                    ),
                    PopupMenuButton<int>(
                      key: const ValueKey('location_picker_day_dropdown'),
                      tooltip: 'Jump to specific day',
                      initialValue: safeDayIndex,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.calendar_today_rounded,
                                size: 13, color: Colors.grey.shade700),
                            const SizedBox(width: 6),
                            Text(
                              'Day $dayNumber of ${days.length}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.arrow_drop_down_rounded, size: 18),
                          ],
                        ),
                      ),
                      itemBuilder: (ctx) {
                        return [
                          for (int k = 0; k < days.length; k++)
                            PopupMenuItem<int>(
                              value: k,
                              child: Row(
                                children: [
                                  Text(
                                    'Day ${k + 1}',
                                    style: TextStyle(
                                      fontWeight: k == safeDayIndex
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: k == safeDayIndex
                                          ? AppColors.primary
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    DateFormatters.dayHeader.format(days[k]),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ];
                      },
                      onSelected: (idx) =>
                          setState(() => _selectedDate = days[idx]),
                    ),
                    IconButton(
                      key: const ValueKey('location_picker_next_day_button'),
                      icon: const Icon(Icons.chevron_right_rounded, size: 22),
                      tooltip: 'Next Day',
                      visualDensity: VisualDensity.compact,
                      onPressed: safeDayIndex < days.length - 1
                          ? () => setState(
                              () => _selectedDate = days[safeDayIndex + 1])
                          : null,
                    ),
                  ],
                ),
              ),

              // Quick Home selection option
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: InkWell(
                  key: const ValueKey('quick_select_home_chip'),
                  onTap: () {
                    Navigator.of(context).pop(
                      const LocationSelectionResult(
                        location: 'Home',
                        isHome: true,
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.25),
                        width: 1,
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.home_rounded,
                            color: AppColors.primary, size: 18),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Home',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                'Sets location to "Home"',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 4),

              // Tabs
              TabBar(
                labelColor: AppColors.primary,
                unselectedLabelColor: AppColors.textSecondary,
                indicatorColor: AppColors.primary,
                labelStyle:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                tabs: [
                  Tab(
                    icon: const Icon(Icons.hotel_rounded, size: 18),
                    text: isMobile ? null : 'Stays (${staysForDay.length})',
                  ),
                  Tab(
                    icon: const Icon(Icons.local_activity_rounded, size: 18),
                    text: isMobile
                        ? null
                        : 'Activities (${activityOptions.length})',
                  ),
                  Tab(
                    icon: const Icon(Icons.flight_rounded, size: 18),
                    text: isMobile ? null : 'Airports (${airports.length})',
                  ),
                  Tab(
                    icon: const Icon(Icons.directions_car_rounded, size: 18),
                    text: isMobile
                        ? null
                        : 'Transport (${transportOptions.length})',
                  ),
                ],
              ),

              // Tab views
              Expanded(
                child: TabBarView(
                  children: [
                    // Tab 1: Stays of the selected day
                    _buildStaysList(context, staysForDay),
                    // Tab 2: Non-transport activities of the selected day
                    _buildActivitiesList(context, activityOptions),
                    // Tab 3: Airports of the selected day's flights
                    _buildAirportsList(context, airports, airportMap),
                    // Tab 4: Transport activities of the selected day
                    _buildTransportList(context, transportOptions),
                  ],
                ),
              ),

              const Divider(height: 1),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStaysList(BuildContext context, List<Stay> staysForDay) {
    if (staysForDay.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Text(
            widget.stays.isEmpty
                ? 'No stays added to this trip yet.'
                : 'No stays scheduled for this day.',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: staysForDay.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final stay = staysForDay[index];
        final loc = (stay.address != null && stay.address!.trim().isNotEmpty)
            ? stay.address!.trim()
            : stay.name;

        return ListTile(
          key: ValueKey('location_picker_stay_${stay.id}'),
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          leading: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.stayContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.hotel_rounded,
                size: 16, color: AppColors.stay),
          ),
          title: Text(
            stay.name,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: stay.address != null && stay.address!.isNotEmpty
              ? Text(
                  stay.address!,
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              : null,

          onTap: () {
            Navigator.of(context).pop(
              LocationSelectionResult(
                location: loc,
                stayId: stay.id,
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildActivitiesList(
      BuildContext context, List<_ActivityOption> options) {
    if (options.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24.0),
          child: Text(
            'No other activities scheduled for this day.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: options.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final option = options[index];

        return ListTile(
          key: option.key,
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          leading: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.primaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.place_outlined,
                size: 16, color: AppColors.primary),
          ),
          title: Text(
            option.title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            option.subtitle,
            style: const TextStyle(
                fontSize: 11, color: AppColors.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),

          onTap: () {
            Navigator.of(context).pop(
              LocationSelectionResult(
                location: option.location,
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAirportsList(
    BuildContext context,
    List<String> airports,
    Map<String, List<String>> airportMap,
  ) {
    if (airports.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24.0),
          child: Text(
            'No flights scheduled for this day.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: airports.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final airport = airports[index];
        final flightDetails = airportMap[airport] ?? [];

        return ListTile(
          key: ValueKey('location_picker_airport_$airport'),
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          leading: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.flightContainer.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.flight_takeoff_rounded,
                size: 16, color: AppColors.flight),
          ),
          title: Text(
            airport,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: flightDetails.isNotEmpty
              ? Text(
                  flightDetails.join(', '),
                  style: const TextStyle(
                      fontSize: 11, color: AppColors.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              : null,

          onTap: () {
            Navigator.of(context).pop(
              LocationSelectionResult(
                location: airport,
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildTransportList(
      BuildContext context, List<_ActivityOption> options) {
    if (options.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24.0),
          child: Text(
            'No transport activities scheduled for this day.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: options.length,
      separatorBuilder: (context, index) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final option = options[index];

        return ListTile(
          key: option.key,
          dense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          leading: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.transportContainer.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.directions_car_rounded,
                size: 16, color: AppColors.transport),
          ),
          title: Text(
            option.title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            option.subtitle,
            style: const TextStyle(
                fontSize: 11, color: AppColors.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),

          onTap: () {
            Navigator.of(context).pop(
              LocationSelectionResult(
                location: option.location,
              ),
            );
          },
        );
      },
    );
  }
}
