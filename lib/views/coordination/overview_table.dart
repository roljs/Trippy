import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../models/models.dart';
import '../../state/group_documents.dart';
import '../../state/group_logistics.dart';
import '../../state/group_trip_providers.dart';
import '../../state/trip_providers.dart';
import '../ui/ui.dart';
import 'traveler_badges.dart';

/// How many trips need something, and whose
class OverviewSummary extends StatelessWidget {
  final List<PartyPlans> parties;
  final Map<String, List<LogisticsGap>> gaps;
  const OverviewSummary({super.key, required this.parties, required this.gaps});

  @override
  Widget build(BuildContext context) {
    final known = parties.where((p) => p.isKnown).toList();
    final open =
        known.where((p) => gaps[p.tripId]?.isNotEmpty ?? false).toList();
    final waiting = parties.where((p) => p.seesAll && !p.isKnown).toList();
    if (open.isEmpty && waiting.isNotEmpty) {
      return NoteBanner(
        key: const ValueKey('logistics_summary'),
        icon: Icons.cloud_off_outlined,
        title: 'Not everything is loaded yet',
        text: namesOf(waiting),
      );
    }
    if (known.isEmpty) return const SizedBox.shrink();
    return open.isEmpty
        ? const NoteBanner(
            key: ValueKey('logistics_summary'),
            icon: Icons.check_circle_outline_rounded,
            title: 'Nothing is missing',
          )
        : NoteBanner(
            key: const ValueKey('logistics_summary'),
            icon: Icons.checklist_rounded,
            tone: NoteTone.warn,
            title: '${open.length} of ${known.length} trips '
                '${open.length == 1 ? 'needs' : 'need'} something',
            text: namesOf(open),
          );
  }
}

/// Everybody in one table, for wide windows. A cell opens that part of the
/// trip.
class OverviewTable extends ConsumerWidget {
  final String groupId;
  final void Function(PartyPlans, LogisticsGap) onGap;
  final void Function(PartyPlans, Object item) onEntry;
  final ValueChanged<PartyPlans> onParty;

  const OverviewTable(
      {super.key,
      required this.groupId,
      required this.onGap,
      required this.onEntry,
      required this.onParty});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gaps = ref.watch(groupGapsProvider(groupId));
    final parties =
        byUrgency(ref.watch(groupLogisticsProvider(groupId)), gaps);
    final trips = {
      for (final t in ref.watch(userTripsProvider).value ?? const <Trip>[])
        t.id: t,
    };
    final usesDocuments = ref.watch(usesDocumentsProvider(groupId));
    final line = BorderSide(color: context.tide.line);
    return PageList(maxWidth: 1160, children: [
      OverviewSummary(parties: parties, gaps: gaps),
      SurfaceBlock(
        padding: EdgeInsets.zero,
        child: Table(
          key: const ValueKey('logistics_table'),
          columnWidths: const {
            0: FlexColumnWidth(1.4),
            1: FlexColumnWidth(1.1),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          border: TableBorder(horizontalInside: line),
          children: [
            TableRow(children: [
              for (final title in const [
                'Traveler',
                'Invitation',
                'Getting there',
                'Stays',
                'Going home',
                'Documents',
                'Bookings',
              ])
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
                  child: Text(title,
                      style: TideText.label
                          .copyWith(color: context.tide.inkMuted)),
                ),
            ]),
            for (final party in parties)
              _row(context, party, gaps[party.tripId]!, trips[party.tripId],
                  usesDocuments: usesDocuments),
          ],
        ),
      ),
    ]);
  }

  TableRow _row(BuildContext context, PartyPlans party,
      List<LogisticsGap> gaps, Trip? trip,
      {required bool usesDocuments}) {
    LogisticsGap? gap(GapKind kind) =>
        gaps.where((g) => g.kind == kind).firstOrNull;
    final who = InkWell(
      onTap: party.seesAll ? () => onParty(party) : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: Row(children: [
          PersonMark(party.name, color: parsePartyColor(party.colorHex)),
          const SizedBox(width: TideSpace.s2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(party.name, style: TideText.subhead),
                if (party.start != null && party.end != null)
                  Text(DateFormatters.tripDates(party.start!, party.end!),
                      style: TideText.detail
                          .copyWith(color: context.tide.inkMuted)),
              ],
            ),
          ),
        ]),
      ),
    );
    if (!party.isKnown) {
      return TableRow(children: [
        who,
        _pad(StatusBadge(
          !party.seesAll
              ? 'Shared plans only'
              : party.hasFailed
                  ? 'Couldn\'t be loaded'
                  : 'Not loaded yet',
          icon: party.seesAll
              ? Icons.cloud_off_outlined
              : Icons.visibility_outlined,
        )),
        for (var i = 0; i < 5; i++) const SizedBox.shrink(),
      ]);
    }
    final journey = party.journey;
    final nights = nightsNeeded(party);
    final missing = gap(GapKind.nights);
    final documents = gap(GapKind.documents);
    final reference = gap(GapKind.reference);
    final planned = gap(GapKind.notBooked);
    return TableRow(
      key: ValueKey('logistics_row_${party.tripId}'),
      children: [
        who,
        _pad(trip == null || !trip.isCoordinated
            ? const StatusBadge('Your trip')
            : InvitationBadge(trip)),
        _way(context, party, gap(GapKind.wayThere),
            journey.there.lastOrNull, (l) => l.arrives),
        _cell(
          context,
          missing == null ? BadgeTone.ok : BadgeTone.warn,
          '${nights.booked} of ${nights.booked + nights.missing.length} nights',
          missing == null || missing.from == null
              ? null
              : '${DateFormatters.shortDate.format(missing.from!)} to '
                  '${DateFormatters.shortDate.format(missing.until!)} missing',
          missing == null ? null : () => onGap(party, missing),
        ),
        _way(context, party, gap(GapKind.wayBack), journey.back.firstOrNull,
            (l) => l.departs),
        _cell(
          context,
          documents != null
              ? BadgeTone.warn
              : usesDocuments
                  ? BadgeTone.ok
                  : BadgeTone.plain,
          documents == null
              ? (usesDocuments ? 'Nothing missing' : 'None added yet')
              : '${documents.items.length} missing',
          documents?.text,
          documents == null ? null : () => onGap(party, documents),
        ),
        _cell(
          context,
          reference != null
              ? BadgeTone.warn
              : planned != null
                  ? BadgeTone.plain
                  : BadgeTone.ok,
          reference != null
              ? '${reference.items.length} without code'
              : planned != null
                  ? '${planned.items.length} only planned'
                  : 'All booked',
          (reference ?? planned)?.text,
          reference == null && planned == null
              ? null
              : () => onGap(party, reference ?? planned!),
        ),
      ],
    );
  }

  Widget _way(BuildContext context, PartyPlans party, LogisticsGap? gap,
      Leg? leg, DateTime Function(Leg) time) {
    if (gap != null) {
      return _cell(context, BadgeTone.warn, 'Nothing yet', null,
          () => onGap(party, gap));
    }
    if (leg == null) {
      return _cell(context, BadgeTone.plain, 'Not needed', null, null);
    }
    final at = time(leg);
    return _cell(
        context,
        BadgeTone.ok,
        '${DateFormatters.weekdayShort.format(at)} '
        '${DateFormatters.time12.format(at)}',
        leg.name,
        () => onEntry(party, leg.item));
  }

  Widget _cell(BuildContext context, BadgeTone tone, String text,
          String? detail, VoidCallback? onTap) =>
      InkWell(
        onTap: onTap,
        child: _pad(Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusBadge(text,
                tone: tone,
                icon: switch (tone) {
                  BadgeTone.ok => Icons.check_rounded,
                  BadgeTone.warn => Icons.warning_amber_rounded,
                  _ => null,
                }),
            if (detail != null)
              Text(detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TideText.caption
                      .copyWith(color: context.tide.inkMuted)),
          ],
        )),
      );

  Widget _pad(Widget child) => Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        child: Align(alignment: Alignment.centerLeft, child: child),
      );
}
