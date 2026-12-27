import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/logistics/trip_countries.dart';
import '../../core/utils/countries.dart';
import '../../models/models.dart';
import '../../state/group_trip_providers.dart';
import '../../state/movable_documents.dart';
import '../../state/travel_documents.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../coordination/open_in_trip.dart';
import '../logistics/widgets/check_countries_sheet.dart';
import '../ui/ui.dart';
import 'add_document_sheet.dart';
import 'document_parts.dart';
import 'entry_rule_sheet.dart';
import 'move_documents_sheet.dart';
import 'pick_passport_sheet.dart';
import 'trip_document_screen.dart';

IconData documentIcon(TravelDocumentKind kind) => switch (kind) {
      TravelDocumentKind.passport => Icons.badge_outlined,
      TravelDocumentKind.visa => Icons.approval_outlined,
      TravelDocumentKind.entryForm => Icons.assignment_outlined,
      TravelDocumentKind.insurance => Icons.health_and_safety_outlined,
      TravelDocumentKind.other => Icons.description_outlined,
    };

/// Docs of one trip on a page of its own, on top of Logistics
class TripDocsScreen extends ConsumerWidget {
  final String travelerId;
  final String? country;
  const TripDocsScreen({super.key, required this.travelerId, this.country});

  /// Goes back to the trip that was open.
  static Future<void> open(BuildContext context, String tripId,
          {required String travelerId, String? country}) =>
      inTrip(
        context,
        tripId,
        () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) =>
                TripDocsScreen(travelerId: travelerId, country: country))),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageFrame(
        title: 'Docs',
        subtitle: ref.watch(activeTripProvider)?.title,
        floatingActionButton: AddDocumentButton(travelerId: travelerId),
        body: DocsView(travelerId: travelerId, country: country),
      );
}

/// Adds a travel document. Also there for Viewers who are travelers.
class AddDocumentButton extends ConsumerWidget {
  final String? travelerId;
  const AddDocumentButton({super.key, this.travelerId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = ref.watch(activeTripDocumentsProvider);
    if (docs == null || docs.travelers.isEmpty) return const SizedBox.shrink();
    return FloatingActionButton(
      key: const ValueKey('add_document'),
      heroTag: null,
      tooltip: 'Add travel document',
      onPressed: () => AddDocumentSheet.show(context,
          travelerId: travelerId ?? ref.read(docsTravelerProvider)),
      child: const Icon(Icons.add_rounded, size: 28),
    );
  }
}

/// Passports, visas and other documents of the open trip by country, for one
/// traveler at a time
class DocsView extends ConsumerStatefulWidget {
  /// Whom to start with, instead of the one looked at last
  final String? travelerId;

  /// Which country to scroll to
  final String? country;
  const DocsView({super.key, this.travelerId, this.country});

  @override
  ConsumerState<DocsView> createState() => _DocsViewState();
}

class _DocsViewState extends ConsumerState<DocsView> {
  late String? _chosen = widget.travelerId;
  final _target = GlobalKey();
  bool _wentThere = false;

  void _goToCountry() {
    if (_wentThere) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final there = _target.currentContext;
      if (there == null || !mounted || _wentThere) return;
      _wentThere = true;
      Scrollable.ensureVisible(there, duration: calmMotion(context));
    });
  }

  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(activeTripDocumentsProvider);
    if (docs == null) return const SizedBox.shrink();
    if (ref.watch(participantLensProvider).isPeek) {
      return const EmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'Travel documents are private',
        text: 'Every trip keeps its own. Others in the group don\'t see them.',
      );
    }
    if (docs.rights == DocumentRights.none || docs.travelers.isEmpty) {
      return const EmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'Only Editors can see travel documents',
        text: 'Passports and visas are for the travelers they belong to, and '
            'for those who plan this trip.',
      );
    }
    if (docs.isLoading) return const LoadingCards();
    if (docs.hasFailed) {
      return EmptyState.failed(
          what: 'The travel documents',
          onRetry: () => ref.invalidate(activeTripDocumentsProvider));
    }

    final me = ref.watch(currentUserIdProvider);
    final mine = docs.trip.travelerIdOf(me);
    final wanted = _chosen ?? ref.watch(docsTravelerProvider) ?? mine;
    final traveler =
        docs.travelers.where((t) => t.id == wanted).firstOrNull ??
            docs.travelers.first;
    final countries = docs.of(traveler.id);
    final ofTraveler =
        docs.documents.where((d) => d.travelerId == traveler.id).toList();
    final shown = {
      for (final c in countries) ...[
        ?c.passport?.id,
        for (final check in c.checks) ?check.document?.id,
        for (final d in c.extra) d.id,
      ],
      for (final d in docs.wholeTrip(traveler.id)) d.id,
    };
    final left = [
      for (final d in ofTraveler)
        if (!shown.contains(d.id)) d,
    ];
    final wholeTrip = docs.wholeTrip(traveler.id);
    if (widget.country != null) _goToCountry();

    return PageList(clearOfButton: true, children: [
      if (newReaders(docs, me, ref.watch(activeGroupProvider).value)
          .isNotEmpty)
        const NewReadersNote(),
      if (ref.watch(movableDocumentsProvider).isNotEmpty)
        const MoveDocumentsNote(),
      if (docs.travelers.length > 1)
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in docs.travelers)
            TideChip(
              t.name,
              key: ValueKey('docs_traveler_${t.id}'),
              outlined: true,
              selected: t.id == traveler.id,
              onTap: () {
                setState(() => _chosen = t.id);
                ref.read(docsTravelerProvider.notifier).choose(t.id);
              },
            ),
        ]),
      if (traveler.id == mine && _passportsToOffer(ref, docs, mine!) != null)
        PassportOffer(docs: docs, traveler: traveler),
      if (countries.isEmpty)
        EmptyState(
          icon: Icons.public_rounded,
          title: 'No countries yet',
          text: 'Docs go by the countries of your days. Choose them, and '
              'Trippy shows what each one needs.',
          actions: [
            if (docs.rights == DocumentRights.all)
              FilledButton(
                onPressed: () =>
                    showEditor(context, (_) => const CheckCountriesSheet()),
                child: const Text('Choose countries'),
              ),
            TextButton(
              key: const ValueKey('add_passport_trip'),
              onPressed: () => PickPassportSheet.show(context,
                  travelerId: traveler.id, country: null),
              child: const Text('Add passport'),
            ),
          ],
        ),
      for (final c in countries) ...[
        GroupTitle(
          '${c.visit.name}, ${c.visit.datesText()}',
          key: c.visit.code == widget.country ? _target : null,
          action: docs.rights != DocumentRights.all
              ? null
              : IconButton(
                  key: ValueKey('rules_${c.visit.code}'),
                  tooltip: 'What ${c.visit.name} needs',
                  icon: const Icon(Icons.tune_rounded, size: 20),
                  onPressed: () =>
                      EntryRuleSheet.ofTrip(context, ref, docs, c.visit),
                ),
        ),
        RowBlock(children: [
          for (final check in c.checks)
            _CheckRow(docs: docs, traveler: traveler, of: c, check: check),
          for (final d in c.extra) _DocumentRow(d),
        ]),
      ],
      if (wholeTrip.isNotEmpty) ...[
        const GroupTitle('For the whole trip'),
        RowBlock(children: [for (final d in wholeTrip) _DocumentRow(d)]),
      ],
      if (left.isNotEmpty) ...[
        const GroupTitle('Not used in this trip\'s countries'),
        RowBlock(children: [for (final d in left) _DocumentRow(d)]),
      ],
      Text(
        'Passports are removed from this trip 30 days after it ends.',
        style: TideText.detail.copyWith(color: context.tide.inkMuted),
      ),
    ]);
  }
}

class _DocumentRow extends StatelessWidget {
  final TravelDocument document;
  const _DocumentRow(this.document);

  @override
  Widget build(BuildContext context) => RowEntry(
        key: ValueKey('document_${document.id}'),
        icon: documentIcon(document.kind),
        title: document.name,
        subtitle: endsText(document),
        onTap: () => TripDocumentScreen.open(context, document),
      );
}

class _CheckRow extends ConsumerWidget {
  final TripDocuments docs;
  final DocumentTraveler traveler;
  final CountryDocuments of;
  final DocumentCheck check;
  const _CheckRow(
      {required this.docs,
      required this.traveler,
      required this.of,
      required this.check});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final code = of.visit.code;
    final document = check.document;
    void add() => AddDocumentSheet.show(context,
        travelerId: traveler.id,
        country: code,
        kind: check.kind,
        title: check.kind == TravelDocumentKind.visa ? '' : check.title);
    final canSetRules = docs.rights == DocumentRights.all;
    return RowEntry(
      key: ValueKey('check_${code}_${check.kind.id}_${check.title}'),
      icon: switch (check.status) {
        DocumentStatus.missing => Icons.add_rounded,
        DocumentStatus.notSet => Icons.help_outline_rounded,
        DocumentStatus.notNeeded => Icons.check_rounded,
        _ => documentIcon(check.kind),
      },
      title: switch (check.status) {
        DocumentStatus.missing =>
          'Add ${check.title == 'ETA' ? 'ETA' : check.title.toLowerCase()}',
        DocumentStatus.notNeeded => 'No ${check.title.toLowerCase()} needed',
        _ => check.title,
      },
      titleTag: switch (check.status) {
        DocumentStatus.endsTooSoon => const StatusBadge('Ends too soon',
            icon: Icons.warning_amber_rounded, tone: BadgeTone.warn),
        DocumentStatus.noFile ||
        DocumentStatus.noDate =>
          const StatusBadge('Incomplete',
              icon: Icons.warning_amber_rounded, tone: BadgeTone.warn),
        DocumentStatus.notSet =>
          const StatusBadge('Not set', tone: BadgeTone.warn),
        _ => null,
      },
      subtitle: switch (check.status) {
        DocumentStatus.notNeeded => null,
        DocumentStatus.there when document != null => endsText(document),
        DocumentStatus.notSet when !canSetRules =>
          'Nobody has set yet whether you need one',
        _ => check.detail,
      },
      subtitleLines: 2,
      onTap: switch (check.status) {
        DocumentStatus.notNeeded => null,
        DocumentStatus.notSet when canSetRules => () =>
            EntryRuleSheet.ofTrip(context, ref, docs, of.visit),
        DocumentStatus.missing when check.kind == TravelDocumentKind.passport =>
          () => PickPassportSheet.show(context,
              travelerId: traveler.id, country: code),
        _ when document != null => () =>
            TripDocumentScreen.open(context, document, country: code),
        _ => add,
      },
    );
  }
}

/// The passports of the user, and the countries of the trip that have none yet.
/// Null if there is nothing to offer, or the user was asked already.
({List<TravelDocument> own, List<CountryDocuments> without})? _passportsToOffer(
    WidgetRef ref, TripDocuments docs, String travelerId) {
  final own = [
    for (final p
        in ref.watch(passportsProvider).value ?? const <TravelDocument>[])
      if (p.personName.isEmpty) p,
  ];
  final without = [
    for (final c in docs.of(travelerId))
      if (c.passport == null) c,
  ];
  final today = DateUtils.dateOnly(ref.watch(currentTimeProvider));
  final asked = ref.watch(askedPassportProvider);
  if (own.isEmpty ||
      without.isEmpty ||
      asked == null ||
      asked.contains(docs.trip.id) ||
      docs.trip.endDate.isBefore(today)) {
    return null;
  }
  return (own: own, without: without);
}

/// Offers the passport of the account once for each trip. Nothing is shared
/// before the user agrees.
class PassportOffer extends ConsumerStatefulWidget {
  final TripDocuments docs;
  final DocumentTraveler traveler;
  const PassportOffer({super.key, required this.docs, required this.traveler});

  @override
  ConsumerState<PassportOffer> createState() => _PassportOfferState();
}

class _PassportOfferState extends ConsumerState<PassportOffer> {
  bool _busy = false;

  Future<void> _use(TravelDocument passport) async {
    setState(() => _busy = true);
    final tripId = widget.docs.trip.id;
    final asked = ref.read(askedPassportProvider.notifier);
    final done = await attemptWithDocuments(
      context,
      () => ref
          .read(travelDocumentServerProvider)
          .use(passport.id, tripId, travelerId: widget.traveler.id),
      failed: 'The passport could not be added',
      done: 'This trip uses your ${passport.name}',
    );
    if (done) unawaited(asked.add(tripId));
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final docs = widget.docs;
    final trip = docs.trip;
    final offer = _passportsToOffer(ref, docs, widget.traveler.id);
    if (offer == null) return const SizedBox.shrink();
    final (:own, :without) = offer;
    final only = own.length == 1 ? own.single : null;
    final tooSoon = only == null
        ? const <CountryVisit>[]
        : [
            for (final c in without)
              if (only.validUntil?.isBefore(addMonths(c.visit.lastDay,
                      docs.rules[c.visit.code]?.validMonths ?? 0)) ??
                  true)
                c.visit,
          ];
    final readers = sharedWithText(ref, trip, widget.traveler.id);
    return TintPanel(
      key: const ValueKey('passport_offer'),
      icon: Icons.badge_outlined,
      title: 'Use your passport for this trip?',
      children: [
        PanelPart(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: TideSpace.s3,
            children: [
              Text(only == null
                  ? 'You have ${own.length} passports in your account. Choose '
                      'one for each country, or one for all.'
                  : 'Your ${only.name} is in your account. ${tooSoon.isEmpty ? 'It is valid long enough.' : 'It ends too soon for ${tooSoon.map((v) => v.name).join(', ')}.'}'),
              Text('${readers ?? 'Nobody else can open it.'} You can take it '
                  'back, and it is removed 30 days after the trip.'),
              ButtonRow(children: [
                if (only != null)
                  BusyButton(
                    key: const ValueKey('offer_use'),
                    label: 'Use it',
                    busy: _busy,
                    onPressed: () => _use(only),
                  ),
                OutlinedButton(
                  key: const ValueKey('offer_choose'),
                  onPressed: _busy
                      ? null
                      : () => PickPassportSheet.show(context,
                          travelerId: widget.traveler.id,
                          country: without.first.visit.code),
                  child: const Text('Choose'),
                ),
                TextButton(
                  key: const ValueKey('offer_no'),
                  onPressed: _busy
                      ? null
                      : () => ref
                          .read(askedPassportProvider.notifier)
                          .add(trip.id),
                  child: const Text('Not now'),
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }
}

/// Such as `Sam and Ana can then open it.` Null if nobody but the user can.
String? sharedWithText(WidgetRef ref, Trip trip, String travelerId) {
  final me = ref.watch(currentUserIdProvider);
  final names = trip.namesOf(
      trip.documentReaders(travelerId).difference({me}),
      ref.watch(activeGroupProvider).value);
  return names.isEmpty ? null : '${joinNames(names)} can then open it.';
}

/// Tells a traveler once who else can open their passport now.
class NewReadersNote extends ConsumerWidget {
  const NewReadersNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = ref.watch(activeTripDocumentsProvider);
    if (docs == null) return const SizedBox.shrink();
    final names = newReaders(docs, ref.watch(currentUserIdProvider),
        ref.watch(activeGroupProvider).value);
    if (names.isEmpty) return const SizedBox.shrink();
    return NoteBanner(
      key: const ValueKey('new_readers'),
      icon: Icons.visibility_outlined,
      title: '${joinNames(names)} can now open your passport',
      text: 'They were given access to this trip. You can take your passport '
          'back by opening it below.',
      action: TextButton(
        key: const ValueKey('new_readers_ok'),
        onPressed: () => attemptWithDocuments(
            context,
            () => ref
                .read(travelDocumentServerProvider)
                .acknowledge(docs.trip.id),
            failed: 'This could not be saved'),
        child: const Text('OK'),
      ),
    );
  }
}

/// Countries by name, such as for a document that counts for some
String countryNames(Iterable<String> codes) =>
    codes.map(Country.nameOf).join(', ');
