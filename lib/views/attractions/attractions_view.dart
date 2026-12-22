import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../common/item_tabs.dart';
import '../common/modification_source_badge.dart';
import '../common/open_editors.dart';
import '../onboarding/assistant_flow.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';

enum ActivityGrouping { day, category }

/// What a category is called in the filters
String categoryFilterName(ActivityCategory category) => switch (category) {
      ActivityCategory.attraction => 'Attractions',
      ActivityCategory.dining => 'Dining',
      ActivityCategory.transport => 'Transport',
      ActivityCategory.entertainment => 'Entertainment',
      ActivityCategory.stay => 'Stays',
      ActivityCategory.custom => 'Other',
    };

/// The activities of the trip, by day or by category. Stays and flights have
/// their own lists.
class AttractionsView extends ConsumerStatefulWidget {
  /// Opens the editor if null
  final VoidCallback? onAddActivity;
  final ValueChanged<Activity>? onActivityTap;

  const AttractionsView({super.key, this.onAddActivity, this.onActivityTap});

  @override
  ConsumerState<AttractionsView> createState() => _AttractionsViewState();
}

class _AttractionsViewState extends ConsumerState<AttractionsView> {
  final _search = TextEditingController();
  ActivityGrouping _grouping = ActivityGrouping.day;
  ActivityCategory? _category;
  DateTimeRange? _dates;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _query => _search.text.trim().toLowerCase();

  bool _inDates(Activity a) {
    final dates = _dates;
    if (dates == null) return true;
    final day = DateUtils.dateOnly(a.date);
    return !day.isBefore(DateUtils.dateOnly(dates.start)) &&
        !day.isAfter(DateUtils.dateOnly(dates.end));
  }

  bool _matches(Activity a) {
    bool has(String? text) => text?.toLowerCase().contains(_query) ?? false;
    return _query.isEmpty ||
        has(a.title) ||
        has(a.confirmationRef) ||
        has(a.location) ||
        a.locations.any(has) ||
        has(a.fromLocation) ||
        has(a.toLocation);
  }

  Future<void> _pickDates() async {
    final trip = ref.read(activeTripProvider);
    final now = DateTime.now();
    final earliest = DateTime(now.year - 5), latest = DateTime(now.year + 10);
    final start = trip?.startDate ?? now, end = trip?.endDate ?? now;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: start.isBefore(earliest) ? start : earliest,
      lastDate: end.isAfter(latest) ? end : latest,
      initialDateRange: _dates ??
          (trip == null ? null : DateTimeRange(start: start, end: end)),
    );
    if (picked != null && mounted) setState(() => _dates = picked);
  }

  void _open(Activity activity) => widget.onActivityTap == null
      ? openActivityEditor(context, activity: activity)
      : widget.onActivityTap!(activity);

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(activeTripActivitiesProvider);
    final flights = ref.watch(lensFlightsProvider);
    final all = [
      for (final scoped in ref.watch(lensScopedActivitiesProvider))
        if (isListedActivity(scoped.item, flights)) scoped,
    ]..sort((a, b) => a.item.startDateTime.compareTo(b.item.startDateTime));
    if (!state.hasValue && all.isEmpty) {
      return state.hasError
          ? EmptyState.failed(
              what: 'Your activities',
              onRetry: () => ref.invalidate(activeTripActivitiesProvider))
          : const LoadingCards();
    }
    if (all.isEmpty) return _empty();

    final found = all
        .where((s) => _inDates(s.item) && _matches(s.item))
        .toList(growable: false);
    final shown = [
      for (final s in found)
        if (_category == null || s.item.category == _category) s,
    ];
    return Column(children: [
      _filters(),
      Expanded(child: shown.isEmpty ? _noMatch(found, all) : _list(shown)),
    ]);
  }

  Widget _empty() {
    final canAdd = ref.watch(canEditActiveTripProvider) &&
        !ref.watch(participantLensProvider).isPeek;
    return EmptyState(
      icon: Icons.explore_outlined,
      title: 'No activities yet',
      text: canAdd
          ? 'Add a sight, a meal or a tour. It shows up on your timeline.'
          : 'They show up here once somebody adds them.',
      actions: [
        if (canAdd) ...[
          FilledButton.icon(
            onPressed:
                widget.onAddActivity ?? () => openActivityEditor(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add activity'),
          ),
          TextButton.icon(
            onPressed: () => AssistantFlow.open(context),
            icon: const Icon(Icons.smart_toy_outlined),
            label: const Text('Let my AI do it'),
          ),
        ],
      ],
    );
  }

  Widget _filters() {
    final dates = _dates;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 752),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 4, 0),
            child: Row(children: [
              Expanded(
                child: SearchBox(
                  key: const ValueKey('activity_search'),
                  controller: _search,
                  hint: 'Search activities',
                  onChanged: (_) => setState(() {}),
                ),
              ),
              ActionsButton(
                key: const ValueKey('activity_sorting'),
                tooltip: 'Sort and choose dates',
                title: 'Activities',
                icon: Icons.tune_rounded,
                actions: [
                  MenuAction(Icons.calendar_today_outlined, 'By day',
                      () => setState(() => _grouping = ActivityGrouping.day),
                      checked: _grouping == ActivityGrouping.day),
                  MenuAction(
                      Icons.category_outlined,
                      'By category',
                      () =>
                          setState(() => _grouping = ActivityGrouping.category),
                      checked: _grouping == ActivityGrouping.category),
                  MenuAction(
                      Icons.date_range_outlined, 'Choose dates', _pickDates),
                ],
              ),
            ]),
          ),
          SizedBox(
            width: double.infinity,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(spacing: TideSpace.s2, children: [
                if (dates != null)
                  TideChip(
                      DateFormatters.tripDates(dates.start, dates.end),
                      icon: Icons.close_rounded,
                      selected: true,
                      tooltip: 'Show all dates',
                      onTap: () => setState(() => _dates = null)),
                TideChip('All',
                    outlined: true,
                    selected: _category == null,
                    onTap: () => setState(() => _category = null)),
                for (final category in ActivityCategory.values)
                  if (category != ActivityCategory.stay)
                    TideChip(
                      categoryFilterName(category),
                      key: ValueKey('activity_filter_${category.name}'),
                      icon: PlanKind.of(category).icon,
                      outlined: true,
                      selected: _category == category,
                      onTap: () => setState(() => _category =
                          _category == category ? null : category),
                    ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _noMatch(
      List<ScopedItem<Activity>> found, List<ScopedItem<Activity>> all) {
    final where =
        _category == null ? 'your activities' : categoryFilterName(_category!);
    final others = found.length;
    void reset() => setState(() {
          _category = null;
          _dates = null;
          _search.clear();
        });
    return EmptyState(
      icon: Icons.search_rounded,
      title: _query.isEmpty
          ? 'Nothing in $where${_dates == null ? '' : ' on these dates'}'
          : 'Nothing in $where matches “${_search.text.trim()}”',
      text: others == 0
          ? null
          : _query.isEmpty
              ? null
              : '$others ${others == 1 ? 'match' : 'matches'} in other '
                  'categories.',
      actions: [
        if (_category != null || _dates != null)
          FilledButton(
            onPressed: () => setState(() {
              _category = null;
              _dates = null;
            }),
            child: Text(_query.isEmpty ? 'Show all' : 'Search all'),
          ),
        if (_query.isNotEmpty)
          TextButton(onPressed: reset, child: const Text('Clear search')),
      ],
    );
  }

  Widget _list(List<ScopedItem<Activity>> shown) {
    final trip = ref.watch(activeTripProvider);
    final today = ref.watch(currentTimeProvider);
    final entries = <Widget>[];
    void group(String title, Iterable<ScopedItem<Activity>> items) {
      entries.add(Padding(
        padding: EdgeInsets.only(top: entries.isEmpty ? 0 : TideSpace.s2),
        child: GroupTitle(title),
      ));
      for (final scoped in items) {
        entries.add(ActivityRow(
          key: ValueKey('activity_row_${scoped.item.id}'),
          scoped: scoped,
          showsDate: _grouping == ActivityGrouping.category,
          onOpen: () => _open(scoped.item),
        ));
      }
    }

    if (_grouping == ActivityGrouping.day) {
      final days = <DateTime, List<ScopedItem<Activity>>>{};
      for (final s in shown) {
        days.putIfAbsent(DateUtils.dateOnly(s.item.date), () => []).add(s);
      }
      for (final MapEntry(key: day, value: items) in days.entries) {
        final number = trip?.daysList
                .indexWhere((d) => DateUtils.isSameDay(d, day)) ??
            -1;
        group(
            [
              if (DateUtils.isSameDay(day, today)) 'Today',
              if (number >= 0) 'Day ${number + 1}',
              DateFormatters.dayHeader.format(day),
            ].join(', '),
            items);
      }
    } else {
      for (final category in ActivityCategory.values) {
        final items = shown.where((s) => s.item.category == category);
        if (items.isNotEmpty) group(categoryFilterName(category), items);
      }
    }
    return PageList(clearOfButton: true, children: entries);
  }
}

/// One activity: when and where, and what matters on the way
class ActivityRow extends ConsumerWidget {
  final ScopedItem<Activity> scoped;
  final bool showsDate;
  final VoidCallback onOpen;

  const ActivityRow(
      {super.key,
      required this.scoped,
      this.showsDate = false,
      required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activity = scoped.item;
    final c = context.tide;
    final flight = [
      for (final f in ref.watch(activeTripFlightsProvider).value ??
          const <Flight>[])
        if (f.id == activity.flightId ||
            f.linkedActivityIds.contains(activity.id))
          f,
    ].firstOrNull;
    final stay = [
      for (final s
          in ref.watch(activeTripStaysProvider).value ?? const <Stay>[])
        if (s.id == activity.stayId || s.linkedActivityIds.contains(activity.id))
          s,
    ].firstOrNull;
    final places = activity.allLocations;
    final ride = activity.category == ActivityCategory.transport;
    final from = activity.effectiveFromLocation?.trim() ?? '';
    final to = activity.effectiveToLocation?.trim() ?? '';
    final where = ride && from.isNotEmpty && to.isNotEmpty
        ? '$from to $to'
        : places.length > 1
            ? '${places.length} places'
            : places.firstOrNull ?? '';
    final documents = activity.attachments.length + activity.links.length;
    final canEdit = scoped.isEditable;
    final chips = [
      if (activity.bookingStatus != BookingStatus.planned)
        StatusBadge(activity.bookingStatus.displayName,
            tone: activity.bookingStatus == BookingStatus.ticketed
                ? BadgeTone.ok
                : BadgeTone.brand),
      ...partyBadge(scoped, 'activity_list_party_badge_${activity.id}'),
      if (documents > 0)
        StatusBadge('$documents ${documents == 1 ? 'document' : 'documents'}',
            icon: Icons.attach_file_rounded),
      if (activity.isModifiedByMcp)
        ModificationSourceBadge(
            lastModifiedAt: activity.lastModifiedAt,
            lastModifiedSource: activity.lastModifiedSource),
    ];
    final links = [
      if (activity.confirmationRef case final code? when code.isNotEmpty)
        TideChip.copy(context, code),
      if (flight != null)
        TideChip(flightName(flight),
            icon: Icons.flight_rounded,
            onTap: () => openFlightEditor(context, flight: flight)),
      if (stay != null)
        TideChip(stay.name,
            icon: Icons.bed_outlined,
            onTap: () => openStayEditor(context, stay: stay)),
    ];

    return SurfaceBlock(
      onTap: onOpen,
      padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        KindIcon(PlanKind.of(activity.category), size: 40),
        const SizedBox(width: TideSpace.s3),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(activity.title, style: TideText.bodyStrong),
            Text(
              [
                if (showsDate) DateFormatters.dayHeader.format(activity.date),
                activityTime(activity),
              ].join(', '),
              style: TideText.detail.copyWith(color: c.inkMuted),
            ),
            if (where.isNotEmpty)
              Text(where,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TideText.detail.copyWith(color: c.inkMuted)),
            if (chips.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 6, runSpacing: 6, children: chips),
              ),
            if (links.isNotEmpty) Wrap(spacing: TideSpace.s2, children: links),
          ]),
        ),
        if (canEdit)
          PlanMenu(
            key: ValueKey('activity_menu_${activity.id}'),
            item: activity,
            name: activity.title,
            kind: 'activity',
            onEdit: onOpen,
            onDocuments: () => openActivityEditor(context,
                activity: activity, tab: ItemTab.docs),
            onShowInDay: () =>
                showInDay(ref, activity.date, activity.startTime),
            canShare: !activity.isGroupItem,
          )
        else
          const SizedBox(width: 10),
      ]),
    );
  }
}

/// Whether the list shows it. Stays, check-in and check-out, and flights are
/// in lists of their own.
bool isListedActivity(Activity a, List<Flight> tripFlights) {
  // 1. Exclude stay category
  if (a.category == ActivityCategory.stay) {
    return false;
  }

  final titleLower = a.title.trim().toLowerCase();

  // 2. Exclude check-in / check-out entries
  if (titleLower.startsWith('check-in') ||
      titleLower.startsWith('check-out') ||
      titleLower.startsWith('check in') ||
      titleLower.startsWith('check out') ||
      titleLower.contains('check-in at hotel') ||
      titleLower.contains('check-out of hotel') ||
      titleLower.contains('check-in:') ||
      titleLower.contains('check-out:')) {
    return false;
  }

  // 3. Exclude flight entries (the flights themselves, arrival/departure flight entries)
  if (titleLower.startsWith('flight ') ||
      titleLower.startsWith('flight:') ||
      titleLower.startsWith('overnight flight') ||
      titleLower.contains('departure flight') ||
      titleLower.contains('arrival flight') ||
      titleLower.contains('connecting flight') ||
      titleLower.contains('return flight')) {
    if (!titleLower.startsWith('flight of the') && !titleLower.contains('simulator')) {
      return false;
    }
  }

  if ((titleLower.startsWith('arrive at') || titleLower.startsWith('arrival at')) &&
      titleLower.contains('airport')) {
    return false;
  }

  // Direct match against trip's flights
  for (final f in tripFlights) {
    final fNum = f.flightNumber.trim().toLowerCase();
    if (fNum.isNotEmpty && titleLower.contains(fNum)) {
      final isTransfer = a.transportDirection != null ||
          titleLower.contains('transfer') ||
          titleLower.contains('transport') ||
          titleLower.contains('taxi') ||
          titleLower.contains('train') ||
          titleLower.contains('bus') ||
          titleLower.contains('shuttle') ||
          titleLower.contains('uber');
      if (!isTransfer) {
        return false;
      }
    }
  }

  const airlineKeywords = [
    'vietnam airlines',
    'delta air lines',
    'delta airlines',
    'united airlines',
    'american airlines',
    'air france',
    'lufthansa',
    'british airways',
    'emirates',
    'qatar airways',
    'singapore airlines',
    'japan airlines',
    'korean air',
    'cathay pacific',
    'thai airways',
  ];
  for (final al in airlineKeywords) {
    if (titleLower.contains(al)) {
      final isTransfer = a.transportDirection != null ||
          titleLower.contains('transfer') ||
          titleLower.contains('transport') ||
          titleLower.contains('taxi') ||
          titleLower.contains('train') ||
          titleLower.contains('bus') ||
          titleLower.contains('shuttle') ||
          titleLower.contains('uber');
      if (!isTransfer) {
        return false;
      }
    }
  }

  return true;
}
