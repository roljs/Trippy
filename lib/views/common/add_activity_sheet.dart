import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/date_formatters.dart';
import '../../core/utils/city_color_helper.dart';
import '../../core/utils/location_inference_helper.dart';
import '../../core/utils/home_location_helper.dart';
import '../../core/utils/map_launcher_helper.dart';
import '../../models/models.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import 'add_flight_sheet.dart';
import 'add_stay_sheet.dart';
import 'group_item_controls_section.dart';
import 'group_party_details_section.dart';
import 'location_selection_dialog.dart';
import 'details_docs_tabs.dart';
import 'notes_and_attachments_section.dart';
import 'modification_source_badge.dart';

class AddActivitySheet extends ConsumerStatefulWidget {
  final Activity? activityToEdit;
  final DateTime? initialDate;
  final String? initialTitle;
  final ActivityCategory? initialCategory;
  final TimeOfDay? initialStartTime;
  final TimeOfDay? initialEndTime;
  final String? initialMealType;

  const AddActivitySheet({
    super.key,
    this.activityToEdit,
    this.initialDate,
    this.initialTitle,
    this.initialCategory,
    this.initialStartTime,
    this.initialEndTime,
    this.initialMealType,
  });

  @override
  ConsumerState<AddActivitySheet> createState() => _AddActivitySheetState();
}

class _AddActivitySheetState extends ConsumerState<AddActivitySheet> {
  final _titleController = TextEditingController();
  final List<TextEditingController> _locationControllers = [];
  TextEditingController get _locationController {
    if (_locationControllers.isEmpty) {
      _locationControllers.add(TextEditingController());
    }
    return _locationControllers.first;
  }
  final _fromLocationController = TextEditingController();
  final _toLocationController = TextEditingController();
  final _confirmationController = TextEditingController();
  final _notesController = TextEditingController();
  List<String> _links = [];
  List<String> _attachments = [];
  Map<String, AttachmentMeta> _attachmentMeta = {};
  bool _showDocs = false;
  bool _isVisibleToGroup = true;
  bool _isSaving = false;

  late ActivityCategory _category;
  late BookingStatus _bookingStatus;
  late DateTime _selectedDate;
  TimeOfDay _startTime = const TimeOfDay(hour: 10, minute: 0);
  TimeOfDay? _endTime;
  String? _selectedStayId;
  String? _selectedFlightId;
  String? _mealType;
  String? _transportDirection; // 'to_airport' or 'from_airport'
  String? _fromStayId;
  String? _toStayId;
  bool _isFlightTransfer = false;
  final Set<int> _expandedSections = {1, 2, 3, 4, 5};
  bool _isNotesFullScreen = false;

  void _toggleSection(int sectionId) {
    setState(() {
      if (_expandedSections.contains(sectionId)) {
        _expandedSections.remove(sectionId);
      } else {
        _expandedSections.add(sectionId);
      }
    });
  }

  String _getCategorySummary(Stay? stay, Flight? flight) {
    var s = _category.displayName;
    if (_category == ActivityCategory.dining && _mealType != null) {
      s += ' (${_mealType![0].toUpperCase()}${_mealType!.substring(1)})';
    } else if (_category == ActivityCategory.stay && stay != null) {
      s += ' • ${stay.name}';
    } else if (_category == ActivityCategory.transport && _isFlightTransfer && flight != null) {
      s += ' • Flight ${flight.flightNumber}';
    }
    return s;
  }

  String _getDateTimeSummary(DateTime matchedDay, List<DateTime> tripDays) {
    final dayNum = tripDays.indexOf(matchedDay) + 1;
    final end = _endTime != null ? ' - ${_formatTimeOfDay(_endTime!)}' : '';
    return 'Day $dayNum • ${_formatTimeOfDay(_startTime)}$end';
  }

  String _getLocationSummary() {
    if (_category == ActivityCategory.transport) {
      final from = _fromLocationController.text.trim();
      final to = _toLocationController.text.trim();
      if (from.isNotEmpty && to.isNotEmpty) return '$from → $to';
      if (to.isNotEmpty) return to;
      if (from.isNotEmpty) return from;
      return 'Not set';
    }
    final locs = _locationControllers
        .map((c) => c.text.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (locs.isNotEmpty) return locs.join(', ');
    final single = _locationController.text.trim();
    return single.isNotEmpty ? single : 'Not set';
  }

  String _getBookingSummary(bool hideBookingSection) {
    if (hideBookingSection) {
      return _category == ActivityCategory.stay ? 'Linked to Stay' : 'Linked to Flight';
    }
    final ref = _confirmationController.text.trim();
    return ref.isNotEmpty
        ? '${_bookingStatus.displayName} • $ref'
        : _bookingStatus.displayName;
  }

  String _getNotesSummary() {
    final notes = _notesController.text.trim();
    if (notes.isEmpty) return 'No notes';
    return notes.length > 30 ? '${notes.substring(0, 30)}...' : notes;
  }

  @override
  void dispose() {
    _titleController.dispose();
    for (final c in _locationControllers) {
      c.dispose();
    }
    _fromLocationController.dispose();
    _toLocationController.dispose();
    _confirmationController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final edit = widget.activityToEdit;
    if (edit != null) {
      _titleController.text = edit.title;
      if (edit.locations.isNotEmpty) {
        for (final loc in edit.locations) {
          _locationControllers.add(TextEditingController(text: loc));
        }
      } else if (edit.location != null && edit.location!.isNotEmpty) {
        _locationControllers.add(TextEditingController(text: edit.location!));
      }
      _confirmationController.text = edit.confirmationRef ?? '';
      _notesController.text = edit.notes ?? '';
      _links = edit.links.toList();
      _attachments = edit.attachments.toList();
      _attachmentMeta = edit.attachmentMeta;
      _category = edit.category;
      _bookingStatus = edit.bookingStatus;
      _selectedDate = edit.date;
      _selectedStayId = edit.stayId;
      _selectedFlightId = edit.flightId;
      _isFlightTransfer = edit.flightId != null;
      _mealType = edit.mealType;
      _fromLocationController.text = edit.effectiveFromLocation ?? '';
      _toLocationController.text = edit.effectiveToLocation ?? '';
      _transportDirection = edit.transportDirection;
      if (_transportDirection == null && edit.flightId != null) {
        if (edit.isToAirport) {
          _transportDirection = 'to_airport';
        } else if (edit.isFromAirport) {
          _transportDirection = 'from_airport';
        }
      }
      _fromStayId = edit.fromStayId;
      _toStayId = edit.toStayId;
      _isVisibleToGroup = edit.isVisibleToGroup;
      final startParts = edit.startTime.split(':');
      if (startParts.length >= 2) {
        _startTime = TimeOfDay(
          hour: int.tryParse(startParts[0]) ?? 10,
          minute: int.tryParse(startParts[1]) ?? 0,
        );
      }
      if (edit.endTime != null) {
        final endParts = edit.endTime!.split(':');
        if (endParts.length >= 2) {
          _endTime = TimeOfDay(
            hour: int.tryParse(endParts[0]) ?? 12,
            minute: int.tryParse(endParts[1]) ?? 0,
          );
        }
      }
    } else {
      _titleController.text = widget.initialTitle ?? '';
      _category = widget.initialCategory ?? ActivityCategory.attraction;
      _bookingStatus = BookingStatus.planned;
      _mealType = widget.initialMealType;
      if (_mealType == null && widget.initialTitle != null) {
        final t = widget.initialTitle!.toLowerCase();
        if (t.contains('breakfast') || t.contains('desayuno')) {
          _mealType = 'breakfast';
        } else if (t.contains('lunch') || t.contains('almuerzo')) {
          _mealType = 'lunch';
        } else if (t.contains('dinner') || t.contains('cena')) {
          _mealType = 'dinner';
        }
      }
      final activeTrip = ref.read(activeTripProvider);
      _isVisibleToGroup =
          activeTrip?.groupDefaultVisibility.defaultItemVisible ?? true;
      _selectedDate = widget.initialDate ?? activeTrip?.startDate ?? DateTime.now();
      if (widget.initialStartTime != null) {
        _startTime = widget.initialStartTime!;
      }
      if (widget.initialEndTime != null) {
        _endTime = widget.initialEndTime;
      }
    }
    if (_locationControllers.isEmpty) {
      _locationControllers.add(TextEditingController());
    }
  }

  String _formatTimeOfDay(TimeOfDay tod) {
    final h = tod.hour.toString().padLeft(2, '0');
    final m = tod.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  TimeOfDay _parseTimeOfDay(String? timeStr, {required int defaultHour, int defaultMinute = 0}) {
    if (timeStr == null || timeStr.isEmpty) {
      return TimeOfDay(hour: defaultHour, minute: defaultMinute);
    }
    final parts = timeStr.split(':');
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? defaultHour,
      minute: parts.length > 1 ? int.tryParse(parts[1]) ?? defaultMinute : defaultMinute,
    );
  }

  void _applyStayCheckIn(Stay stay) {
    setState(() {
      _titleController.text = 'Check-in: ${stay.name}';
      _selectedDate = stay.checkInDate;
      _startTime = _parseTimeOfDay(stay.checkInTime, defaultHour: 15);
      _locationController.text = stay.address ?? stay.name;
      _confirmationController.text = stay.confirmationCode ?? '';
      if (stay.notes != null && stay.notes!.isNotEmpty) {
        _notesController.text = stay.notes!;
      }
      _bookingStatus = BookingStatus.booked;
    });
  }

  void _applyStayCheckOut(Stay stay) {
    setState(() {
      _titleController.text = 'Check-out: ${stay.name}';
      _selectedDate = stay.checkOutDate;
      _startTime = _parseTimeOfDay(stay.checkOutTime, defaultHour: 11);
      _locationController.text = stay.address ?? stay.name;
      _confirmationController.text = stay.confirmationCode ?? '';
      if (stay.notes != null && stay.notes!.isNotEmpty) {
        _notesController.text = stay.notes!;
      }
      _bookingStatus = BookingStatus.booked;
    });
  }

  void _applyFlightDepartureTransfer(Flight flight) {
    setState(() {
      _transportDirection = 'to_airport';
      _toStayId = null;
      _toLocationController.text = flight.departureAirport;
      final depAirport = flight.departureAirport;
      final depName = depAirport.contains('(')
          ? depAirport.substring(depAirport.indexOf('(') + 1, depAirport.indexOf(')'))
          : depAirport.split(' ').first;
      if (_titleController.text.isEmpty ||
          _titleController.text.startsWith('Transport:') ||
          _titleController.text.toLowerCase().contains('airport to hotel')) {
        _titleController.text = 'Transport: Hotel to $depName Airport';
      }
      final depTransferTime = flight.departureTime.subtract(const Duration(hours: 2));
      _selectedDate = DateTime(depTransferTime.year, depTransferTime.month, depTransferTime.day);
      _startTime = TimeOfDay(hour: depTransferTime.hour, minute: depTransferTime.minute);
      _locationController.text = '$depAirport Airport';
      _notesController.text = 'Ground transfer to airport for flight ${flight.airline} ${flight.flightNumber}';
      _bookingStatus = BookingStatus.planned;
    });
  }

  void _applyFlightArrivalTransfer(Flight flight) {
    setState(() {
      _transportDirection = 'from_airport';
      _fromStayId = null;
      _fromLocationController.text = flight.arrivalAirport;
      final arrAirport = flight.arrivalAirport;
      final arrName = arrAirport.contains('(')
          ? arrAirport.substring(arrAirport.indexOf('(') + 1, arrAirport.indexOf(')'))
          : arrAirport.split(' ').first;
      if (_titleController.text.isEmpty ||
          _titleController.text.startsWith('Transport:') ||
          _titleController.text.toLowerCase().contains('hotel to')) {
        _titleController.text = 'Transport: $arrName Airport to Hotel';
      }
      final arrTransferTime = flight.arrivalTime.add(const Duration(minutes: 45));
      _selectedDate = DateTime(arrTransferTime.year, arrTransferTime.month, arrTransferTime.day);
      _startTime = TimeOfDay(hour: arrTransferTime.hour, minute: arrTransferTime.minute);
      _locationController.text = '$arrAirport Airport';
      _notesController.text = 'Ground transfer from airport to hotel after flight ${flight.airline} ${flight.flightNumber}';
      _bookingStatus = BookingStatus.planned;
    });
  }

  /// Null for an item that is not saved yet.
  SaveAttachment? _attachmentSaver() {
    final id = widget.activityToEdit?.id;
    if (id == null) return null;
    final item = editableItemProvider((type: GroupItemType.activity, id: id));
    if (ref.watch(item) == null) return null;
    return (attachment, {replaces, meta}) => saveAttachment(
          ref.read(tripRepositoryProvider),
          ref.read(item)!,
          attachment,
          replaces: replaces,
          meta: meta,
        );
  }

  @override
  Widget build(BuildContext context) {
    final activeTrip = ref.watch(activeTripProvider);
    final repo = ref.watch(tripRepositoryProvider);
    final isEditing = widget.activityToEdit != null;

    if (activeTrip == null) {
      return const SizedBox.shrink();
    }

    final tripDays = activeTrip.daysList;
    final staysAsync = ref.watch(activeTripStaysProvider);
    final availableStays = staysAsync.value?.where((s) => s.type != StayType.overnightFlight).toList() ?? [];

    final flightsAsync = ref.watch(activeTripFlightsProvider);
    final availableFlights = flightsAsync.value ?? [];

    final activitiesAsync = ref.watch(activeTripActivitiesProvider);
    final allActivities = activitiesAsync.value ?? [];
    final dayActivities = allActivities
        .where((a) =>
            a.date.year == _selectedDate.year &&
            a.date.month == _selectedDate.month &&
            a.date.day == _selectedDate.day)
        .toList();

    final dayFlights = availableFlights.where((f) {
      final dep = DateTime(
          f.departureTime.year, f.departureTime.month, f.departureTime.day);
      final arr = DateTime(
          f.arrivalTime.year, f.arrivalTime.month, f.arrivalTime.day);
      final effectiveArr = arr.isAfter(dep)
          ? arr
          : (f.spansAcrossDays ? dep.add(const Duration(days: 1)) : dep);

      final cur = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
      return !cur.isBefore(dep) && !cur.isAfter(effectiveArr);
    }).toList();

    Stay? currentSelectedStay;
    if (_selectedStayId != null) {
      currentSelectedStay = availableStays.where((s) => s.id == _selectedStayId).firstOrNull;
    }

    Flight? currentSelectedFlight;
    if (_selectedFlightId != null) {
      currentSelectedFlight = availableFlights.where((f) => f.id == _selectedFlightId).firstOrNull;
    }

    final isLinkedStay =
        _category == ActivityCategory.stay && currentSelectedStay != null;
    final hasLinkedStay = isLinkedStay || _selectedStayId != null;
    final hasLinkedFlight = (_selectedFlightId != null) ||
        (_isFlightTransfer && currentSelectedFlight != null);
    final hideBookingSection = _category == ActivityCategory.stay ||
        hasLinkedStay ||
        hasLinkedFlight;

    // Normalized date check for trip day dropdown
    DateTime matchedDay = tripDays.first;
    for (final d in tripDays) {
      if (d.year == _selectedDate.year && d.month == _selectedDate.month && d.day == _selectedDate.day) {
        matchedDay = d;
        break;
      }
    }

    final isMobile = MediaQuery.sizeOf(context).width < 600;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final effectiveBottomPadding = bottomInset + 16;

    if (_isNotesFullScreen) {
      return SafeArea(
        top: false,
        child: Container(
          height: MediaQuery.sizeOf(context).height * 0.9,
          padding: EdgeInsets.only(
            top: 16,
            left: 20,
            right: 20,
            bottom: effectiveBottomPadding,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppColors.primaryContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.note_alt_outlined, size: 20, color: AppColors.primary),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Notes and Tips',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                _titleController.text.isNotEmpty ? _titleController.text : 'Activity',
                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: const ValueKey('notes_restore_button'),
                        icon: const Icon(Icons.fullscreen_exit_rounded, size: 24),
                        tooltip: 'Restore size',
                        onPressed: () => setState(() => _isNotesFullScreen = false),
                      ),
                      FilledButton.tonal(
                        onPressed: () => setState(() => _isNotesFullScreen = false),
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Expanded(
                child: TextField(
                  key: const ValueKey('activity_notes_fullscreen_textfield'),
                  controller: _notesController,
                  autofocus: true,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  decoration: const InputDecoration(
                    hintText: 'Enter notes, tips, confirmation details, instructions...',
                    border: InputBorder.none,
                    filled: false,
                  ),
                  style: const TextStyle(fontSize: 14, height: 1.5),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.only(
          top: 20,
          left: 20,
          right: 20,
          bottom: effectiveBottomPadding,
        ),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      child: SingleChildScrollView(
        key: const ValueKey('add_activity_sheet_scroll_view'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isEditing ? 'Edit Activity' : 'Add Activity',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (isEditing &&
                          (widget.activityToEdit!.lastModifiedAt != null ||
                              widget.activityToEdit!.lastModifiedSource != null)) ...[
                        const SizedBox(height: 4),
                        ModificationSourceBadge(
                          lastModifiedAt: widget.activityToEdit!.lastModifiedAt,
                          lastModifiedSource: widget.activityToEdit!.lastModifiedSource,
                        ),
                      ],
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isEditing && widget.activityToEdit != null)
                      IconButton(
                        key: const ValueKey('navigate_to_day_planner_button'),
                        icon: const Icon(Icons.open_in_new_rounded, size: 20),
                        tooltip: 'View in Day Planner',
                        onPressed: () {
                          final act = widget.activityToEdit!;
                          final parts = act.startTime.split(':');
                          final h = int.tryParse(parts[0]) ?? 0;
                          final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
                          final startMinute = h * 60 + m;
                          ref.read(focusedTripDateProvider.notifier).setDate(act.date);
                          ref.read(dayPlannerScrollTargetMinuteProvider.notifier).setMinute(startMinute);
                          ref.read(navTabIndexProvider.notifier).setTab(0);
                          Navigator.pop(context);
                        },
                      ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            DetailsDocsTabs(
              showDocs: _showDocs,
              docsCount: _links.length + _attachments.length,
              onChanged: (docs) => setState(() => _showDocs = docs),
            ),
            const SizedBox(height: 14),

            // Kept alive behind the other tab, so nothing typed gets lost.
            Visibility(
              visible: !_showDocs,
              maintainState: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
            // Title
            TextField(
              controller: _titleController,
              autofocus: !isEditing,
              decoration: const InputDecoration(
                labelText: 'Activity Title',
                hintText: 'e.g. Senso-ji Temple Tour or Ramen Lunch',
              ),
            ),
            const SizedBox(height: 16),

            // Section 3.1: Category
            _ActivitySheetCollapsibleSection(
              headerKey: const ValueKey('section_header_category'),
              icon: Icons.category_outlined,
              iconColor: AppColors.primary,
              title: 'Category',
              summary: _getCategorySummary(currentSelectedStay, currentSelectedFlight),
              isExpanded: _expandedSections.contains(1),
              onToggle: () => _toggleSection(1),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isMobile)
                    DropdownButtonFormField<ActivityCategory>(
                      key: ValueKey('activity_category_dropdown_$_category'),
                      initialValue: _category,
                      isExpanded: true,
                      decoration: InputDecoration(
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        filled: true,
                        fillColor: Colors.grey.shade50,
                      ),
                      items: ActivityCategory.values.map((cat) {
                        return DropdownMenuItem<ActivityCategory>(
                          value: cat,
                          child: Text(cat.displayName),
                        );
                      }).toList(),
                      onChanged: (cat) {
                        if (cat != null) {
                          setState(() {
                            _category = cat;
                            if (cat == ActivityCategory.stay &&
                                _selectedStayId == null &&
                                availableStays.isNotEmpty) {
                              _selectedStayId = availableStays.first.id;
                              _applyStayCheckIn(availableStays.first);
                            }
                          });
                        }
                      },
                    )
                  else
                    Wrap(
                      key: const ValueKey('activity_category_chips'),
                      spacing: 8,
                      runSpacing: 8,
                      children: ActivityCategory.values.map((cat) {
                        return ChoiceChip(
                          key: ValueKey('category_chip_${cat.name}'),
                          label: Text(cat.displayName),
                          selected: _category == cat,
                          onSelected: (val) {
                            if (val) {
                              setState(() {
                                _category = cat;
                                if (cat == ActivityCategory.stay &&
                                    _selectedStayId == null &&
                                    availableStays.isNotEmpty) {
                                  _selectedStayId = availableStays.first.id;
                                  _applyStayCheckIn(availableStays.first);
                                }
                              });
                            }
                          },
                        );
                      }).toList(),
                    ),
                  if (_category == ActivityCategory.dining) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Meal Type Tag',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          avatar: const Icon(Icons.breakfast_dining_rounded, size: 16),
                          label: const Text('Breakfast'),
                          selected: _mealType == 'breakfast',
                          selectedColor: const Color(0xFFFEF3C7),
                          onSelected: (val) {
                            setState(() {
                              _mealType = val ? 'breakfast' : null;
                            });
                          },
                        ),
                        ChoiceChip(
                          avatar: const Icon(Icons.restaurant_rounded, size: 16),
                          label: const Text('Lunch'),
                          selected: _mealType == 'lunch',
                          selectedColor: const Color(0xFFDCFCE7),
                          onSelected: (val) {
                            setState(() {
                              _mealType = val ? 'lunch' : null;
                            });
                          },
                        ),
                        ChoiceChip(
                          avatar: const Icon(Icons.dinner_dining_rounded, size: 16),
                          label: const Text('Dinner'),
                          selected: _mealType == 'dinner',
                          selectedColor: const Color(0xFFF3E8FF),
                          onSelected: (val) {
                            setState(() {
                              _mealType = val ? 'dinner' : null;
                            });
                          },
                        ),
                        if (_mealType != null)
                          ActionChip(
                            avatar: const Icon(Icons.close_rounded, size: 14),
                            label: const Text('Clear', style: TextStyle(fontSize: 12)),
                            onPressed: () {
                              setState(() {
                                _mealType = null;
                              });
                            },
                          ),
                      ],
                    ),
                  ],
                  if (_category == ActivityCategory.stay) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.stayContainer.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.stay.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.hotel_rounded, size: 18, color: AppColors.stay),
                              const SizedBox(width: 8),
                              const Text(
                                'Link to Hotel / Stay',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.stay,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (availableStays.isEmpty)
                            const Text(
                              'No stays created yet. You can still enter hotel details below.',
                              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            )
                          else ...[
                            DropdownButtonFormField<String?>(
                              key: ValueKey(_selectedStayId),
                              initialValue: _selectedStayId,
                              decoration: const InputDecoration(
                                labelText: 'Select Stay',
                                contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                filled: true,
                                fillColor: Colors.white,
                              ),
                              items: [
                                const DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text('None (Unlinked)', style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
                                ),
                                ...availableStays.map((s) {
                                  return DropdownMenuItem<String?>(
                                    value: s.id,
                                    child: Text(
                                      '${s.name} (${DateFormatters.shortDate.format(s.checkInDate)} - ${DateFormatters.shortDate.format(s.checkOutDate)})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  );
                                }),
                              ],
                              onChanged: (stayId) {
                                setState(() {
                                  _selectedStayId = stayId;
                                  if (stayId != null) {
                                    final stay = availableStays.firstWhere((s) => s.id == stayId);
                                    _applyStayCheckIn(stay);
                                  }
                                });
                              },
                            ),
                            const SizedBox(height: 10),
                            if (currentSelectedStay != null) ...[
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _applyStayCheckIn(currentSelectedStay!),
                                      icon: const Icon(Icons.login_rounded, size: 14),
                                      label: const Text('Quick: Check-in', style: TextStyle(fontSize: 12)),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(vertical: 6),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _applyStayCheckOut(currentSelectedStay!),
                                      icon: const Icon(Icons.logout_rounded, size: 14),
                                      label: const Text('Quick: Check-out', style: TextStyle(fontSize: 12)),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(vertical: 6),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.grey.shade200),
                                ),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () {
                                    Navigator.pop(context);
                                    showModalBottomSheet(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (ctx) => AddStaySheet(stayToEdit: currentSelectedStay),
                                    );
                                  },
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    currentSelectedStay.name,
                                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                                  ),
                                                ),
                                                const Text(
                                                  'View Stay',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: AppColors.stay,
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                const Icon(Icons.arrow_forward_ios_rounded, size: 10, color: AppColors.stay),
                                              ],
                                            ),
                                            if (currentSelectedStay.address != null) ...[
                                              const SizedBox(height: 2),
                                              Text(
                                                currentSelectedStay.address!,
                                                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                              ),
                                            ],
                                            const SizedBox(height: 4),
                                            Row(
                                              children: [
                                                Text(
                                                  'Check-in: ${DateFormatters.shortDate.format(currentSelectedStay.checkInDate)} at ${currentSelectedStay.checkInTime ?? "15:00"}',
                                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  '•  Out: ${DateFormatters.shortDate.format(currentSelectedStay.checkOutDate)} at ${currentSelectedStay.checkOutTime ?? "11:00"}',
                                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (_category == ActivityCategory.transport) ...[
                    const SizedBox(height: 12),
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      decoration: BoxDecoration(
                        color: _isFlightTransfer
                            ? AppColors.transportContainer.withValues(alpha: 0.3)
                            : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _isFlightTransfer
                              ? AppColors.transport.withValues(alpha: 0.4)
                              : Colors.grey.shade200,
                        ),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text(
                            'Flight Transfer',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          subtitle: const Text(
                            'Link this ground transport to an airline flight',
                            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                          ),
                          secondary: Icon(
                            Icons.flight_takeoff_rounded,
                            color: _isFlightTransfer ? AppColors.transport : AppColors.textMuted,
                            size: 20,
                          ),
                          value: _isFlightTransfer,
                          onChanged: (val) {
                            setState(() {
                              _isFlightTransfer = val;
                              if (!val) {
                                _selectedFlightId = null;
                                _transportDirection = null;
                              }
                            });
                          },
                        ),
                      ),
                    ),
                    if (_isFlightTransfer) ...[
                      if (availableFlights.isEmpty)
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.amber.shade200),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.info_outline, size: 16, color: Color(0xFFD97706)),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'No flights exist in this trip yet. Add a flight booking first to link it.',
                                  style: TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.transportContainer.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.transport.withValues(alpha: 0.4)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.flight_takeoff_rounded, size: 16, color: AppColors.transport),
                                  SizedBox(width: 6),
                                  Text(
                                    'Link to Flight (Airport Ground Transfer)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.transport,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String?>(
                                key: ValueKey(_selectedFlightId),
                                initialValue: _selectedFlightId,
                                decoration: const InputDecoration(
                                  labelText: 'Select Flight',
                                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  filled: true,
                                  fillColor: Colors.white,
                                ),
                                items: [
                                  const DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text('None (Unlinked)', style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
                                  ),
                                  ...availableFlights.map((f) {
                                    return DropdownMenuItem<String?>(
                                      value: f.id,
                                      child: Text(
                                        '${f.flightNumber} (${f.airline}) • ${f.departureAirport.split(' ').first} -> ${f.arrivalAirport.split(' ').first}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    );
                                  }),
                                ],
                                onChanged: (flightId) {
                                  setState(() {
                                    _selectedFlightId = flightId;
                                    if (flightId != null) {
                                      final f = availableFlights.firstWhere((x) => x.id == flightId);
                                      _transportDirection = 'to_airport';
                                      _applyFlightDepartureTransfer(f);
                                    } else {
                                      _transportDirection = null;
                                    }
                                  });
                                },
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: currentSelectedFlight == null
                                          ? null
                                          : () {
                                              setState(() {
                                                _transportDirection = 'to_airport';
                                                _applyFlightDepartureTransfer(currentSelectedFlight!);
                                              });
                                            },
                                      icon: const Icon(Icons.flight_takeoff_rounded, size: 14),
                                      label: const Text('To Airport', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor: _transportDirection == 'to_airport'
                                            ? AppColors.primary
                                            : (currentSelectedFlight == null ? Colors.grey.shade100 : Colors.white),
                                        foregroundColor: _transportDirection == 'to_airport'
                                            ? Colors.white
                                            : (_selectedFlightId != null ? AppColors.textPrimary : AppColors.textMuted),
                                        side: BorderSide(
                                          color: _transportDirection == 'to_airport'
                                              ? AppColors.primary
                                              : Colors.grey.shade300,
                                        ),
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: currentSelectedFlight == null
                                          ? null
                                          : () {
                                              setState(() {
                                                _transportDirection = 'from_airport';
                                                _applyFlightArrivalTransfer(currentSelectedFlight!);
                                              });
                                            },
                                      icon: const Icon(Icons.flight_land_rounded, size: 14),
                                      label: const Text('From Airport', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                      style: OutlinedButton.styleFrom(
                                        backgroundColor: _transportDirection == 'from_airport'
                                            ? AppColors.primary
                                            : (currentSelectedFlight == null ? Colors.grey.shade100 : Colors.white),
                                        foregroundColor: _transportDirection == 'from_airport'
                                            ? Colors.white
                                            : (_selectedFlightId != null ? AppColors.textPrimary : AppColors.textMuted),
                                        side: BorderSide(
                                          color: _transportDirection == 'from_airport'
                                              ? AppColors.primary
                                              : Colors.grey.shade300,
                                        ),
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (currentSelectedFlight == null) ...[
                                const SizedBox(height: 4),
                                const Text(
                                  'Select a flight above to enable airport transfer tagging',
                                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                                ),
                              ],
                              if (currentSelectedFlight != null) ...[
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.grey.shade200),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () {
                                      Navigator.pop(context);
                                      showModalBottomSheet(
                                        context: context,
                                        isScrollControlled: true,
                                        backgroundColor: Colors.transparent,
                                        builder: (ctx) => AddFlightSheet(flightToEdit: currentSelectedFlight),
                                      );
                                    },
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '${currentSelectedFlight.flightNumber} (${currentSelectedFlight.airline})',
                                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                                    ),
                                                  ),
                                                  const Text(
                                                    'View Flight',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w700,
                                                      color: AppColors.flight,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  const Icon(Icons.arrow_forward_ios_rounded, size: 10, color: AppColors.flight),
                                                ],
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${currentSelectedFlight.departureAirport} → ${currentSelectedFlight.arrivalAirport}',
                                                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Departs: ${DateFormatters.shortDate.format(currentSelectedFlight.departureTime)} ${DateFormatters.time12.format(currentSelectedFlight.departureTime)}',
                                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ],
                ],
              ),
            ),

            // Section 3.2: Date and Time
            _ActivitySheetCollapsibleSection(
              headerKey: const ValueKey('section_header_date_time'),
              icon: Icons.calendar_today_rounded,
              iconColor: AppColors.primary,
              title: 'Date and Time',
              summary: _getDateTimeSummary(matchedDay, tripDays),
              isExpanded: _expandedSections.contains(2),
              onToggle: () => _toggleSection(2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Day in Itinerary',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<DateTime>(
                    key: ValueKey(matchedDay),
                    initialValue: matchedDay,
                    decoration: const InputDecoration(
                      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                    items: tripDays.map((d) {
                      final dayIdx = tripDays.indexOf(d) + 1;
                      return DropdownMenuItem(
                        value: d,
                        child: Text('Day $dayIdx: ${DateFormatters.dayHeader.format(d)}'),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedDate = val);
                    },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Start Time',
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: _startTime,
                                );
                                if (picked != null) {
                                  setState(() => _startTime = picked);
                                }
                              },
                              icon: const Icon(Icons.access_time_rounded, size: 16),
                              label: Text(_formatTimeOfDay(_startTime)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'End Time (Optional)',
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final picked = await showTimePicker(
                                  context: context,
                                  initialTime: _endTime ??
                                      TimeOfDay(
                                          hour: (_startTime.hour + 2) % 24,
                                          minute: _startTime.minute),
                                );
                                if (picked != null) {
                                  setState(() => _endTime = picked);
                                }
                              },
                              icon: const Icon(Icons.access_time_rounded, size: 16),
                              label: Text(
                                _endTime != null
                                    ? _formatTimeOfDay(_endTime!)
                                    : 'None',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Section 3.3: Locations
            _ActivitySheetCollapsibleSection(
              headerKey: const ValueKey('section_header_locations'),
              icon: Icons.location_on_outlined,
              iconColor: AppColors.primary,
              title: 'Locations',
              summary: _getLocationSummary(),
              isExpanded: _expandedSections.contains(3),
              onToggle: () => _toggleSection(3),
              child: _category == ActivityCategory.transport
                  ? _buildTransportLocationSection(
                      availableStays,
                      dayActivities,
                      _isFlightTransfer ? currentSelectedFlight : null,
                      dayFlights,
                    )
                  : (!isLinkedStay
                      ? _buildStandardLocationSection(
                          currentSelectedStay,
                          availableStays,
                          dayActivities,
                          dayFlights,
                        )
                      : Builder(
                          builder: (context) {
                            final hotelAddress =
                                currentSelectedStay?.address ?? currentSelectedStay?.name ?? '';
                            if (_locationController.text != hotelAddress) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) _locationController.text = hotelAddress;
                              });
                            }
                            return Text(
                              'Hotel Location: $hotelAddress',
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            );
                          },
                        )),
            ),

            // Section 3.4: Booking Status
            _ActivitySheetCollapsibleSection(
              headerKey: const ValueKey('section_header_booking_status'),
              icon: Icons.confirmation_number_outlined,
              iconColor: AppColors.primary,
              title: 'Booking Status',
              summary: _getBookingSummary(hideBookingSection),
              isExpanded: _expandedSections.contains(4),
              onToggle: () => _toggleSection(4),
              child: hideBookingSection
                  ? Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Booking details are managed by the linked ${_category == ActivityCategory.stay ? "Stay" : "Flight"}.',
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SegmentedButton<BookingStatus>(
                          segments: const [
                            ButtonSegment(
                                value: BookingStatus.planned, label: Text('Planned')),
                            ButtonSegment(
                                value: BookingStatus.booked, label: Text('Booked')),
                            ButtonSegment(
                                value: BookingStatus.ticketed, label: Text('Ticketed')),
                          ],
                          selected: {_bookingStatus},
                          onSelectionChanged: (set) {
                            setState(() => _bookingStatus = set.first);
                          },
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _confirmationController,
                          decoration: const InputDecoration(
                            labelText: 'Confirmation / Booking Reference',
                            hintText: 'e.g. RES-99812',
                            prefixIcon:
                                Icon(Icons.confirmation_number_outlined, size: 18),
                          ),
                        ),
                      ],
                    ),
            ),

            // Section 3.5: Notes and Tips
            _ActivitySheetCollapsibleSection(
              headerKey: const ValueKey('section_header_notes'),
              icon: Icons.note_alt_outlined,
              iconColor: AppColors.primary,
              title: 'Notes and Tips',
              summary: _getNotesSummary(),
              isExpanded: _expandedSections.contains(5),
              onToggle: () => _toggleSection(5),
              trailing: IconButton(
                key: const ValueKey('notes_fullscreen_toggle'),
                icon: const Icon(Icons.fullscreen_rounded, size: 20),
                tooltip: 'Expand to full screen',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                onPressed: () => setState(() => _isNotesFullScreen = true),
              ),
              child: TextField(
                key: const ValueKey('activity_notes_textfield'),
                controller: _notesController,
                minLines: 3,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'Notes & Tips',
                  hintText: 'e.g. Bring comfortable shoes, camera allowed',
                  prefixIcon: Icon(Icons.note_alt_outlined, size: 18),
                  alignLabelWithHint: true,
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Pay-as-you-go Group Sharing & Shareable Personal Details
            GroupItemControlsSection(
              itemType: GroupItemType.activity,
              isEditingExisting: isEditing,
              isGroupItem: widget.activityToEdit?.isGroupItem ?? false,
              groupId: widget.activityToEdit?.groupId ?? activeTrip.groupId,
              ownerTripId: widget.activityToEdit?.ownerTripId,
              ownerPartyName: widget.activityToEdit?.ownerPartyName,
              participantTripIds: widget.activityToEdit?.participantTripIds,
              excludedTripIds: widget.activityToEdit?.excludedTripIds ?? const [],
              isVisibleToGroup: _isVisibleToGroup,
              onVisibilityChanged: (val) =>
                  setState(() => _isVisibleToGroup = val),
              onUpgradeToGroup: (isEditing && activeTrip.isInGroup)
                  ? (participantIds) async {
                      await repo.upgradeActivityToGroup(
                        groupId: activeTrip.groupId!,
                        activity: widget.activityToEdit!,
                        ownerPartyName: activeTrip.groupPartyName ?? 'You',
                        participantTripIds: participantIds,
                      );
                      if (context.mounted) Navigator.pop(context);
                    }
                  : null,
              onDowngradeFromGroup: (isEditing &&
                      (widget.activityToEdit?.isGroupItem ?? false) &&
                      widget.activityToEdit?.groupId != null)
                  ? () async {
                      await repo.downgradeGroupActivity(
                        groupId: widget.activityToEdit!.groupId!,
                        groupActivity: widget.activityToEdit!,
                        targetTripId: activeTrip.id,
                      );
                      if (context.mounted) Navigator.pop(context);
                    }
                  : null,
              onTransferOwnership: (isEditing &&
                      (widget.activityToEdit?.isGroupItem ?? false) &&
                      widget.activityToEdit?.groupId != null)
                  ? (newOwner) async {
                      await repo.transferGroupItemOwnership(
                        groupId: widget.activityToEdit!.groupId!,
                        itemType: GroupItemType.activity,
                        itemId: widget.activityToEdit!.id,
                        newOwnerTripId: newOwner.tripId,
                        newOwnerPartyName: newOwner.displayName,
                      );
                      if (context.mounted) Navigator.pop(context);
                    }
                  : null,
              onUpdateParticipants: (isEditing &&
                      (widget.activityToEdit?.isGroupItem ?? false))
                  ? (participantIds) async {
                      await repo.updateGroupActivity(
                        widget.activityToEdit!.copyWith(
                          participantTripIds: participantIds,
                          clearParticipantTripIds: participantIds == null,
                        ),
                      );
                      if (context.mounted) Navigator.pop(context);
                    }
                  : null,
              onToggleParticipation: (isEditing &&
                      (widget.activityToEdit?.isGroupItem ?? false) &&
                      widget.activityToEdit?.groupId != null)
                  ? (participating) async {
                      await repo.setGroupItemParticipation(
                        groupId: widget.activityToEdit!.groupId!,
                        itemType: GroupItemType.activity,
                        itemId: widget.activityToEdit!.id,
                        partyTripId: activeTrip.id,
                        isParticipating: participating,
                      );
                      if (context.mounted) Navigator.pop(context);
                    }
                  : null,
            ),
            if (isEditing &&
                (widget.activityToEdit?.isGroupItem ?? false) &&
                widget.activityToEdit?.groupId != null) ...[
              GroupPartyDetailsSection(
                groupId: widget.activityToEdit!.groupId!,
                itemType: GroupItemType.activity,
                itemId: widget.activityToEdit!.id,
              ),
              const SizedBox(height: 12),
            ],

                ],
              ),
            ),
            if (_showDocs)
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 260),
                child: NotesAndAttachmentsSection(
                  notesController: _notesController,
                  showNotes: false,
                  links: _links,
                  attachments: _attachments,
                  attachmentMeta: _attachmentMeta,
                  defaultCategory: AttachmentCategory.ticket,
                  tripId: activeTrip.id,
                  canUpload: ref.watch(canEditActiveTripProvider) &&
                      (widget.activityToEdit?.isGroupItem != true ||
                          widget.activityToEdit!.ownerTripId == activeTrip.id),
                  onSaveAttachment: _attachmentSaver(),
                  onLinksChanged: (updated) => setState(() => _links = updated),
                  onAttachmentsChanged: (updated) =>
                      setState(() => _attachments = updated),
                  onAttachmentMetaChanged: (updated) =>
                      setState(() => _attachmentMeta = updated),
                ),
              ),
            const SizedBox(height: 12),

            // Action Buttons (hidden when viewing a read-only peer or non-owned Group Item)
            if (!isEditing ||
                ((widget.activityToEdit!.isGroupItem
                        ? widget.activityToEdit!.ownerTripId == activeTrip.id
                        : widget.activityToEdit!.tripId == activeTrip.id)))
            Row(
              children: [
                if (isEditing) ...[
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    tooltip: 'Delete Activity',
                    onPressed: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Delete Activity'),
                          content: Text(
                              'Are you sure you want to permanently delete "${widget.activityToEdit!.title}"?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancel'),
                            ),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red),
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Delete',
                                  style: TextStyle(color: Colors.white)),
                            ),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        final actId = widget.activityToEdit!.id;
                        if (widget.activityToEdit!.isGroupItem &&
                            widget.activityToEdit!.groupId != null) {
                          await repo.deleteGroupActivity(
                            widget.activityToEdit!.groupId!,
                            actId,
                          );
                        } else {
                          final stays = ref.read(activeTripStaysProvider).value ?? [];
                          for (final s in stays) {
                            if (s.linkedActivityIds.contains(actId)) {
                              await repo.updateStay(s.copyWith(
                                linkedActivityIds: s.linkedActivityIds.where((id) => id != actId).toList(),
                              ));
                            }
                          }
                          final flights = ref.read(activeTripFlightsProvider).value ?? [];
                          for (final f in flights) {
                            if (f.linkedActivityIds.contains(actId)) {
                              await repo.updateFlight(f.copyWith(
                                linkedActivityIds: f.linkedActivityIds.where((id) => id != actId).toList(),
                              ));
                            }
                          }
                          await repo.deleteActivity(activeTrip.id, actId);
                        }
                        if (context.mounted) Navigator.pop(context);
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isSaving ? null : () async {
                      final title = _titleController.text.trim();
                      if (title.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please enter an activity title.')),
                        );
                        return;
                      }

                      final fromLoc = _fromLocationController.text.trim();
                      final toLoc = _toLocationController.text.trim();
                      final List<String> locations;
                      final String? compositeLocation;

                      if (_category == ActivityCategory.transport) {
                        locations = [];
                        if (fromLoc.isNotEmpty && toLoc.isNotEmpty) {
                          compositeLocation = '$fromLoc → $toLoc';
                        } else if (toLoc.isNotEmpty) {
                          compositeLocation = toLoc;
                        } else if (fromLoc.isNotEmpty) {
                          compositeLocation = fromLoc;
                        } else {
                          compositeLocation = null;
                        }
                      } else if (_category == ActivityCategory.attraction ||
                          _category == ActivityCategory.custom) {
                        locations = _locationControllers
                            .map((c) => c.text.trim())
                            .where((l) => l.isNotEmpty)
                            .toList();
                        compositeLocation =
                            locations.isNotEmpty ? locations.first : null;
                      } else {
                        final singleLoc = _locationController.text.trim();
                        locations = singleLoc.isNotEmpty ? [singleLoc] : [];
                        compositeLocation =
                            singleLoc.isNotEmpty ? singleLoc : null;
                      }

                      final activity = Activity(
                        id: widget.activityToEdit?.id ??
                            'act_${DateTime.now().millisecondsSinceEpoch}',
                        tripId: activeTrip.id,
                        date: _selectedDate,
                        startTime: _formatTimeOfDay(_startTime),
                        endTime: _endTime != null
                            ? _formatTimeOfDay(_endTime!)
                            : null,
                        title: title,
                        category: _category,
                        locations: locations,
                        location: compositeLocation,
                        fromLocation: _category == ActivityCategory.transport &&
                                fromLoc.isNotEmpty
                            ? fromLoc
                            : null,
                        toLocation: _category == ActivityCategory.transport &&
                                toLoc.isNotEmpty
                            ? toLoc
                            : null,
                        transportDirection:
                            _category == ActivityCategory.transport &&
                                    _isFlightTransfer &&
                                    _selectedFlightId != null
                                ? _transportDirection
                                : null,
                        fromStayId: _category == ActivityCategory.transport
                            ? _fromStayId
                            : null,
                        toStayId: _category == ActivityCategory.transport
                            ? _toStayId
                            : null,
                        bookingStatus: _bookingStatus,
                        confirmationRef:
                            _confirmationController.text.trim().isEmpty
                                ? null
                                : _confirmationController.text.trim(),
                        notes: _notesController.text.trim().isEmpty
                            ? null
                            : _notesController.text.trim(),
                        links: _links,
                        attachments: _attachments,
                        attachmentMeta: _attachmentMeta.keepFor(_attachments),
                        stayId: _category == ActivityCategory.stay
                            ? _selectedStayId
                            : null,
                        flightId: _category == ActivityCategory.transport &&
                                _isFlightTransfer
                            ? _selectedFlightId
                            : null,
                        mealType: _mealType,
                        isVisibleToGroup: _isVisibleToGroup,
                        groupId: widget.activityToEdit?.groupId,
                        ownerTripId: widget.activityToEdit?.ownerTripId,
                        ownerPartyName: widget.activityToEdit?.ownerPartyName,
                        participantTripIds:
                            widget.activityToEdit?.participantTripIds,
                        excludedTripIds:
                            widget.activityToEdit?.excludedTripIds ?? const [],
                        promotedAt: widget.activityToEdit?.promotedAt,
                      );

                      // Pre-evaluate candidate city in-memory before database writes
                      List<String>? newDayLocationsToAdd;
                      final candidateLocation =
                          _category == ActivityCategory.transport
                              ? (toLoc.isNotEmpty ? toLoc : fromLoc)
                              : (locations.isNotEmpty
                                  ? locations.first
                                  : _locationController.text.trim());

                      if (candidateLocation.isNotEmpty) {
                        final stays = availableStays;
                        final flights = availableFlights;
                        final defaultCountry =
                            LocationInferenceHelper.inferTargetCountryForDay(
                          date: _selectedDate,
                          flights: flights,
                          activities: [],
                          tripDestination: activeTrip.destination,
                        );
                        final candidateCity =
                            LocationInferenceHelper.extractCityCandidate(
                          candidateLocation,
                          defaultCountry: defaultCountry,
                          trip: activeTrip,
                          stays: stays,
                          flights: flights,
                        );

                        if (candidateCity != null &&
                            candidateCity.trim().isNotEmpty) {
                          final dateKey = Trip.dateToKey(_selectedDate);
                          final existingLocations =
                              activeTrip.dayLocations[dateKey] ?? [];
                          final candLower =
                              candidateCity.trim().toLowerCase();

                          final alreadyPresent = existingLocations.any((loc) =>
                              loc.trim().toLowerCase() == candLower ||
                              loc.trim().toLowerCase().contains(candLower) ||
                              candLower.contains(loc.trim().toLowerCase()));

                          final isDefaultCountry = candLower ==
                              defaultCountry.trim().toLowerCase();

                          final activeStaysForDate = stays.where((s) {
                            final start = DateTime(s.checkInDate.year,
                                s.checkInDate.month, s.checkInDate.day);
                            final end = DateTime(s.checkOutDate.year,
                                s.checkOutDate.month, s.checkOutDate.day);
                            final curr = DateTime(_selectedDate.year,
                                _selectedDate.month, _selectedDate.day);
                            return !curr.isBefore(start) &&
                                !curr.isAfter(end);
                          }).toList();
                          final inStayCity = activeStaysForDate.any((s) {
                            final c = CityColorHelper.extractCityForStay(s)
                                ?.trim()
                                .toLowerCase();
                            return c != null &&
                                c.isNotEmpty &&
                                (c == candLower ||
                                    c.contains(candLower) ||
                                    candLower.contains(c));
                          });

                          final inFlightCity = flights.where((f) {
                            final dep = f.departureTime;
                            final arr = f.arrivalTime;
                            return (dep.year == _selectedDate.year &&
                                    dep.month == _selectedDate.month &&
                                    dep.day == _selectedDate.day) ||
                                (arr.year == _selectedDate.year &&
                                    arr.month == _selectedDate.month &&
                                    arr.day == _selectedDate.day);
                          }).any((f) {
                            final depC = LocationInferenceHelper
                                    .extractCityFromAirportString(
                                        f.departureAirport)
                                .trim()
                                .toLowerCase();
                            final arrC = LocationInferenceHelper
                                    .extractCityFromAirportString(
                                        f.arrivalAirport)
                                .trim()
                                .toLowerCase();
                            return (depC.isNotEmpty &&
                                    (depC.contains(candLower) ||
                                        candLower.contains(depC))) ||
                                (arrC.isNotEmpty &&
                                    (arrC.contains(candLower) ||
                                        candLower.contains(arrC)));
                          });

                          final inTripDest = existingLocations.isEmpty &&
                              activeStaysForDate.isEmpty &&
                              activeTrip.destination
                                  .trim()
                                  .toLowerCase()
                                  .contains(candLower);

                          if (!alreadyPresent &&
                              !isDefaultCountry &&
                              !inStayCity &&
                              !inFlightCity &&
                              !inTripDest) {
                            final dayIndex = activeTrip.daysList.indexWhere(
                                (d) =>
                                    d.year == _selectedDate.year &&
                                    d.month == _selectedDate.month &&
                                    d.day == _selectedDate.day);
                            final dayNumber =
                                dayIndex >= 0 ? dayIndex + 1 : 1;

                            if (context.mounted) {
                              final shouldAdd = await showDialog<bool>(
                                context: context,
                                builder: (dialogCtx) => AlertDialog(
                                  shape: RoundedRectangleBorder(
                                      borderRadius:
                                          BorderRadius.circular(16)),
                                  title: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: AppColors.primaryContainer,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: const Icon(
                                            Icons.add_location_alt_rounded,
                                            color: AppColors.primary,
                                            size: 20),
                                      ),
                                      const SizedBox(width: 10),
                                      const Expanded(
                                        child: Text(
                                          'Add to Day Locations?',
                                          style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ],
                                  ),
                                  content: Text(
                                    'This activity takes place in "$candidateCity", which is not currently listed in Day $dayNumber\'s locations.\n\nWould you like to add "$candidateCity" to today\'s places?',
                                    style: const TextStyle(
                                        fontSize: 13, height: 1.4),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(dialogCtx).pop(false),
                                      child: const Text('No, Thanks'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.of(dialogCtx).pop(true),
                                      child: const Text('Add Location'),
                                    ),
                                  ],
                                ),
                              );

                              if (shouldAdd == true) {
                                final currentClean = existingLocations
                                    .where((l) =>
                                        l.trim().toLowerCase() !=
                                        defaultCountry.trim().toLowerCase())
                                    .toList();
                                newDayLocationsToAdd = {
                                  ...currentClean,
                                  candidateCity
                                }.toList();
                              }
                            }
                          }
                        }
                      }

                      setState(() => _isSaving = true);
                      try {
                        final writes = <Future<void>>[];

                        if (isEditing && activity.isGroupItem) {
                          writes.add(repo.updateGroupActivity(activity));
                        } else if (isEditing) {
                          writes.add(repo.updateActivity(activity));
                        } else {
                          writes.add(repo.addActivity(activity));
                        }

                        // Manage reciprocal link on Flight side
                        final targetFlightId =
                            _category == ActivityCategory.transport &&
                                    _isFlightTransfer
                                ? _selectedFlightId
                                : null;
                        final prevFlightId =
                            widget.activityToEdit?.flightId;

                        if (targetFlightId != null) {
                          final flt = availableFlights
                              .where((f) => f.id == targetFlightId)
                              .firstOrNull;
                          if (flt != null &&
                              !flt.linkedActivityIds.contains(activity.id)) {
                            writes.add(repo.updateFlight(flt.copyWith(
                              linkedActivityIds: [
                                ...flt.linkedActivityIds,
                                activity.id
                              ],
                            )));
                          }
                        }

                        if (prevFlightId != null &&
                            prevFlightId != targetFlightId) {
                          final oldFlt = availableFlights
                              .where((f) => f.id == prevFlightId)
                              .firstOrNull;
                          if (oldFlt != null &&
                              oldFlt.linkedActivityIds.contains(activity.id)) {
                            writes.add(repo.updateFlight(oldFlt.copyWith(
                              linkedActivityIds: oldFlt.linkedActivityIds
                                  .where((id) => id != activity.id)
                                  .toList(),
                            )));
                          }
                        }

                        // Manage reciprocal link on Stay side
                        final targetStayId =
                            _category == ActivityCategory.stay
                                ? _selectedStayId
                                : null;
                        final prevStayId = widget.activityToEdit?.stayId;

                        if (targetStayId != null) {
                          final sty = availableStays
                              .where((s) => s.id == targetStayId)
                              .firstOrNull;
                          if (sty != null &&
                              !sty.linkedActivityIds.contains(activity.id)) {
                            writes.add(repo.updateStay(sty.copyWith(
                              linkedActivityIds: [
                                ...sty.linkedActivityIds,
                                activity.id
                              ],
                            )));
                          }
                        }

                        if (prevStayId != null &&
                            prevStayId != targetStayId) {
                          final oldSty = availableStays
                              .where((s) => s.id == prevStayId)
                              .firstOrNull;
                          if (oldSty != null &&
                              oldSty.linkedActivityIds.contains(activity.id)) {
                            writes.add(repo.updateStay(oldSty.copyWith(
                              linkedActivityIds: oldSty.linkedActivityIds
                                  .where((id) => id != activity.id)
                                  .toList(),
                            )));
                          }
                        }

                        if (newDayLocationsToAdd != null) {
                          writes.add(repo.updateDayLocations(
                              activeTrip.id,
                              _selectedDate,
                              newDayLocationsToAdd));
                        }

                        await Future.wait(writes);

                        if (context.mounted) Navigator.pop(context);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Failed to save activity: $e'),
                              backgroundColor: Colors.red.shade700,
                            ),
                          );
                        }
                      } finally {
                        if (mounted) {
                          setState(() => _isSaving = false);
                        }
                      }
                    },
                    child: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Text(isEditing ? 'Save Changes' : 'Add to Day'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }

  String _getResolvedFromLocation(
    List<Stay> availableStays,
    Flight? currentSelectedFlight,
  ) {
    if (_fromStayId != null) {
      final stay = availableStays.where((s) => s.id == _fromStayId).firstOrNull;
      if (stay != null) {
        return (stay.address != null && stay.address!.isNotEmpty)
            ? stay.address!
            : stay.name;
      }
    }
    if (_transportDirection == 'from_airport' && currentSelectedFlight != null) {
      return currentSelectedFlight.arrivalAirport;
    }
    return _fromLocationController.text.trim();
  }

  String _getResolvedToLocation(
    List<Stay> availableStays,
    Flight? currentSelectedFlight,
  ) {
    if (_toStayId != null) {
      final stay = availableStays.where((s) => s.id == _toStayId).firstOrNull;
      if (stay != null) {
        return (stay.address != null && stay.address!.isNotEmpty)
            ? stay.address!
            : stay.name;
      }
    }
    if (_transportDirection == 'to_airport' && currentSelectedFlight != null) {
      return currentSelectedFlight.departureAirport;
    }
    return _toLocationController.text.trim();
  }

  Widget _buildTransportLocationSection(
    List<Stay> availableStays,
    List<Activity> dayActivities,
    Flight? currentSelectedFlight,
    List<Flight> dayFlights,
  ) {
    final fromAddress =
        _getResolvedFromLocation(availableStays, currentSelectedFlight);
    final toAddress =
        _getResolvedToLocation(availableStays, currentSelectedFlight);
    final hasBothAddresses =
        fromAddress.isNotEmpty && toAddress.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Transport Route Locations',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            OutlinedButton.icon(
              key: const ValueKey('transport_get_directions_button'),
              icon: const Icon(Icons.directions_rounded,
                  size: 14, color: AppColors.primary),
              label: const Text('Directions in Maps',
                  style: TextStyle(fontSize: 11)),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                side: BorderSide(
                  color: hasBothAddresses
                      ? AppColors.primary
                      : Colors.grey.shade300,
                ),
              ),
              onPressed: () {
                if (!hasBothAddresses) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                          'Please specify both From and To locations to view directions.'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                  return;
                }
                final homeLoc = ref.read(userHomeLocationProvider);
                final resolvedOrigin =
                    HomeLocationHelper.resolveLocationForDirections(
                        fromAddress, homeLoc);
                final resolvedDest =
                    HomeLocationHelper.resolveLocationForDirections(
                        toAddress, homeLoc);
                MapLauncherHelper.openDirections(
                  origin: resolvedOrigin,
                  destination: resolvedDest,
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        _buildFromLocationField(availableStays, dayActivities, currentSelectedFlight, dayFlights),
        const SizedBox(height: 10),
        _buildToLocationField(availableStays, dayActivities, currentSelectedFlight, dayFlights),
      ],
    );
  }

  Widget _buildFromLocationField(
    List<Stay> availableStays,
    List<Activity> dayActivities,
    Flight? currentSelectedFlight,
    List<Flight> dayFlights,
  ) {
    // 1. If a stay is selected as "From" location
    if (_fromStayId != null) {
      final stay = availableStays.where((s) => s.id == _fromStayId).firstOrNull;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.stayContainer.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.stay.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.hotel_rounded, size: 18, color: AppColors.stay),
              tooltip: 'Open in Map',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              onPressed: () => MapLauncherHelper.openAddress(
                  stay?.address ?? stay?.name ?? ''),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'FROM: ',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.stay),
                      ),
                      Expanded(
                        child: Text(
                          stay?.name ?? 'Hotel / Stay',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (stay?.address != null && stay!.address!.isNotEmpty)
                    Text(
                      stay.address!,
                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _fromStayId = null;
                  _fromLocationController.clear();
                });
              },
              child: const Text('Change', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      );
    }

    // 2. If transport direction is "From Airport" with a linked flight
    if (_transportDirection == 'from_airport' && currentSelectedFlight != null) {
      return TextFormField(
        controller: _fromLocationController,
        readOnly: true,
        decoration: InputDecoration(
          labelText: 'From (Arrival Airport)',
          prefixIcon: const Icon(Icons.flight_land_rounded, size: 18, color: AppColors.transport),
          helperText: 'Read-only: set automatically to arrival airport of linked flight',
          filled: true,
          fillColor: Colors.grey.shade50,
        ),
      );
    }

    // 3. User can enter location or pick from selection dialog (Stays, Day Activities, or Home)
    return TextField(
      controller: _fromLocationController,
      decoration: InputDecoration(
        labelText: 'From (Location / Address)',
        hintText: 'e.g. Hotel, Home, or City Center',
        prefixIcon: IconButton(
          icon: const Icon(Icons.location_on_outlined, size: 18),
          tooltip: 'Open in Map',
          onPressed: () =>
              MapLauncherHelper.openAddress(_fromLocationController.text),
        ),
        suffixIcon: IconButton(
          key: const ValueKey('transport_from_location_picker_button'),
          icon: const Icon(Icons.more_horiz_rounded,
              size: 20, color: AppColors.primary),
          tooltip: 'Select Location from Stays, Activities, Airports, or Home',
          onPressed: () async {
            final trip = ref.read(activeTripProvider);
            final allActs =
                ref.read(activeTripActivitiesProvider).value ?? dayActivities;
            final allFlt =
                ref.read(activeTripFlightsProvider).value ?? dayFlights;
            final result = await LocationSelectionDialog.show(
              context: context,
              stays: availableStays,
              dayActivities: dayActivities,
              allActivities: allActs,
              dayFlights: dayFlights,
              allFlights: allFlt,
              tripDays: trip?.daysList,
              initialDate: _selectedDate,
              currentActivityId: widget.activityToEdit?.id,
            );
            if (result != null) {
              setState(() {
                _fromLocationController.text = result.location;
                _fromStayId = result.stayId;
              });
            }
          },
        ),
      ),
    );
  }

  Widget _buildToLocationField(
    List<Stay> availableStays,
    List<Activity> dayActivities,
    Flight? currentSelectedFlight,
    List<Flight> dayFlights,
  ) {
    // 1. If a stay is selected as "To" location
    if (_toStayId != null) {
      final stay = availableStays.where((s) => s.id == _toStayId).firstOrNull;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.stayContainer.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.stay.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.hotel_rounded, size: 18, color: AppColors.stay),
              tooltip: 'Open in Map',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              onPressed: () => MapLauncherHelper.openAddress(
                  stay?.address ?? stay?.name ?? ''),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'TO: ',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.stay),
                      ),
                      Expanded(
                        child: Text(
                          stay?.name ?? 'Hotel / Stay',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  if (stay?.address != null && stay!.address!.isNotEmpty)
                    Text(
                      stay.address!,
                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _toStayId = null;
                  _toLocationController.clear();
                });
              },
              child: const Text('Change', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      );
    }

    // 2. If transport direction is "To Airport" with a linked flight
    if (_transportDirection == 'to_airport' && currentSelectedFlight != null) {
      return TextFormField(
        controller: _toLocationController,
        readOnly: true,
        decoration: InputDecoration(
          labelText: 'To (Departure Airport)',
          prefixIcon: const Icon(Icons.flight_takeoff_rounded, size: 18, color: AppColors.transport),
          helperText: 'Read-only: set automatically to departure airport of linked flight',
          filled: true,
          fillColor: Colors.grey.shade50,
        ),
      );
    }

    // 3. User can enter location or pick from selection dialog (Stays, Day Activities, or Home)
    return TextField(
      controller: _toLocationController,
      decoration: InputDecoration(
        labelText: 'To (Location / Address)',
        hintText: 'e.g. Hotel, Airport, or Station',
        prefixIcon: IconButton(
          icon: const Icon(Icons.location_on_outlined, size: 18),
          tooltip: 'Open in Map',
          onPressed: () =>
              MapLauncherHelper.openAddress(_toLocationController.text),
        ),
        suffixIcon: IconButton(
          key: const ValueKey('transport_to_location_picker_button'),
          icon: const Icon(Icons.more_horiz_rounded,
              size: 20, color: AppColors.primary),
          tooltip: 'Select Location from Stays, Activities, Airports, or Home',
          onPressed: () async {
            final trip = ref.read(activeTripProvider);
            final allActs =
                ref.read(activeTripActivitiesProvider).value ?? dayActivities;
            final allFlt =
                ref.read(activeTripFlightsProvider).value ?? dayFlights;
            final result = await LocationSelectionDialog.show(
              context: context,
              stays: availableStays,
              dayActivities: dayActivities,
              allActivities: allActs,
              dayFlights: dayFlights,
              allFlights: allFlt,
              tripDays: trip?.daysList,
              initialDate: _selectedDate,
              currentActivityId: widget.activityToEdit?.id,
            );
            if (result != null) {
              setState(() {
                _toLocationController.text = result.location;
                _toStayId = result.stayId;
              });
            }
          },
        ),
      ),
    );
  }

  Widget _buildStandardLocationSection(
    Stay? currentSelectedStay,
    List<Stay> availableStays,
    List<Activity> dayActivities,
    List<Flight> dayFlights,
  ) {
    final isLinkedStay =
        _category == ActivityCategory.stay && currentSelectedStay != null;
    if (isLinkedStay) {
      final hotelAddress =
          currentSelectedStay.address ?? currentSelectedStay.name;
      if (_locationController.text != hotelAddress) {
        _locationController.text = hotelAddress;
      }
    }

    final isMultiLocationCategory =
        _category == ActivityCategory.attraction ||
        _category == ActivityCategory.custom;

    if (isMultiLocationCategory) {
      final trip = ref.read(activeTripProvider);
      final allActs =
          ref.read(activeTripActivitiesProvider).value ?? dayActivities;
      final allFlights =
          ref.read(activeTripFlightsProvider).value ?? dayFlights;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < _locationControllers.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            TextField(
              key: ValueKey('location_field_$i'),
              controller: _locationControllers[i],
              decoration: InputDecoration(
                labelText: _locationControllers.length > 1
                    ? 'Location ${i + 1}'
                    : 'Location / Address',
                hintText: 'e.g. Asakusa, Taito City',
                prefixIcon: IconButton(
                  icon: const Icon(Icons.location_on_outlined, size: 18),
                  tooltip: 'Open in Map',
                  onPressed: () => MapLauncherHelper.openAddress(
                      _locationControllers[i].text),
                ),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KeyedSubtree(
                      key: ValueKey('location_picker_button_$i'),
                      child: IconButton(
                        key: i == 0
                            ? const ValueKey('standard_location_picker_button')
                            : null,
                        icon: const Icon(Icons.more_horiz_rounded,
                            size: 20, color: AppColors.primary),
                        tooltip:
                            'Select Location from Stays, Activities, Airports, or Home',
                        onPressed: () async {
                          final result = await LocationSelectionDialog.show(
                            context: context,
                            stays: availableStays,
                            dayActivities: dayActivities,
                            allActivities: allActs,
                            dayFlights: dayFlights,
                            allFlights: allFlights,
                            tripDays: trip?.daysList,
                            initialDate: _selectedDate,
                            currentActivityId: widget.activityToEdit?.id,
                          );
                          if (result != null) {
                            setState(() {
                              _locationControllers[i].text = result.location;
                            });
                          }
                        },
                      ),
                    ),
                    if (_locationControllers.length > 1)
                      IconButton(
                        key: ValueKey('remove_location_button_$i'),
                        icon: const Icon(Icons.close_rounded,
                            size: 18, color: AppColors.textMuted),
                        tooltip: 'Remove Location',
                        onPressed: () {
                          setState(() {
                            final c = _locationControllers.removeAt(i);
                            c.dispose();
                          });
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('add_location_input_button'),
              icon: const Icon(Icons.add_location_alt_rounded, size: 16),
              label: const Text('Add Another Location'),
              onPressed: () {
                setState(() {
                  _locationControllers.add(TextEditingController());
                });
              },
            ),
          ),
        ],
      );
    }

    final trip = ref.read(activeTripProvider);
    final allActs =
        ref.read(activeTripActivitiesProvider).value ?? dayActivities;
    final allFlights =
        ref.read(activeTripFlightsProvider).value ?? dayFlights;

    return TextField(
      controller: _locationController,
      readOnly: isLinkedStay,
      decoration: InputDecoration(
        labelText: isLinkedStay
            ? 'Location / Address (Linked Stay)'
            : 'Location / Address',
        hintText: 'e.g. Asakusa, Taito City',
        prefixIcon: IconButton(
          icon: Icon(
            isLinkedStay ? Icons.hotel_rounded : Icons.location_on_outlined,
            size: 18,
            color: isLinkedStay ? AppColors.stay : null,
          ),
          tooltip: 'Open in Map',
          onPressed: () =>
              MapLauncherHelper.openAddress(_locationController.text),
        ),
        suffixIcon: !isLinkedStay
            ? IconButton(
                key: const ValueKey('standard_location_picker_button'),
                icon: const Icon(Icons.more_horiz_rounded,
                    size: 20, color: AppColors.primary),
                tooltip:
                    'Select Location from Stays, Activities, Airports, or Home',
                onPressed: () async {
                  final result = await LocationSelectionDialog.show(
                    context: context,
                    stays: availableStays,
                    dayActivities: dayActivities,
                    allActivities: allActs,
                    dayFlights: dayFlights,
                    allFlights: allFlights,
                    tripDays: trip?.daysList,
                    initialDate: _selectedDate,
                    currentActivityId: widget.activityToEdit?.id,
                  );
                  if (result != null) {
                    setState(() {
                      _locationController.text = result.location;
                    });
                  }
                },
              )
            : null,
        helperText: isLinkedStay
            ? 'Read-only: set automatically from linked stay "${currentSelectedStay.name}"'
            : null,
        filled: isLinkedStay,
        fillColor: isLinkedStay ? Colors.grey.shade50 : null,
      ),
    );
  }
}

class _ActivitySheetCollapsibleSection extends StatelessWidget {
  final Key? headerKey;
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String? summary;
  final bool isExpanded;
  final VoidCallback onToggle;
  final Widget? trailing;
  final Widget child;

  const _ActivitySheetCollapsibleSection({
    this.headerKey,
    required this.icon,
    this.iconColor,
    required this.title,
    this.summary,
    required this.isExpanded,
    required this.onToggle,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: headerKey,
            borderRadius: isExpanded
                ? const BorderRadius.vertical(top: Radius.circular(14))
                : BorderRadius.circular(14),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Icon(icon, size: 18, color: iconColor ?? AppColors.primary),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (summary != null && summary!.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        summary!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ] else
                    const Spacer(),
                  ?trailing,
                  const SizedBox(width: 4),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: Colors.grey.shade600,
                  ),
                ],
              ),
            ),
          ),
          if (isExpanded) ...[
            const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
            Padding(
              padding: const EdgeInsets.all(14),
              child: child,
            ),
          ],
        ],
      ),
    );
  }
}

