import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_logistics.dart';
import '../../state/group_trip_providers.dart';
import '../../state/plan_actions.dart';
import '../../state/trip_providers.dart';
import '../common/open_editors.dart';
import '../plans/plan_parts.dart';
import '../ui/ui.dart';
import '../documents/docs_view.dart';
import 'add_to_trips_sheet.dart';
import 'documents_tables.dart';
import 'open_in_trip.dart';
import 'overview_table.dart';
import 'share_list_sheet.dart';

enum LogisticsView {
  overview('Overview'),
  travel('Travel'),
  stays('Stays'),
  days('Days'),
  countries('Countries'),
  documents('Documents');

  final String label;
  const LogisticsView(this.label);
}

/// All trips of a group in one place, for its coordinators: what is missing,
/// who travels when, where everybody sleeps, and what happens each day.
class LogisticsScreen extends ConsumerStatefulWidget {
  final String groupId;
  const LogisticsScreen({super.key, required this.groupId});

  static Future<void> open(BuildContext context, String groupId) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => LogisticsScreen(groupId: groupId)));

  @override
  ConsumerState<LogisticsScreen> createState() => _LogisticsScreenState();
}

class _LogisticsScreenState extends ConsumerState<LogisticsScreen> {
  LogisticsView _view = LogisticsView.overview;

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(userGroupTripsProvider);
    final group =
        groups.value?.where((g) => g.id == widget.groupId).firstOrNull;
    final me = ref.watch(currentUserIdProvider);
    if (group == null || !group.can(me, GroupAction.seeLogistics)) {
      return PageFrame(
        title: 'Logistics',
        body: groups.isLoading
            ? const LoadingCards()
            : const EmptyState(
                icon: Icons.groups_outlined,
                title: 'Only the coordinators of the group see this.'),
      );
    }
    final parties = ref.watch(groupLogisticsProvider(widget.groupId));
    final base = parties.where((p) => p.seesAll && p.canEdit).firstOrNull;
    return PageFrame(
      title: 'Logistics',
      subtitle: group.title,
      actions: [
        if (base != null)
          ActionsButton(
            key: const ValueKey('logistics_add'),
            icon: Icons.add_rounded,
            tooltip: 'Add to several trips',
            title: 'Add to several trips',
            dropsDown: true,
            actions: [
              for (final (icon, label, type) in const [
                (Icons.flight_rounded, 'Flight', GroupItemType.flight),
                (Icons.bed_outlined, 'Stay', GroupItemType.stay),
                (Icons.event_outlined, 'Activity', GroupItemType.activity),
              ])
                MenuAction(icon, label,
                    () => addForSeveral(context, group.id, base, type),
                    key: ValueKey('add_${type.name}_for_several')),
            ],
          ),
        IconButton(
          key: const ValueKey('logistics_share'),
          icon: const Icon(Icons.ios_share_rounded),
          tooltip: 'Share a list',
          onPressed: () => ShareListSheet.show(context, group.id, group.title),
        ),
      ],
      body: parties.isEmpty
          ? const EmptyState(
              icon: Icons.groups_outlined,
              title: 'Nobody is traveling yet',
              text: 'Add travelers to the group. Their plans then come '
                  'together here.',
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Row(children: [
                  for (final view in LogisticsView.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: TideChip(
                        view.label,
                        key: ValueKey('logistics_${view.name}'),
                        outlined: view != _view,
                        selected: view == _view,
                        onTap: () => setState(() => _view = view),
                      ),
                    ),
                ]),
              ),
              Expanded(
                child: LayoutBuilder(builder: (context, box) {
                  if (_view == LogisticsView.overview && box.maxWidth >= 840) {
                    return OverviewTable(
                      groupId: widget.groupId,
                      onGap: _openGap,
                      onEntry: (party, item) =>
                          openPlanOf(context, party, item),
                      onParty: _openTrip,
                    );
                  }
                  if (_view == LogisticsView.countries) {
                    return CountriesView(
                        groupId: widget.groupId, notes: _notLoaded(parties));
                  }
                  if (_view == LogisticsView.documents) {
                    return DocumentsView(
                        groupId: widget.groupId, notes: _notLoaded(parties));
                  }
                  return KeyedSubtree(
                    key: PageStorageKey('logistics_list_${_view.name}'),
                    child: PageList(children: [
                      if (_view != LogisticsView.overview) ..._limits(parties),
                      ...switch (_view) {
                        LogisticsView.overview => _overview(parties),
                        LogisticsView.travel => _travel(parties),
                        LogisticsView.stays => _stays(parties),
                        _ => _days(parties),
                      },
                    ]),
                  );
                }),
              ),
            ]),
    );
  }

  // --- Overview ---

  List<Widget> _overview(List<PartyPlans> parties) {
    final gaps = ref.watch(groupGapsProvider(widget.groupId));
    final sorted = byUrgency(parties, gaps);
    return [
      OverviewSummary(parties: sorted, gaps: gaps),
      for (final party in sorted) _partyCard(party, gaps[party.tripId]!),
    ];
  }

  Widget _partyCard(PartyPlans party, List<LogisticsGap> gaps) {
    final muted = TideText.detail.copyWith(color: context.tide.inkMuted);
    Widget below(Widget child) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Align(alignment: Alignment.centerLeft, child: child),
        );
    return SurfaceBlock(
      key: ValueKey('logistics_party_${party.tripId}'),
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RowEntry(
            leading: PersonMark(party.name,
                color: parsePartyColor(party.colorHex)),
            title: party.name,
            titleTag: party.seesAll
                ? null
                : const StatusBadge('Shared plans only',
                    icon: Icons.visibility_outlined),
            subtitle: party.start == null || party.end == null
                ? null
                : DateFormatters.tripDates(party.start!, party.end!),
            onTap: party.seesAll ? () => _openTrip(party) : null,
          ),
          if (party.hasFailed)
            below(Text('Some of its plans couldn\'t be loaded.',
                style: muted.copyWith(color: context.tide.danger)))
          else if (party.isLoading)
            below(Text('Its plans are not loaded yet.', style: muted))
          else if (!party.seesAll)
            below(Text(
                '${party.name} plans this trip. Private plans don\'t show '
                'here.',
                style: muted))
          else if (gaps.isEmpty)
            below(const StatusBadge('Nothing missing',
                icon: Icons.check_rounded, tone: BadgeTone.ok))
          else
            for (final gap in gaps) ...[
              const Divider(indent: 16, endIndent: 16),
              RowEntry(
                key: ValueKey('gap_${party.tripId}_${gap.kind.name}'
                    '${gap.from == null ? '' : '_${gap.from!.day}'}'),
                leading: Icon(gapIcon(gap.kind),
                    size: 22,
                    color: gap.kind == GapKind.notBooked
                        ? context.tide.inkMuted
                        : context.tide.onWarningTint),
                title: gap.title,
                subtitle: gap.text,
                onTap: party.canEdit ? () => _openGap(party, gap) : null,
              ),
            ],
        ],
      ),
    );
  }

  void _openTrip(PartyPlans party) {
    ref.read(activeTripIdProvider.notifier).selectTrip(party.tripId);
    ref.read(navigationProvider.notifier).openDay();
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  /// Opens what fixes [gap] in the trip of [party].
  Future<void> _openGap(PartyPlans party, LogisticsGap gap) async {
    Future<void> here(Future<void> Function() open) =>
        inTrip(context, party.tripId, open);
    switch (gap.kind) {
      case GapKind.wayThere || GapKind.wayBack:
        final way =
            gap.kind == GapKind.wayThere ? JourneyPart.there : JourneyPart.back;
        await showActions(context, title: '${party.name}: ${gap.title}', [
          MenuAction(Icons.flight_rounded, 'Add a flight',
              () => here(() => openFlightEditor(context)),
              key: const ValueKey('gap_add_flight')),
          MenuAction(
              Icons.train_outlined,
              'Add a train, bus or ferry',
              () => here(() => openActivityEditor(context,
                  category: ActivityCategory.transport,
                  date: way == JourneyPart.there ? party.start : party.end)),
              key: const ValueKey('gap_add_ride')),
          MenuAction(Icons.done_all_rounded, 'Not needed',
              () => _setNotNeeded(party, way, true),
              key: const ValueKey('gap_not_needed'),
              detail: '${party.name} doesn\'t need one'),
        ]);
      case GapKind.documents:
        final (traveler, country) = switch (gap.items.first.id.split(' ')) {
          [final traveler, final country] => (traveler, country),
          _ => throw StateError('documents without a country'),
        };
        await TripDocsScreen.open(context, party.tripId,
            travelerId: traveler, country: country);
      case GapKind.nights:
        await here(() => openStayEditor(context,
            checkIn: gap.from, checkOut: gap.until));
      case GapKind.reference || GapKind.notBooked:
        final items = <Object>[
          for (final (:id, name: _) in gap.items)
            ?_itemOf(party, id),
        ];
        if (items.length == 1) {
          return openPlanOf(context, party, items.single);
        }
        await showActions(context, title: '${party.name}: ${gap.title}', [
          for (final item in items)
            MenuAction(_kindOf(item).icon, _nameOf(item),
                () => openPlanOf(context, party, item)),
        ]);
    }
  }

  Object? _itemOf(PartyPlans party, String id) =>
      party.flights.where((f) => f.id == id).firstOrNull ??
      party.stays.where((s) => s.id == id).firstOrNull ??
      party.activities.where((a) => a.id == id).firstOrNull;

  String _nameOf(Object item) => switch (item) {
        final Flight f => flightName(f),
        final Stay s => s.name,
        final Activity a => a.title,
        _ => '',
      };

  PlanKind _kindOf(Object item) => switch (item) {
        final Activity a => PlanKind.of(a.category),
        Stay() => PlanKind.stay,
        _ => PlanKind.flight,
      };

  Future<void> _setNotNeeded(PartyPlans party, JourneyPart way, bool not) =>
      attempt(
        context,
        () => ref.read(tripRepositoryProvider).setJourneyNotNeeded(
              party.tripId,
              {
                ...party.journeyNotNeeded.where((w) => w != way.name),
                if (not) way.name,
              }.toList(),
            ),
        failed: 'This couldn\'t be changed',
        done: not ? '${party.name} doesn\'t need one' : null,
      );

  // --- Travel ---

  List<Widget> _travel(List<PartyPlans> parties) {
    final notes = journeyNotes(parties);
    final between = travelOf(parties, JourneyPart.between);
    return [
      const GroupTitle('Getting there'),
      _travelBlock(parties, JourneyPart.there, notes),
      if (between.isNotEmpty) ...[
        const GroupTitle('In between'),
        _travelBlock(parties, JourneyPart.between, notes),
      ],
      const GroupTitle('Going home'),
      _travelBlock(parties, JourneyPart.back, notes),
    ];
  }

  Widget _travelBlock(List<PartyPlans> parties, JourneyPart part,
      Map<String, JourneyNotes> notes) {
    final entries = travelOf(parties, part);
    final missing = part == JourneyPart.between
        ? const <PartyPlans>[]
        : withoutWay(parties, part);
    final notNeeded = [
      for (final p in parties)
        if (p.journeyNotNeeded.contains(part.name) && !p.journey.has(part)) p,
    ];
    if (entries.isEmpty && missing.isEmpty && notNeeded.isEmpty) {
      return _nothing('Nothing here yet.');
    }
    return RowBlock(children: [
      for (final entry in entries) _legRow(entry, part, notes, parties.length),
      if (missing.isNotEmpty)
        _missingRow(
          'missing_${part.name}',
          'No travel yet',
          missing,
          (party) => _openGap(
              party,
              LogisticsGap(part == JourneyPart.there
                  ? GapKind.wayThere
                  : GapKind.wayBack)),
        ),
      if (notNeeded.isNotEmpty)
        RowEntry(
          key: ValueKey('not_needed_${part.name}'),
          leading: SizedBox.square(
              dimension: 36,
              child: Icon(Icons.done_all_rounded,
                  size: 22, color: context.tide.inkMuted)),
          title: 'Not needed',
          subtitle: namesOf(notNeeded),
          subtitleLines: 4,
          onTap: () => _choose('Needed after all?', notNeeded,
              (party) => _setNotNeeded(party, part, false)),
        ),
    ]);
  }

  Widget _legRow(PlanEntry<Leg> entry, JourneyPart part,
      Map<String, JourneyNotes> notes, int all) {
    final leg = entry.item;
    final when = part == JourneyPart.there ? leg.arrives : leg.departs;
    final overnight = dayOf(leg.departs) != dayOf(leg.arrives);
    final route = leg.item is Flight || leg.arrives != leg.departs
        ? '${leg.from} ${_time(leg.departs)} → ${leg.to} ${_time(leg.arrives)}'
            .trim()
        : [leg.from, leg.to].where((s) => s.isNotEmpty).join(' → ');
    // Remarks belong to the leg that reaches the place, or leaves it
    final remarks = [
      for (final p in entry.parties)
        if (part == JourneyPart.there &&
            notes[p.tripId]!.joins != null &&
            entry.of
                .any((e) => e.party == p && identical(e.item, p.journey.there.last)))
          '${p.name} joins in ${notes[p.tripId]!.joins}'
        else if (part == JourneyPart.back &&
            notes[p.tripId]!.leavesEarly &&
            entry.of.any(
                (e) => e.party == p && identical(e.item, p.journey.back.first)))
          '${p.name} leaves early',
    ];
    final movable = [
      for (final e in entry.of)
        if (e.party.canEdit && !ownerOf(e.item.item).isGroupItem) e,
    ];
    return _planRow(
      id: '${part.name}_${leg.id}',
      kind: leg.item is Flight ? PlanKind.flight : PlanKind.transport,
      title: '${DateFormatters.dayHeader.format(when)}, ${_time(when)}',
      lines: [
        leg.name,
        if (overnight && part == JourneyPart.there)
          '$route, leaves ${DateFormatters.dayHeader.format(leg.departs)}'
        else if (overnight)
          '$route, arrives ${DateFormatters.dayHeader.format(leg.arrives)}'
        else
          route,
      ],
      remarks: remarks,
      parties: entry.parties,
      all: all,
      onTap: () => openEntry(context, leg.name,
          [for (final e in entry.of) (party: e.party, item: e.item.item)]),
      end: movable.isEmpty
          ? null
          : ActionsButton(
              key: ValueKey('leg_menu_${leg.id}'),
              tooltip: 'More for ${leg.name}',
              title: 'Show under',
              actions: [
                for (final to in JourneyPart.values)
                  MenuAction(
                    switch (to) {
                      JourneyPart.there => Icons.flight_land_rounded,
                      JourneyPart.between => Icons.swap_horiz_rounded,
                      JourneyPart.back => Icons.flight_takeoff_rounded,
                    },
                    switch (to) {
                      JourneyPart.there => 'Getting there',
                      JourneyPart.between => 'In between',
                      JourneyPart.back => 'Going home',
                    },
                    () => _move(leg.name, movable, to),
                    key: ValueKey('move_${to.name}'),
                    checked: to == part,
                  ),
              ],
            ),
    );
  }

  Future<void> _move(String name, List<({PartyPlans party, Leg item})> of,
      JourneyPart to) async {
    final chosen = await chooseParty<Object>(context, 'Move $name for',
        [for (final e in of) (party: e.party, item: e.item.item)]);
    if (chosen == null || !mounted) return;
    await attempt(
      context,
      () => ref.read(planActionsProvider).save(switch (chosen.item) {
            final Flight f => f.copyWith(journeyPart: to.name),
            final Activity a => a.copyWith(journeyPart: to.name),
            _ => throw StateError('Not travel'),
          }),
      failed: 'It couldn\'t be moved',
    );
  }

  // --- Stays ---

  List<Widget> _stays(List<PartyPlans> parties) {
    final blocks = nightsOf(parties);
    if (blocks.isEmpty) return [_nothing('No nights to show yet.')];
    return [
      for (final block in blocks) ...[
        GroupTitle('${DateFormatters.dayHeader.format(block.from)} – '
            '${DateFormatters.dayHeader.format(block.until)} · '
            '${nightsText(block.nights)}'),
        RowBlock(children: [
          for (final entry in block.stays)
            _planRow(
              id: 'night_${Trip.dateToKey(block.from)}_${entry.item.id}',
              kind: PlanKind.stay,
              title: entry.item.name,
              lines: [entry.item.address ?? ''],
              parties: entry.parties,
              all: parties.length,
              onTap: () => openEntry(context, entry.item.name, entry.of),
            ),
          for (final entry in block.onTheWay)
            _planRow(
              id: 'night_${Trip.dateToKey(block.from)}_${entry.item.id}',
              kind: entry.item.item is Flight
                  ? PlanKind.flight
                  : PlanKind.transport,
              title: 'On the way',
              lines: [entry.item.name],
              parties: entry.parties,
              all: parties.length,
              onTap: () => openEntry(context, entry.item.name, [
                for (final e in entry.of) (party: e.party, item: e.item.item)
              ]),
            ),
          if (block.without.isNotEmpty)
            _missingRow(
              'missing_${Trip.dateToKey(block.from)}',
              'No stay yet',
              block.without,
              (party) => _openGap(
                  party,
                  LogisticsGap(GapKind.nights,
                      from: block.from, until: block.until)),
            ),
        ]),
      ],
    ];
  }

  // --- Days ---

  List<Widget> _days(List<PartyPlans> parties) {
    final days = daysOf(parties);
    if (days.isEmpty) return [_nothing('No activities yet.')];
    return [
      for (final MapEntry(key: day, value: entries) in days.entries) ...[
        GroupTitle(DateFormatters.dayHeader.format(day)),
        RowBlock(children: [
          for (final entry in entries)
            _planRow(
              id: 'day_${entry.item.id}',
              kind: PlanKind.of(entry.item.category),
              title: entry.item.title,
              lines: [
                '${activityTime(entry.item)} · '
                    '${entry.item.bookingStatus.displayName}',
              ],
              parties: entry.parties,
              all: parties.length,
              onTap: () => openEntry(context, entry.item.title, entry.of),
            ),
        ]),
      ],
    ];
  }

  // --- Rows ---

  Widget _planRow(
      {required String id,
      required PlanKind kind,
      required String title,
      required List<String> lines,
      List<String> remarks = const [],
      required List<PartyPlans> parties,
      required int all,
      required VoidCallback onTap,
      Widget? end}) {
    final muted = TideText.detail.copyWith(color: context.tide.inkMuted);
    return Semantics(
      button: true,
      child: InkWell(
        key: ValueKey('plan_$id'),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 10, end == null ? 16 : 4, 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            KindIcon(kind, size: 36),
            const SizedBox(width: TideSpace.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TideText.subhead),
                  for (final line in lines)
                    if (line.trim().isNotEmpty) Text(line, style: muted),
                  Text(
                      parties.length == all && all > 1
                          ? 'Everybody'
                          : namesOf(parties),
                      style: TideText.label),
                  for (final remark in remarks)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: StatusBadge(remark,
                          icon: Icons.info_outline_rounded),
                    ),
                ],
              ),
            ),
            if (end == null || isWideWindow(context)) ...[
              const SizedBox(width: TideSpace.s2),
              _Faces(parties),
            ],
            ?end,
          ]),
        ),
      ),
    );
  }

  Widget _missingRow(String id, String title, List<PartyPlans> parties,
          ValueChanged<PartyPlans> onOpen) =>
      RowEntry(
        key: ValueKey(id),
        leading: SizedBox.square(
            dimension: 36,
            child: Icon(Icons.warning_amber_rounded,
                size: 22, color: context.tide.onWarningTint)),
        title: title,
        subtitle: namesOf(parties),
        subtitleLines: 4,
        onTap: () => _choose(
            title, parties.where((p) => p.canEdit).toList(), onOpen),
      );

  Future<void> _choose(String title, List<PartyPlans> parties,
      ValueChanged<PartyPlans> then) async {
    final chosen = await chooseParty<Object>(
        context, title, [for (final p in parties) (party: p, item: p.tripId)]);
    if (chosen != null && mounted) then(chosen.party);
  }

  /// Says whose plans may be incomplete, as nothing is shown for them
  List<Widget> _limits(List<PartyPlans> parties) {
    final shared = parties.where((p) => !p.seesAll).toList();
    return [
      ..._notLoaded(parties),
      if (shared.isNotEmpty)
        NoteBanner(
          key: const ValueKey('logistics_shared_only'),
          icon: Icons.visibility_outlined,
          title: 'Only shared plans of ${namesOf(shared)}',
        ),
    ];
  }

  List<Widget> _notLoaded(List<PartyPlans> parties) {
    final away =
        parties.where((p) => p.hasFailed || p.isLoading).toList();
    return [
      if (away.isNotEmpty)
        NoteBanner(
          key: const ValueKey('logistics_not_loaded'),
          icon: Icons.warning_amber_rounded,
          tone: NoteTone.warn,
          title: 'Not everything is loaded',
          text: 'Plans of ${namesOf(away)} may be missing here.',
        ),
    ];
  }

  Widget _nothing(String text) => Text(text,
      style: TideText.body.copyWith(color: context.tide.inkMuted));

  String _time(DateTime time) => DateFormatters.time12.format(time);
}

IconData gapIcon(GapKind kind) => switch (kind) {
      GapKind.wayThere => Icons.flight_land_rounded,
      GapKind.wayBack => Icons.flight_takeoff_rounded,
      GapKind.documents => Icons.badge_outlined,
      GapKind.nights => Icons.bed_outlined,
      GapKind.reference => Icons.confirmation_number_outlined,
      GapKind.notBooked => Icons.event_note_outlined,
    };

/// The first of those who take part
class _Faces extends StatelessWidget {
  final List<PartyPlans> parties;
  const _Faces(this.parties);

  @override
  Widget build(BuildContext context) {
    final shown = parties.length > 4 ? 3 : parties.length;
    return ExcludeSemantics(
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final p in parties.take(shown))
          Align(
            widthFactor: .82,
            child: PersonMark(p.name,
                color: parsePartyColor(p.colorHex), size: 24),
          ),
        if (parties.length > shown)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Text('+${parties.length - shown}', style: TideText.caption),
          ),
      ]),
    );
  }
}
