import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../core/utils/code_generator.dart';
import '../core/utils/traveler_list.dart';
import '../data/repositories/trip_repository.dart';
import '../models/models.dart';
import '../services/offline/attachment_storage/attachment_storage_platform.dart';
import 'group_trip_providers.dart';
import 'trip_providers.dart';

export '../core/utils/invite_text.dart';

/// Emails by trip and traveler. Only coordinators can read them.
final travelerEmailsProvider = StreamProvider.autoDispose
    .family<Map<String, Map<String, String>>, String>((ref, groupId) =>
        ref.watch(tripRepositoryProvider).watchTravelerEmails(groupId));

/// Invitations of a trip that nobody used yet, by traveler
final openInvitesProvider = StreamProvider.autoDispose
    .family<Map<String, OpenInvite>, String>((ref, tripId) =>
        ref.watch(tripRepositoryProvider).watchOpenInvites(tripId));

/// What a personal invitation may show to whoever has its code
final personalInviteProvider = FutureProvider.autoDispose
    .family<PersonalInvite?, String>((ref, code) =>
        ref.watch(tripRepositoryProvider).getPersonalInvite(code));

/// Opens a new email in the mail app of the user. False if there is none.
final emailOpenerProvider = Provider<
    Future<bool> Function(
        {String? to,
        required String subject,
        required String body})>((ref) => ({to, required subject, required body}) {
      final query = 'subject=${Uri.encodeComponent(subject)}'
          '&body=${Uri.encodeComponent(body)}';
      return launchUrl(
          Uri.parse('mailto:${Uri.encodeComponent(to ?? '')}?$query'));
    });

/// The name others know the user by, or empty
String ownName(WidgetRef ref) {
  try {
    return ref.read(authServiceProvider).currentUser?.displayName?.trim() ?? '';
  } catch (_) {
    // No sign-in service, such as in tests
    return '';
  }
}

/// The trips of [group] that [userId] coordinates, in the order of the group
List<Trip> coordinatedTrips(TripGroup group, List<Trip> trips, String userId) {
  final byId = {
    for (final trip in trips)
      if (trip.isCoordinatedBy(userId)) trip.id: trip,
  };
  return [for (final party in group.sortedParties) ?byId[party.tripId]];
}

// --- Creating ---

/// A trip that is about to be created. Its IDs stay the same when it is tried
/// again, so that no second one appears.
class TravelerDraft {
  final String tripId;
  final List<Traveler> travelers;
  final Map<String, String> emails;

  TravelerDraft._(this.tripId, this.travelers, this.emails);

  factory TravelerDraft.of(List<Person> people) {
    final travelers = [
      for (final p in people)
        Traveler(id: newTravelerId(), name: p.name),
    ];
    return TravelerDraft._(const Uuid().v4(), travelers, {
      for (final (i, p) in people.indexed)
        travelers[i].id: ?p.email,
    });
  }

  String get name => joinNames([for (final t in travelers) t.name]);
  String get emailText => emails.values.join(', ');
}

/// Creates the trips one after the other and calls [onCreated] for each.
/// Throws at the first that fails; trying again with those left is safe.
Future<void> createTravelerTrips(
  TripRepository repo,
  TripGroup group,
  List<TravelerDraft> drafts, {
  required void Function(TravelerDraft) onCreated,
}) async {
  var position = group.partyTrips.length;
  for (final draft in [...drafts]) {
    final now = DateTime.now();
    await repo
        .addCoordinatedTrip(
          groupId: group.id,
          trip: Trip(
            id: draft.tripId,
            title: group.title,
            destination: group.destination,
            startDate: group.startDate,
            endDate: group.endDate,
            ownerId: group.effectiveOwnerUserId,
            inviteCode: CodeGenerator.generateInviteCode(prefix: 'TRP'),
            members: {group.effectiveOwnerUserId: MemberRole.owner},
            travelers: draft.travelers,
            createdAt: now,
            updatedAt: now,
          ),
          partyName: draft.name,
          partyColorHex:
              kGroupPartyColorPalette[position++ % kGroupPartyColorPalette.length],
          emails: draft.emails,
        )
        .timeout(const Duration(seconds: 20));
    onCreated(draft);
  }
}

// --- Inviting ---

/// The code [traveler] joins [trip] with: the one they were invited with, or a
/// new one if that ran out.
Future<String> codeForTraveler(TripRepository repo, TripGroup group, Trip trip,
    Traveler traveler, OpenInvite? open,
    {required String userId}) async {
  if (open != null && !open.isExpired(DateTime.now())) return open.code;
  final code = CodeGenerator.generateInviteCode(prefix: 'TRP');
  await repo
      .inviteTraveler(PersonalInvite(
        code: code,
        tripId: trip.id,
        travelerId: traveler.id,
        travelerName: traveler.name,
        title: trip.title,
        startDate: trip.startDate,
        endDate: trip.endDate,
        groupId: group.id,
        createdBy: userId,
        coordinatorNames: group.coordinatorNames,
        createdAt: DateTime.now(),
      ))
      .timeout(const Duration(seconds: 20));
  return code;
}

// --- Who can see my trip ---

/// Coordinators the traveler already knows about, by trip. Someone added later
/// is announced once.
class KnownCoordinatorsNotifier extends Notifier<Map<String, Set<String>>?> {
  static const _storageKey = 'trippy_known_coordinators';

  @override
  Map<String, Set<String>>? build() {
    _load();
    return null;
  }

  Future<void> _load() async {
    var known = <String, Set<String>>{};
    try {
      final bytes = await AttachmentStorage.create().getFileBytes(_storageKey);
      if (bytes != null) {
        known = {
          for (final e in (jsonDecode(utf8.decode(bytes)) as Map).entries)
            '${e.key}': {for (final id in e.value as List) '$id'},
        };
      }
    } catch (_) {
      // Then they are announced again
    }
    if (ref.mounted) state = {...known, ...?state};
  }

  void know(String tripId, Iterable<String> coordinatorIds) {
    state = {...?state, tripId: coordinatorIds.toSet()};
    AttachmentStorage.create()
        .saveFile(
            _storageKey,
            Uint8List.fromList(utf8.encode(jsonEncode({
              for (final e in state!.entries) e.key: e.value.toList(),
            }))))
        .catchError((_) => null);
  }
}

final knownCoordinatorsProvider =
    NotifierProvider<KnownCoordinatorsNotifier, Map<String, Set<String>>?>(
        KnownCoordinatorsNotifier.new);

/// Coordinators of the open trip that its traveler has not been told about
final newCoordinatorsProvider = Provider<List<String>>((ref) {
  final trip = ref.watch(activeTripProvider);
  final group = ref.watch(activeGroupProvider).value;
  final userId = ref.watch(currentUserIdProvider);
  final known = ref.watch(knownCoordinatorsProvider);
  if (trip == null ||
      group == null ||
      known == null ||
      !trip.isCoordinated ||
      trip.isCoordinatedBy(userId)) {
    return const [];
  }
  final seen = known[trip.id];
  return [
    for (final id in trip.coordinatorIds)
      if (seen != null
          ? !seen.contains(id)
          // On a new device: only those who are new for everyone
          : !group.isOwnedBy(id) &&
              DateTime.now()
                      .difference(
                          group.coordinators[id]?.joinedAt ?? DateTime(2000))
                      .inDays <
                  14)
        id,
  ];
});

String newTravelerId() => 'p_${const Uuid().v4().substring(0, 8)}';
