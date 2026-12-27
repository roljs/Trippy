import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/logistics/trip_countries.dart';
import '../../state/group_documents.dart';
import '../../state/group_logistics.dart';
import '../../state/group_trip_providers.dart';
import '../../state/travel_documents.dart';
import '../../state/travel_wallet_providers.dart';
import '../documents/docs_view.dart';
import '../documents/entry_rule_sheet.dart';
import '../ui/ui.dart';
import 'open_in_trip.dart';

// The Countries and Documents views of Logistics: tables with a column for
// each traveler, whose first column stays while scrolling sideways.

typedef _Cell = ({String key, String label, Widget child, VoidCallback? onTap});
typedef _Row = ({String title, String detail, VoidCallback? onTap, List<_Cell> cells});

class _PeopleTable extends StatelessWidget {
  final String corner;
  final List<TravelerDocuments> people;
  final List<_Row> rows;
  final double cellWidth;
  final double rowHeight;
  final bool isWide;

  const _PeopleTable(
      {super.key,
      required this.corner,
      required this.people,
      required this.rows,
      required this.cellWidth,
      required this.rowHeight,
      this.isWide = false});

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final scale = MediaQuery.textScalerOf(context);
    final headHeight = isWide ? scale.scale(28) + 24 : 56.0;
    final muted = TideText.detail.copyWith(color: c.inkMuted);
    final line = Border(top: BorderSide(color: c.line));
    return SurfaceBlock(
      padding: EdgeInsets.zero,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: scale.scale(isWide ? 150 : 104).clamp(104, 190).toDouble(),
          child: Column(children: [
            Container(
              height: headHeight,
              alignment: AlignmentDirectional.centerStart,
              padding: const EdgeInsetsDirectional.only(start: 12),
              child: Text(corner, style: muted),
            ),
            for (final row in rows)
              InkWell(
                key: ValueKey('table_row_${row.title}'),
                onTap: row.onTap,
                child: Container(
                  height: rowHeight,
                  width: double.infinity,
                  alignment: AlignmentDirectional.centerStart,
                  padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
                  decoration: BoxDecoration(border: line),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(row.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TideText.bodyStrong),
                      Text(row.detail,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TideText.caption.copyWith(color: c.inkMuted)),
                    ],
                  ),
                ),
              ),
          ]),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(children: [
              Row(children: [
                for (final p in people)
                  SizedBox(
                    width: cellWidth,
                    height: headHeight,
                    child: Tooltip(
                      message: p.name,
                      child: isWide
                          ? Row(spacing: 8, children: [
                              PersonMark(p.name,
                                  color: parsePartyColor(p.party.colorHex)),
                              Expanded(
                                  child: Text(p.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TideText.bodyStrong)),
                            ])
                          : Center(
                              child: PersonMark(p.name,
                                  color: parsePartyColor(p.party.colorHex))),
                    ),
                  ),
              ]),
              for (final row in rows)
                DecoratedBox(
                  decoration: BoxDecoration(border: line),
                  child: Row(children: [
                    for (final cell in row.cells)
                      Semantics(
                        button: cell.onTap != null,
                        label: cell.label,
                        excludeSemantics: true,
                        onTap: cell.onTap,
                        child: InkWell(
                          key: ValueKey(cell.key),
                          onTap: cell.onTap,
                          child: SizedBox(
                            width: cellWidth,
                            height: rowHeight,
                            child: Align(
                              alignment: isWide
                                  ? AlignmentDirectional.centerStart
                                  : Alignment.center,
                              child: cell.child,
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// A check, the number of what is missing, or a dash
class _Mark extends StatelessWidget {
  final int? open;
  const _Mark(this.open);

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    final open = this.open;
    if (open == null) {
      return Text('–', style: TideText.body.copyWith(color: c.inkMuted));
    }
    return Container(
      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: open == 0 ? c.successTint : c.warningTint,
        borderRadius: BorderRadius.circular(TideRadius.small),
      ),
      child: open == 0
          ? Icon(Icons.check_rounded, size: 20, color: c.onSuccessTint)
          : Text('$open',
              style: TideText.bodyStrong.copyWith(color: c.onWarningTint)),
    );
  }
}

Widget _legend(BuildContext context, String none) => Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const StatusBadge('Complete',
              icon: Icons.check_rounded, tone: BadgeTone.ok),
          const StatusBadge('1 = not ready', tone: BadgeTone.warn),
          Text('– $none',
              style:
                  TideText.detail.copyWith(color: context.tide.inkMuted)),
        ]);

String _count(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : many ?? '${one}s'}';

/// What both views show before their table. Null once there is one to show.
List<Widget>? _instead(GroupDocuments all) =>
    all.travelers.isNotEmpty
        ? null
        : [
            if (all.isLoading)
              const LoadingCards()
            else if (all.failed.isEmpty)
              const EmptyState(
                icon: Icons.badge_outlined,
                title: 'No travel documents to see',
                text: 'You see those of the trips you coordinate.',
              ),
          ];

List<Widget> _notes(GroupDocuments all) => [
      if (all.failed.isNotEmpty)
        NoteBanner(
          key: const ValueKey('documents_not_loaded'),
          icon: Icons.warning_amber_rounded,
          tone: NoteTone.warn,
          title: 'Not everything is loaded',
          text: 'Travel documents of ${namesOf(all.failed)} are missing here.',
        ),
      if (all.hidden.isNotEmpty)
        NoteBanner(
          key: const ValueKey('documents_hidden'),
          icon: Icons.visibility_off_outlined,
          title: 'Without ${namesOf(all.hidden)}',
          text: 'They manage their travel documents themselves.',
        ),
    ];

/// A row per country, a column per traveler
class CountriesView extends ConsumerWidget {
  final String groupId;
  final List<Widget> notes;
  const CountriesView({super.key, required this.groupId, required this.notes});

  Future<void> _pickPerson(BuildContext context, CountryVisit visit,
      List<TravelerDocuments> people) async {
    final chosen = await showEditor<TravelerDocuments>(
      context,
      (context) => SheetFrame(title: visit.name, children: [
        const Text('Whose Docs do you want to open?'),
        RowBlock(children: [
          for (final p in people)
            if (p.inCountry(visit.code) case final there?)
              RowEntry(
                key: ValueKey('person_${p.traveler.id}'),
                leading: PersonMark(p.name,
                    color: parsePartyColor(p.party.colorHex)),
                title: p.name,
                subtitle: _summary(there),
                subtitleLines: 2,
                onTap: () => Navigator.pop(context, p),
              ),
        ]),
      ]),
    );
    if (chosen != null && context.mounted) {
      await TripDocsScreen.open(context, chosen.party.tripId,
          travelerId: chosen.traveler.id, country: visit.code);
    }
  }

  static String _summary(CountryDocuments there) => there.open == 0
      ? 'Complete'
      : [
          for (final c in there.checks)
            if (c.isOpen)
              switch (c.status) {
                DocumentStatus.endsTooSoon => '${c.title} ends too soon',
                DocumentStatus.notSet => '${c.title} not set',
                DocumentStatus.missing => '${c.title} missing',
                _ => '${c.title} incomplete',
              },
        ].join(', ');

  Future<void> _openCell(BuildContext context, TravelerDocuments p,
      CountryDocuments there) async {
    final open = await showEditor<bool>(
      context,
      (context) => SheetFrame(
        title: '${p.name} in ${there.visit.name}',
        footer: FilledButton(
          key: const ValueKey('open_docs'),
          onPressed: () => Navigator.pop(context, true),
          child: Text('Open ${p.name}\'s Docs'),
        ),
        children: [
          Text('${there.visit.datesText()} · '
              '${there.open == 0 ? 'Complete' : '${_count(there.open, 'document')} not ready'}'),
          RowBlock(children: [
            for (final check in there.checks)
              RowEntry(
                leading: Icon(
                  check.isOpen
                      ? Icons.warning_amber_rounded
                      : Icons.check_rounded,
                  size: 22,
                  color: check.isOpen
                      ? context.tide.onWarningTint
                      : context.tide.onSuccessTint,
                ),
                title: check.title,
                subtitle: check.detail.isEmpty ? null : check.detail,
                subtitleLines: 2,
              ),
          ]),
        ],
      ),
    );
    if (open == true && context.mounted) {
      await TripDocsScreen.open(context, p.party.tripId,
          travelerId: p.traveler.id, country: there.visit.code);
    }
  }

  Future<void> _rules(BuildContext context, WidgetRef ref,
      List<CountryVisit> visits, List<TravelerDocuments> people) async {
    final visit = visits.length == 1
        ? visits.single
        : await showEditor<CountryVisit>(
            context,
            (context) =>
                SheetFrame(title: 'What each country needs', children: [
                  RowBlock(children: [
                    for (final v in visits)
                      RowEntry(
                        key: ValueKey('needs_${v.code}'),
                        icon: Icons.public_rounded,
                        title: v.name,
                        subtitle: v.datesText(),
                        onTap: () => Navigator.pop(context, v),
                      ),
                  ]),
                ]),
          );
    if (visit == null || !context.mounted) return;
    await showEditor<void>(
      context,
      (_) => EntryRuleSheet(
        visit: visit,
        groupId: groupId,
        ofGroup: ref.read(groupRulesProvider(groupId)).value?[visit.code],
        ofTrips: {
          for (final p in people)
            p.party.tripId: ?ref
                .read(partyDocumentsProvider(
                    (groupId: groupId, tripId: p.party.tripId)))
                ?.ownRules[visit.code],
        },
        people: [
          for (final p in people)
            if (p.inCountry(visit.code) case final there?)
              (
                tripId: p.party.tripId,
                travelerId: p.traveler.id,
                name: p.name,
                nationality: there.passport?.nationality,
              ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(groupDocumentsProvider(groupId));
    // Read when the rules are opened
    ref.watch(groupRulesProvider(groupId));
    final people = all.travelers;
    final visits = visitsOfAll(people);
    // As in Documents, where one passport counts once for all countries
    final today = ref.watch(currentTimeProvider);
    final open = [
      for (final p in people)
        for (final row in DocumentRow.toTravel)
          countDocuments(row, p, today: today).missing.length,
    ].fold(0, (sum, n) => sum + n);
    final wide = isWideWindow(context);
    final scale = MediaQuery.textScalerOf(context);
    final most = people.fold(
        2,
        (most, p) => p.countries.fold(
            most, (m, c) => c.checks.length > m ? c.checks.length : m));
    return PageList(
      key: const PageStorageKey('logistics_list_countries'),
      maxWidth: wide ? 1160 : 620,
      children: [
        ...notes,
        ..._notes(all),
        ...?_instead(all),
        if (people.isNotEmpty && visits.isEmpty)
          const EmptyState(
            icon: Icons.public_rounded,
            title: 'No countries yet',
            text: 'They come from the days of each trip. Add flights, stays '
                'or places, or choose them in a day.',
          ),
        if (visits.isNotEmpty) ...[
          NoteBanner(
            key: const ValueKey('countries_summary'),
            icon: open == 0
                ? Icons.check_circle_outline_rounded
                : Icons.warning_amber_rounded,
            tone: open == 0 ? NoteTone.info : NoteTone.warn,
            title: open == 0
                ? 'All documents are ready'
                : '${_count(open, 'document')} not ready',
            text: '${_count(visits.length, 'country', 'countries')}, '
                '${_count(people.length, 'person', 'people')}',
          ),
          _PeopleTable(
            key: const ValueKey('countries_table'),
            corner: 'Country',
            people: people,
            isWide: wide,
            cellWidth: wide ? scale.scale(172) : 52,
            rowHeight: wide
                ? scale.scale(26) * most + 20
                : scale.scale(62) + 8,
            rows: [
              for (final v in visits)
                (
                  title: v.name,
                  detail: v.datesText(),
                  onTap: () => _pickPerson(context, v, people),
                  cells: [
                    for (final p in people)
                      if (p.inCountry(v.code) case final there?)
                        (
                          key: 'cell_${v.code}_${p.traveler.id}',
                          label: '${p.name}, ${v.name}: ${_summary(there)}',
                          child: wide
                              ? _Spelled(there)
                              : _Mark(there.open),
                          onTap: () => _openCell(context, p, there),
                        )
                      else
                        (
                          key: 'cell_${v.code}_${p.traveler.id}',
                          label: '${p.name} doesn\'t visit ${v.name}',
                          child: const SizedBox.shrink(),
                          onTap: null,
                        ),
                  ],
                ),
            ],
          ),
          if (!wide) _legend(context, 'nothing needed'),
          RowBlock(children: [
            RowEntry(
              key: const ValueKey('country_needs'),
              icon: Icons.tune_rounded,
              title: 'What each country needs',
              subtitle: 'Passport, visa, entry documents',
              onTap: () => _rules(context, ref, visits, people),
            ),
          ]),
          Text('The countries come from the days of each trip.',
              style: TideText.detail.copyWith(color: context.tide.inkMuted)),
        ],
      ],
    );
  }
}

/// Every document of a cell in words
class _Spelled extends StatelessWidget {
  final CountryDocuments there;
  const _Spelled(this.there);

  @override
  Widget build(BuildContext context) {
    final c = context.tide;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final check in there.checks)
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(26),
            child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
              Icon(
                switch (check.status) {
                  DocumentStatus.there => Icons.check_rounded,
                  DocumentStatus.notNeeded => Icons.remove_rounded,
                  DocumentStatus.notSet => Icons.help_outline_rounded,
                  _ => Icons.warning_amber_rounded,
                },
                size: 16,
                color: check.isOpen ? c.onWarningTint : c.inkMuted,
              ),
              Flexible(
                child: Text(
                  switch (check.status) {
                    DocumentStatus.there => check.title,
                    DocumentStatus.notNeeded =>
                      'No ${check.title.toLowerCase()} needed',
                    DocumentStatus.endsTooSoon => '${check.title} ends too soon',
                    DocumentStatus.notSet => '${check.title} not set',
                    DocumentStatus.missing => '${check.title} missing',
                    _ => '${check.title} incomplete',
                  },
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TideText.detail.copyWith(
                      color: check.isOpen
                          ? c.onWarningTint
                          : check.status == DocumentStatus.there
                              ? c.ink
                              : c.inkMuted),
                ),
              ),
            ]),
          ),
      ],
    );
  }
}

/// Travel documents and the files of bookings, a column per traveler
class DocumentsView extends ConsumerWidget {
  final String groupId;
  final List<Widget> notes;
  const DocumentsView({super.key, required this.groupId, required this.notes});

  Future<void> _open(BuildContext context, DocumentRow row,
      TravelerDocuments p, DocumentCount count) async {
    if (count.missing.isEmpty) {
      if (!row.isBooking) {
        await TripDocsScreen.open(context, p.party.tripId,
            travelerId: p.traveler.id);
      }
      return;
    }
    final chosen = await showEditor<int>(
      context,
      (context) => SheetFrame(title: '${row.title} of ${p.name}', children: [
        RowBlock(children: [
          for (final (i, m) in count.missing.indexed)
            RowEntry(
              key: ValueKey('missing_$i'),
              leading: Icon(Icons.warning_amber_rounded,
                  size: 22, color: context.tide.onWarningTint),
              title: m.name,
              subtitle: m.detail,
              subtitleLines: 2,
              onTap: () => Navigator.pop(context, i),
            ),
        ]),
      ]),
    );
    if (chosen == null || !context.mounted) return;
    final m = count.missing[chosen];
    if (m.plan case final plan?) {
      await openPlanOf(context, p.party, plan);
    } else {
      await TripDocsScreen.open(context, p.party.tripId,
          travelerId: p.traveler.id, country: m.country);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(groupDocumentsProvider(groupId));
    final people = all.travelers;
    final today = ref.watch(currentTimeProvider);
    final counts = {
      for (final row in DocumentRow.values)
        row: [for (final p in people) countDocuments(row, p, today: today)],
    };
    // Travelers of one trip share its plans, which count once
    int missing(List<DocumentRow> rows) {
      final plans = <Object>{};
      var others = 0;
      for (final row in rows) {
        for (final count in counts[row]!) {
          for (final m in count.missing) {
            m.plan == null ? others++ : plans.add(m.plan!);
          }
        }
      }
      return others + plans.length;
    }

    final toTravel = missing(DocumentRow.toTravel);
    final bookings = missing(DocumentRow.bookings);
    final total = toTravel + bookings;
    final scale = MediaQuery.textScalerOf(context);
    Widget table(String title, List<DocumentRow> rows) => _PeopleTable(
          key: ValueKey('documents_$title'),
          corner: title,
          people: people,
          cellWidth: 52,
          rowHeight: scale.scale(62) + 8,
          rows: [
            for (final row in rows)
              // Only a few groups need other documents
              if (row != DocumentRow.other || counts[row]!.any((c) => c.isUsed))
                (
                  title: row.title,
                  detail: row.detail,
                  onTap: null,
                  cells: [
                    for (final (i, p) in people.indexed)
                      if (counts[row]![i] case final count)
                        (
                          key: 'docs_${row.name}_${p.traveler.id}',
                          label: '${p.name}, ${row.title}: ${!count.isUsed ? 'nothing to add' : count.missing.isEmpty ? 'complete' : '${count.missing.length} not ready'}',
                          child:
                              _Mark(count.isUsed ? count.missing.length : null),
                          onTap: count.missing.isEmpty && row.isBooking
                              ? null
                              : () => _open(context, row, p, count),
                        ),
                  ],
                ),
          ],
        );
    return PageList(
      key: const PageStorageKey('logistics_list_documents'),
      children: [
        ...notes,
        ..._notes(all),
        ...?_instead(all),
        if (people.isNotEmpty) ...[
          NoteBanner(
            key: const ValueKey('documents_summary'),
            icon: total == 0
                ? Icons.check_circle_outline_rounded
                : Icons.attach_file_rounded,
            tone: total == 0 ? NoteTone.info : NoteTone.warn,
            title: total == 0
                ? 'All documents are ready'
                : '${_count(total, 'document')} not ready',
            text: total == 0
                ? null
                : '${_count(toTravel, 'travel document')}, $bookings for '
                    'bookings',
          ),
          table('To travel', DocumentRow.toTravel),
          table('Bookings', DocumentRow.bookings),
          _legend(context, 'nothing to add'),
        ],
      ],
    );
  }
}
