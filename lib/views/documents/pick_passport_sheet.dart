import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/countries.dart';
import '../../models/models.dart';
import '../../state/travel_documents.dart';
import '../../state/trip_providers.dart';
import '../ui/ui.dart';
import 'docs_view.dart';
import 'document_parts.dart';
import 'passport_sheet.dart';

/// Chooses the passport a traveler of the open trip uses in a country: one of
/// the user's account, one the trip has already, or a new one.
class PickPassportSheet extends ConsumerStatefulWidget {
  final String travelerId;

  /// Every country of the trip if null
  final String? country;
  const PickPassportSheet(
      {super.key, required this.travelerId, required this.country});

  static Future<void> show(BuildContext context,
          {required String travelerId, required String? country}) =>
      showEditor(
          context,
          (_) => PickPassportSheet(travelerId: travelerId, country: country));

  @override
  ConsumerState<PickPassportSheet> createState() => _PickPassportSheetState();
}

class _PickPassportSheetState extends ConsumerState<PickPassportSheet> {
  TravelDocument? _chosen;
  bool? _everywhere;
  bool _busy = false;

  Future<void> _use(String passportId, TripDocuments docs, bool everywhere) async {
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    final asked = ref.read(askedPassportProvider.notifier);
    final country = widget.country;
    final done = await attemptWithDocuments(
      context,
      () => ref.read(travelDocumentServerProvider).use(passportId, docs.trip.id,
          travelerId: widget.travelerId,
          countries: everywhere || country == null ? null : [country]),
      failed: 'The passport could not be used',
      done: 'Passport saved',
    );
    if (done) {
      unawaited(asked.add(docs.trip.id));
      if (navigator.mounted) navigator.pop();
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(activeTripDocumentsProvider);
    final traveler =
        docs?.travelers.where((t) => t.id == widget.travelerId).firstOrNull;
    if (docs == null || traveler == null) {
      return const SheetFrame(title: 'Passport', children: [
        Text('You can\'t change the passports of this trip any more.'),
      ]);
    }
    final country = widget.country;
    final here = country == null
        ? null
        : passportFor(country, traveler.id, docs.documents);
    final inTrip = [
      for (final d in docs.documents)
        if (d.isPassport && d.travelerId == traveler.id) d,
    ];
    final account =
        ref.watch(passportsProvider).value ?? const <TravelDocument>[];
    final accountIds = {for (final p in account) p.id};
    // One that came from this account shows there
    final onlyHere = [
      for (final d in inTrip)
        if (!accountIds.contains(d.sourcePassportId)) d,
    ];
    final selected = _chosen?.id ?? here?.sourcePassportId ?? here?.id;
    bool isSelected(TravelDocument p) =>
        p.id == selected || _chosen == null && here != null && p.id == here.id;

    final others = {
      for (final v in docs.visits)
        if (v.code != country)
          v.name: ?passportFor(v.code, traveler.id, docs.documents),
    };
    final everywhere = _everywhere ?? others.isEmpty;
    String visaText(TravelDocument p) {
      if (country == null) return '';
      if (p.nationality == country) return 'No visa needed';
      final rule = docs.rules[country];
      return switch (rule?.visaOfTraveler[traveler.id] ??
          rule?.visa[p.nationality]) {
        true => 'Visa needed',
        false => 'No visa needed',
        null => 'Visa not set yet',
      };
    }

    Widget row(TravelDocument p) => RowEntry(
          key: ValueKey('pick_${p.id}'),
          icon: Icons.badge_outlined,
          title: p.name,
          subtitle: [
            if (p.personName.isNotEmpty) p.personName,
            endsText(p),
            if (country != null) visaText(p),
          ].join(' · '),
          subtitleLines: 2,
          selected: isSelected(p),
          onTap: _busy ? null : () => setState(() => _chosen = p),
        );

    final chosen = _chosen;
    final hasAccount = ref.watch(hasAccountProvider);
    final readers = sharedWithText(ref, docs.trip, traveler.id);
    final me = ref.watch(currentUserIdProvider);
    final whose = docs.trip.travelerIdOf(me) == traveler.id
        ? ''
        : ' of ${traveler.name}';
    return SheetFrame(
      title: country == null
          ? 'Passport$whose'
          : 'Passport for ${Country.nameOf(country)}',
      hasChanges: () => !_busy && _chosen != null,
      footer: BusyButton(
        key: const ValueKey('use_passport'),
        label: 'Use this passport',
        busyLabel: 'Saving',
        busy: _busy,
        onPressed: chosen == null && (here == null || !everywhere)
            ? null
            : () => _use((chosen ?? here!).id, docs, everywhere),
      ),
      children: [
        if (whose.isNotEmpty && country != null) Text('For ${traveler.name}'),
        if (account.isNotEmpty) ...[
          const GroupTitle('From your account'),
          RowBlock(children: [for (final p in account) row(p)]),
        ],
        const GroupTitle('Only for this trip'),
        RowBlock(children: [
          for (final p in onlyHere) row(p),
          RowEntry(
            key: const ValueKey('pick_another'),
            icon: Icons.add_rounded,
            title: account.isEmpty && onlyHere.isEmpty
                ? 'Add passport'
                : 'Add another passport',
            subtitle: hasAccount
                ? 'It won\'t be saved to your account'
                : 'It stays in this trip',
            onTap: _busy
                ? null
                : () async {
                    final made = await PassportSheet.showAdd(
                        context,
                        InTrip(docs.trip.id,
                            travelerId: traveler.id,
                            travelerName: traveler.name,
                            countries: everywhere || country == null
                                ? null
                                : [country]));
                    // Takes the countries from the passport used there so far
                    if (made != null && mounted) {
                      await _use(made.id, docs, everywhere);
                    }
                  },
          ),
        ]),
        if (country != null && docs.visits.length > 1)
          RowBlock(children: [
            SwitchEntry(
              switchKey: const ValueKey('use_everywhere'),
              title: 'Use for every country in this trip',
              subtitle: others.isEmpty
                  ? null
                  : [
                      for (final MapEntry(:key, :value) in others.entries)
                        '$key now uses the ${value.name}',
                    ].join('. '),
              value: everywhere,
              onChanged:
                  _busy ? null : (on) => setState(() => _everywhere = on),
            ),
          ]),
        NoteBanner(
          icon: Icons.lock_outline_rounded,
          title: 'Only used in this trip',
          text: '${readers ?? 'Nobody else on this trip can open it.'} Other '
              'travelers of a group never can.',
        ),
      ],
    );
  }
}
