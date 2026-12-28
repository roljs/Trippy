import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/logistics/document_checks.dart';
import 'group_logistics.dart';
import '../models/models.dart';
import '../services/documents/document_vault.dart';
import '../services/documents/travel_document_data.dart';
import '../services/documents/travel_document_server.dart';
import '../services/deep_links/url_bar.dart';
import '../services/offline/attachment_cache_service.dart';
import '../services/offline/attachment_storage/attachment_storage_platform.dart';
import 'onboarding_providers.dart';
import 'trip_countries.dart';
import 'trip_providers.dart';

export '../core/logistics/document_checks.dart';
export '../services/documents/travel_document_server.dart';

final travelDocumentDataProvider = Provider<TravelDocumentData>((ref) {
  try {
    return FirestoreTravelDocumentData(FirebaseFirestore.instance);
  } catch (_) {
    return const _NoDocuments();
  }
});

/// For the sample trip and tests without a database
class _NoDocuments implements TravelDocumentData {
  const _NoDocuments();

  @override
  Stream<List<TravelDocument>> watchPassports(String userId) =>
      Stream.value(const []);
  @override
  Stream<List<TravelDocument>> watchTrip(String tripId, {String? travelerId}) =>
      Stream.value(const []);
  @override
  Stream<Map<String, EntryRule>> watchRules({String? tripId, String? groupId}) =>
      Stream.value(const {});
  @override
  Future<void> saveRule(EntryRule rule, {String? tripId, String? groupId}) async {}
  @override
  Future<List<TravelDocument>?> current(String tripId,
          {String? travelerId}) async =>
      const [];
}

final travelDocumentServerProvider = Provider<TravelDocumentServer>((ref) =>
    TravelDocumentServer(McpTokenService.serverUrl,
        idToken: () async =>
            ref.read(authServiceProvider).currentUser?.getIdToken()));

final documentVaultProvider =
    Provider<DocumentVault>((ref) => DocumentVault.create());

/// Whether the user has an account, which guests do not
final hasAccountProvider = Provider<bool>((ref) {
  ref.watch(authStateChangesProvider);
  final user = ref.watch(authServiceProvider).currentUser;
  return user != null && !user.isAnonymous;
});

/// The passports of the user's account, those of the user first
final passportsProvider = StreamProvider<List<TravelDocument>>((ref) {
  if (!ref.watch(hasAccountProvider)) return Stream.value(const []);
  return ref
      .watch(travelDocumentDataProvider)
      .watchPassports(ref.watch(currentUserIdProvider))
      .map((all) => [...all]..sort((a, b) {
          final byPerson = a.personName.compareTo(b.personName);
          return byPerson != 0 ? byPerson : a.name.compareTo(b.name);
        }));
});

/// Coming trips that use a passport of the account. Asked again when the
/// passport changes.
final passportUsesProvider = FutureProvider.autoDispose
    .family<List<PassportUse>, String>((ref, passportId) =>
        ref.watch(travelDocumentServerProvider).usesOf(passportId));

final _ofTrip = StreamProvider.autoDispose
    .family<List<TravelDocument>, ({String tripId, String? travelerId})>(
        (ref, key) => ref
            .watch(travelDocumentDataProvider)
            .watchTrip(key.tripId, travelerId: key.travelerId));
final _tripRules = StreamProvider.autoDispose
    .family<Map<String, EntryRule>, String>((ref, id) =>
        ref.watch(travelDocumentDataProvider).watchRules(tripId: id));
final groupRulesProvider = StreamProvider.autoDispose
    .family<Map<String, EntryRule>, String>((ref, id) =>
        ref.watch(travelDocumentDataProvider).watchRules(groupId: id));

/// What the user may do with the travel documents of a trip
enum DocumentRights { none, own, all }

DocumentRights documentRights(Trip trip, String userId) =>
    trip.canUserEdit(userId)
        ? DocumentRights.all
        : trip.travelerIdOf(userId) != null
            ? DocumentRights.own
            : DocumentRights.none;

/// The travel documents of a trip with the countries they are for
class TripDocuments {
  final Trip trip;
  final DocumentRights rights;
  final List<CountryVisit> visits;

  /// Those whose documents the user may see
  final List<DocumentTraveler> travelers;
  final List<TravelDocument> documents;

  /// Of the trip, with those of its group where it has none
  final Map<String, EntryRule> rules;

  /// Only of the trip, and only of its group
  final Map<String, EntryRule> ownRules, groupRules;
  final bool isLoading;
  final bool hasFailed;

  const TripDocuments({
    required this.trip,
    required this.rights,
    required this.visits,
    required this.travelers,
    required this.documents,
    required this.rules,
    required this.ownRules,
    required this.groupRules,
    this.isLoading = false,
    this.hasFailed = false,
  });

  List<CountryDocuments> of(String travelerId) =>
      checkCountries(visits, travelerId, documents, rules);

  /// Everything of [travelerId] that is for the whole trip, without passports
  List<TravelDocument> wholeTrip(String travelerId) => [
        for (final d in documents)
          if (d.travelerId == travelerId && !d.isPassport && d.isForWholeTrip) d,
      ];

  int openOf(String travelerId) =>
      of(travelerId).fold(0, (total, c) => total + c.open);
}

TripDocuments _documentsOf(Ref ref, Trip trip, List<DayCountries> days) {
  final me = ref.watch(currentUserIdProvider);
  final rights = documentRights(trip, me);
  final mine = trip.travelerIdOf(me);
  final found = rights == DocumentRights.none
      ? const AsyncData(<TravelDocument>[])
      : ref.watch(_ofTrip((
          tripId: trip.id,
          travelerId: rights == DocumentRights.all ? null : mine,
        )));
  final own = ref.watch(_tripRules(trip.id)).value ?? const {};
  final groupId = trip.groupId;
  final ofGroup = !trip.isInGroup
      ? const <String, EntryRule>{}
      : ref.watch(groupRulesProvider(groupId!)).value ?? const {};
  return TripDocuments(
    trip: trip,
    rights: rights,
    visits: visitsOf(days),
    travelers: [
      for (final t in trip.documentTravelers)
        if (rights == DocumentRights.all || t.id == mine) t,
    ],
    documents: found.value ?? const [],
    rules: mergeRules(own, ofGroup),
    ownRules: own,
    groupRules: ofGroup,
    isLoading: !found.hasValue && !found.hasError,
    hasFailed: found.hasError,
  );
}

/// Those of the open trip. Null without one.
final activeTripDocumentsProvider = Provider.autoDispose<TripDocuments?>((ref) {
  final trip = ref.watch(activeTripProvider);
  return trip == null
      ? null
      : _documentsOf(ref, trip, ref.watch(tripCountriesProvider));
});

/// Those of a trip of a group, whichever trip is open. Null if the user is not
/// on it.
final partyDocumentsProvider =
    Provider.autoDispose.family<TripDocuments?, PartyKey>((ref, key) {
  final trip = ref.watch(userTripsProvider.select((trips) =>
      trips.value?.where((t) => t.id == key.tripId).firstOrNull));
  final party = ref.watch(partyPlansProvider(key));
  if (trip == null || party == null || !party.seesAll) return null;
  return _documentsOf(
      ref,
      trip,
      countriesByDay(trip,
          stays: party.stays,
          flights: party.flights,
          activities: party.activities));
});

/// Whose documents were looked at last in Docs
class DocsTravelerNotifier extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(activeTripProvider.select((trip) => trip?.id));
    return null;
  }

  void choose(String travelerId) => state = travelerId;
}

final docsTravelerProvider =
    NotifierProvider<DocsTravelerNotifier, String?>(DocsTravelerNotifier.new);

/// Trips for which the user was asked whether to use their passport. Null
/// until it is known.
class AskedPassportNotifier extends Notifier<Set<String>?> {
  static const _key = 'trippy_passport_asked';

  @override
  Set<String>? build() {
    _load();
    return null;
  }

  Future<void> _load() async {
    var known = const <String>[];
    try {
      final bytes = await AttachmentStorage.create().getFileBytes(_key);
      if (bytes != null) known = utf8.decode(bytes).split('\n');
    } catch (_) {
      // Asked again then
    }
    if (ref.mounted) state = {...known, ...?state};
  }

  Future<void> add(String tripId) async {
    state = {...?state, tripId};
    try {
      await AttachmentStorage.create().saveFile(
          _key, Uint8List.fromList(utf8.encode(state!.join('\n'))));
    } catch (_) {
      // Holds until the app is closed
    }
  }
}

final askedPassportProvider =
    NotifierProvider<AskedPassportNotifier, Set<String>?>(
        AskedPassportNotifier.new);

// --- Opening and keeping ---

/// Opens travel documents, and keeps those of saved trips on the phone.
class TravelDocumentFiles {
  final TravelDocumentServer server;
  final DocumentVault vault;
  final TravelDocumentData data;
  const TravelDocumentFiles(this.server, this.vault, this.data);

  Future<SavedDocument?> _saved(TravelDocument d) async =>
      d.tripId == null ? null : vault.read(d.tripId!, d.id);

  /// From the server, or without a connection the copy on this phone
  Future<T> _get<T extends Object>(TravelDocument d,
      Future<T> Function() ask, T? Function(SavedDocument saved) kept) async {
    try {
      return await ask();
    } on DocumentsUnavailable {
      final saved = await _saved(d);
      final found = saved == null ? null : kept(saved);
      if (found == null) rethrow;
      return found;
    } on DocumentGone {
      if (d.tripId case final trip?) await vault.remove(trip, d.id);
      rethrow;
    }
  }

  Future<PassportSecrets> secrets(TravelDocument d) =>
      _get(d, () => server.secrets(d.id), (saved) => saved.secrets);

  Future<Uint8List> file(TravelDocument d) =>
      _get(d, () => server.file(d.id), (saved) => saved.file);

  bool get canSave => vault.canSave;

  Future<bool> isSaved(TravelDocument d) async =>
      (await vault.saved())[d.tripId]?[d.id]?.millisecondsSinceEpoch ==
      d.updatedAt.millisecondsSinceEpoch;

  /// Whether it worked
  Future<bool> save(TravelDocument d) async {
    try {
      if (await isSaved(d)) return true;
      final (secrets, file) = await (
        d.hasNumber || d.hasBirthDate
            ? server.secrets(d.id)
            : Future.value((number: null, birthDate: null)),
        d.hasFile ? server.file(d.id) : Future<Uint8List?>.value(),
      ).wait;
      await vault.save(d, (secrets: secrets, file: file));
      return true;
    } catch (e) {
      debugPrint('A travel document was not saved: ${e.runtimeType}');
      return false;
    }
  }

  /// Removes copies of documents that are gone or that the user may not see
  /// any more, and brings changed ones up to date. Without a connection,
  /// everything stays.
  Future<void> refresh(Map<String, Trip> trips, String userId) async {
    final saved = await vault.saved();
    for (final MapEntry(key: tripId, value: ids) in saved.entries) {
      try {
        final trip = trips[tripId];
        final now = trip == null ||
                documentRights(trip, userId) == DocumentRights.none
            ? null
            : await data.current(tripId,
                travelerId: documentRights(trip, userId) == DocumentRights.all
                    ? null
                    : trip.travelerIdOf(userId));
        if (now == null) {
          await vault.remove(tripId);
          continue;
        }
        for (final id in ids.keys) {
          if (now.every((d) => d.id != id)) await vault.remove(tripId, id);
        }
        for (final d in now) {
          if (ids.containsKey(d.id)) await save(d);
        }
      } catch (e) {
        debugPrint('Saved documents were not checked: ${e.runtimeType}');
      }
    }
  }
}

final travelDocumentFilesProvider = Provider<TravelDocumentFiles>((ref) =>
    TravelDocumentFiles(
      ref.watch(travelDocumentServerProvider),
      ref.watch(documentVaultProvider),
      ref.watch(travelDocumentDataProvider),
    ));

/// Checks the copies on this phone when the app starts and when the trips of
/// the user change. Something on the main screen must watch it.
final savedDocumentsCheckProvider = Provider<void>((ref) {
  final files = ref.watch(travelDocumentFilesProvider);
  if (!files.canSave) return;
  final userId = ref.watch(currentUserIdProvider);
  // Who is on which trip, not every change of a plan
  ref.watch(userTripsProvider.select((trips) => trips.value
      ?.map((t) => '${t.id} ${documentRights(t, userId).name}')
      .join('|')));
  final trips = ref.read(userTripsProvider);
  // Empty at first can also mean that they are not loaded yet
  if (!trips.hasValue || trips.value!.isEmpty) return;
  unawaited(files.refresh({for (final t in trips.value!) t.id: t}, userId));
});

// --- Leaving nothing behind ---

/// Whether everything the user changed has reached the server
Future<bool> areChangesSent() async {
  try {
    await FirebaseFirestore.instance
        .waitForPendingWrites()
        .timeout(const Duration(seconds: 4));
    return true;
  } on TimeoutException {
    return false;
  } catch (_) {
    // No database, as in the sample
    return true;
  }
}

final changesSentProvider =
    Provider<Future<bool> Function()>((ref) => areChangesSent);

/// Removes everything of the user from this device: travel documents, files,
/// and the copy of their trips. To call after signing out.
Future<void> clearDevice(ProviderContainer container) async {
  Future<void> tryTo(String what, Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('Could not clear $what: $e');
    }
  }

  await tryTo('travel documents', container.read(documentVaultProvider).clear);
  await tryTo('files', AttachmentCacheService().clearAll);
  await tryTo('trips', () async {
    final db = FirebaseFirestore.instance;
    final settings = db.settings;
    await db.terminate();
    await db.clearPersistence();
    if (kIsWeb) return;
    FirebaseFirestore.instance.settings = settings;
    container
      ..invalidate(tripRepositoryProvider)
      ..invalidate(travelDocumentDataProvider);
  });
  // The database of a browser only starts again with the page, which also
  // empties what is in memory.
  if (kIsWeb && Firebase.apps.isNotEmpty) reloadPage();
}

/// What the traveler does not know yet: people who can open their passport and
/// could not when it was put there
List<String> newReaders(TripDocuments of, String userId, TripGroup? group) {
  final mine = of.trip.travelerIdOf(userId);
  if (mine == null) return const [];
  final known = <String>{};
  var hasPassport = false;
  for (final d in of.documents) {
    if (!d.isPassport || d.travelerId != mine) continue;
    hasPassport = true;
    known.addAll(d.knownUserIds);
  }
  if (!hasPassport) return const [];
  final added =
      of.trip.documentReaders(mine).difference({...known, userId});
  return added.isEmpty ? const [] : of.trip.namesOf(added, group);
}
