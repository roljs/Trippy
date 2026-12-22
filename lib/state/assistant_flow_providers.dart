import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import 'display_providers.dart';
import 'onboarding_providers.dart';
import 'trip_providers.dart';

/// Where somebody is in connecting an assistant and trying it out.
enum AssistantStage {
  /// Sent to the store to get the app
  install,
  connect,
  connected,

  /// Asking for a test trip, and seeing it arrive
  trip,
  watch,

  /// The trip is open in the app
  planned,

  /// Asking for a change, and seeing what changed
  change,
  changed,
  finish;

  int get step => switch (this) {
        install || connect || connected => 1,
        trip || watch => 2,
        planned || change || changed || finish => 3,
      };
}

/// Kept on this device, so that it goes on where it was left.
class AssistantProgress {
  /// The id in assets/assistants.json
  final String assistant;
  final AssistantStage stage;

  /// Whether the text for the assistant was copied, or its page opened
  final bool sent;
  final DateTime since;

  /// What was there before; what is not in it is new
  final Set<String> known;
  final String? tripId;

  /// The activities before the change, see [PlanChanges.describe]
  final Map<String, String> plans;

  const AssistantProgress({
    required this.assistant,
    required this.stage,
    this.sent = false,
    required this.since,
    this.known = const {},
    this.tripId,
    this.plans = const {},
  });

  AssistantProgress sentAt(DateTime time) => AssistantProgress(
        assistant: assistant,
        stage: stage,
        sent: true,
        since: time,
        known: known,
        tripId: tripId,
        plans: plans,
      );

  static AssistantProgress? decode(String stored) {
    final map = jsonDecode(stored) as Map<String, dynamic>;
    final stage = AssistantStage.values.asNameMap()[map['stage']];
    final since = DateTime.tryParse(map['since'].toString());
    if (stage == null || since == null) return null;
    return AssistantProgress(
      assistant: map['assistant'] as String,
      stage: stage,
      sent: map['sent'] == true,
      since: since,
      known: {for (final id in map['known'] as List) id as String},
      tripId: map['tripId'] as String?,
      plans: {
        for (final MapEntry(:key, :value) in (map['plans'] as Map).entries)
          key as String: value as String,
      },
    );
  }

  String encode() => jsonEncode({
        'assistant': assistant,
        'stage': stage.name,
        'sent': sent,
        'since': since.toIso8601String(),
        'known': [...known],
        'tripId': tripId,
        'plans': plans,
      });
}

class AssistantProgressNotifier
    extends DeviceChoiceNotifier<AssistantProgress?> {
  @override
  String get storageKey => 'trippy_assistant_flow';
  @override
  AssistantProgress? get initial => null;
  @override
  AssistantProgress? decode(String stored) => AssistantProgress.decode(stored);
  @override
  String? encode(AssistantProgress? value) => value?.encode();

  /// Goes on with [stage]. What was there until now is no longer new.
  Future<void> go(AssistantStage stage,
      {String? assistant,
      Set<String> known = const {},
      String? tripId,
      Map<String, String> plans = const {}}) async {
    final who = assistant ?? state?.assistant;
    if (who == null) return;
    await choose(AssistantProgress(
      assistant: who,
      stage: stage,
      since: DateTime.now(),
      known: known,
      tripId: tripId ?? state?.tripId,
      plans: plans,
    ));
  }

  Future<void> sent() async {
    if (state case final now?) await choose(now.sentAt(DateTime.now()));
  }

  /// Done, or not wanted any more
  Future<void> end() => choose(null);
}

/// How many test trips were asked for on this device, so that each gets a
/// name of its own
class TestTripsAskedNotifier extends DeviceChoiceNotifier<int> {
  @override
  String get storageKey => 'trippy_test_trips_asked';
  @override
  int get initial => 0;
  @override
  int? decode(String stored) => int.tryParse(stored);
  @override
  String? encode(int value) => '$value';
}

final testTripsAskedProvider =
    NotifierProvider<TestTripsAskedNotifier, int>(TestTripsAskedNotifier.new);

final assistantProgressProvider =
    NotifierProvider<AssistantProgressNotifier, AssistantProgress?>(
        AssistantProgressNotifier.new);

/// Opens the flow as soon as the app is there to show it, such as for the
/// address `/connect` on a computer.
class PendingAssistantFlowNotifier extends Notifier<bool> {
  @override
  bool build() => isConnectAddress(Uri.base);

  void open() => state = true;
  void clear() => state = false;
}

bool isConnectAddress(Uri uri) =>
    uri.scheme.startsWith('http') &&
    uri.pathSegments.where((s) => s.isNotEmpty).join('/') == 'connect';

final pendingAssistantFlowProvider =
    NotifierProvider<PendingAssistantFlowNotifier, bool>(
        PendingAssistantFlowNotifier.new);

/// Everything that can use the account: assistants, and keys that were used.
/// Null until it is known.
final connectionsProvider =
    Provider.autoDispose<List<ConnectedAssistant>?>((ref) {
  final assistants = ref.watch(connectedAssistantsProvider).value;
  if (assistants == null) return null;
  return [
    ...assistants,
    for (final key
        in ref.watch(accessKeysProvider).value ??
            const <ConnectedAssistant>[])
      if (key.lastUsedAt != null) key,
  ];
});

typedef TripPlans = ({
  List<Activity> activities,
  List<Stay> stays,
  List<Flight> flights
});

/// The plans of any trip, as they arrive
final plansOfTripProvider =
    Provider.autoDispose.family<TripPlans, String>((ref, tripId) => (
          activities: ref.watch(_activitiesOfTrip(tripId)).value ?? const [],
          stays: ref.watch(_staysOfTrip(tripId)).value ?? const [],
          flights: ref.watch(_flightsOfTrip(tripId)).value ?? const [],
        ));

final _activitiesOfTrip = StreamProvider.autoDispose.family<List<Activity>,
        String>(
    (ref, id) => ref.watch(tripRepositoryProvider).watchActivities(id));
final _staysOfTrip = StreamProvider.autoDispose.family<List<Stay>, String>(
    (ref, id) => ref.watch(tripRepositoryProvider).watchStays(id));
final _flightsOfTrip = StreamProvider.autoDispose.family<List<Flight>, String>(
    (ref, id) => ref.watch(tripRepositoryProvider).watchFlights(id));

/// What an assistant changed since [describe] was called.
class PlanChanges {
  final int moved, replaced, added, removed;

  /// The activities to point out
  final Set<String> ids;
  final DateTime? firstDay;

  const PlanChanges._(this.moved, this.replaced, this.added, this.removed,
      this.ids, this.firstDay);

  static String _describe(Activity a) =>
      '${a.date.toIso8601String().substring(0, 10)}|${a.startTime}|'
      '${a.endTime ?? ''}|${a.title}';

  static Map<String, String> describe(Iterable<Activity> activities) =>
      {for (final a in activities) a.id: _describe(a)};

  factory PlanChanges.between(
      Map<String, String> before, List<Activity> now) {
    var moved = 0, renamed = 0, created = 0;
    final ids = <String>{};
    DateTime? firstDay;
    for (final a in now) {
      final old = before[a.id];
      final text = _describe(a);
      if (old == text) continue;
      if (old == null) {
        created++;
      } else if (old.split('|').skip(3).join('|') != a.title) {
        renamed++;
      } else {
        moved++;
      }
      ids.add(a.id);
      if (firstDay == null || a.date.isBefore(firstDay)) firstDay = a.date;
    }
    final here = {for (final a in now) a.id};
    final gone = before.keys.where((id) => !here.contains(id)).length;
    final swapped = created < gone ? created : gone;
    return PlanChanges._(moved, renamed + swapped, created - swapped,
        gone - swapped, ids, firstDay);
  }

  bool get isEmpty => moved + replaced + added + removed == 0;

  @override
  String toString() => [
        if (moved > 0) '$moved moved',
        if (replaced > 0) '$replaced replaced',
        if (added > 0) '$added added',
        if (removed > 0) '$removed removed',
      ].join(', ');
}

/// What changed in the test trip since the request for it, while it is shown
final assistantChangesProvider = Provider.autoDispose<PlanChanges?>((ref) {
  final progress = ref.watch(assistantProgressProvider);
  final tripId = progress?.tripId;
  if (tripId == null ||
      (progress!.stage != AssistantStage.change &&
          progress.stage != AssistantStage.changed)) {
    return null;
  }
  if (progress.plans.isEmpty) return null;
  final plans = ref.watch(_activitiesOfTrip(tripId)).value;
  return plans == null ? null : PlanChanges.between(progress.plans, plans);
});
