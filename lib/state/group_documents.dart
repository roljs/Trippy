import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/logistics/group_documents.dart';
import 'group_logistics.dart';
import 'travel_documents.dart';

export '../core/logistics/group_documents.dart';

/// The travelers of one trip of a group
final _travelersProvider = Provider.autoDispose
    .family<List<TravelerDocuments>, PartyKey>((ref, key) {
  final party = ref.watch(partyPlansProvider(key));
  final docs = ref.watch(partyDocumentsProvider(key));
  if (party == null || docs == null || docs.rights != DocumentRights.all) {
    return const [];
  }
  return [
    for (final t in docs.travelers)
      TravelerDocuments(
        party: party,
        traveler: t,
        countries: docs.of(t.id),
        documents: [
          for (final d in docs.documents)
            if (d.travelerId == t.id) d,
        ],
      ),
  ];
});

typedef GroupDocuments = ({
  List<TravelerDocuments> travelers,
  bool isLoading,

  /// Trips whose documents could not be read
  List<PartyPlans> failed,

  /// Trips whose documents the user may not see
  List<PartyPlans> hidden,
});

/// Everybody whose documents the coordinators of a group see
final groupDocumentsProvider =
    Provider.autoDispose.family<GroupDocuments, String>((ref, groupId) {
  final travelers = <TravelerDocuments>[];
  final failed = <PartyPlans>[];
  final hidden = <PartyPlans>[];
  var isLoading = false;
  for (final party in ref.watch(groupLogisticsProvider(groupId))) {
    final key = (groupId: groupId, tripId: party.tripId);
    final docs = ref.watch(partyDocumentsProvider(key));
    if (docs?.hasFailed ?? false) {
      failed.add(party);
      continue;
    }
    if (docs == null || docs.rights != DocumentRights.all) {
      party.isLoading ? isLoading = true : hidden.add(party);
      continue;
    }
    isLoading |= party.isLoading || docs.isLoading;
    travelers.addAll(ref.watch(_travelersProvider(key)));
  }
  return (
    travelers: travelers,
    isLoading: isLoading,
    failed: failed,
    hidden: hidden,
  );
});

/// Somebody added a travel document or set what a country needs.
final usesDocumentsProvider =
    Provider.autoDispose.family<bool, String>((ref, groupId) {
  if (ref.watch(groupRulesProvider(groupId)).value?.isNotEmpty ?? false) {
    return true;
  }
  final trips = ref.watch(partyIdsProvider(groupId)).split(' ');
  return trips.any((id) {
    final docs =
        ref.watch(partyDocumentsProvider((groupId: groupId, tripId: id)));
    return docs != null &&
        (docs.documents.isNotEmpty || docs.ownRules.isNotEmpty);
  });
});

/// What Overview says about the travel documents of one trip
final documentsGapProvider =
    Provider.autoDispose.family<LogisticsGap?, PartyKey>((ref, key) {
  final docs = ref.watch(partyDocumentsProvider(key));
  if (docs == null ||
      docs.isLoading ||
      docs.hasFailed ||
      !ref.watch(usesDocumentsProvider(key.groupId))) {
    return null;
  }
  return documentsGap(ref.watch(_travelersProvider(key)));
});
