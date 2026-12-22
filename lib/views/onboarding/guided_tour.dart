import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/attachment_upload_helper.dart';
import '../../models/models.dart';
import '../../services/auth/auth_service.dart';
import '../../services/offline/attachment_cache_service.dart';
import '../../state/assistant_flow_providers.dart';
import '../../state/display_providers.dart';
import '../../state/guided_tour_providers.dart';
import '../../state/onboarding_providers.dart';
import '../../state/photo_hub_providers.dart';
import '../../state/trip_providers.dart';
import '../common/app_nav_scaffold.dart';
import '../ui/ui.dart';
import 'flow_parts.dart';
import 'sample_trip.dart';

/// Learning by hand: five small tasks in the real app with a sample trip.
abstract final class GuidedTour {
  static void start(BuildContext context, WidgetRef ref) {
    ref.read(welcomeTourCompletedProvider.notifier).setCompleted(true);
    ref.read(guidedTourProvider.notifier).start();
  }
}

extension on TourTask {
  (IconData, String) get look => switch (this) {
        TourTask.booking => (
            Icons.account_balance_wallet_outlined,
            'Find tonight\'s hotel booking'
          ),
        TourTask.dinner => (Icons.restaurant_rounded, 'Plan a dinner'),
        TourTask.flight => (
            Icons.flight_rounded,
            'Add a flight with its boarding pass'
          ),
        TourTask.invite => (
            Icons.luggage_outlined,
            'Switch trips and invite someone'
          ),
        TourTask.group => (
            Icons.groups_outlined,
            'Join friends in a group'
          ),
      };

  /// What was learned
  String get lesson => switch (this) {
        TourTask.booking => 'Code and picture, even without a connection',
        TourTask.dinner => 'Hold a plan to move it, pull its lower edge to '
            'make it longer',
        TourTask.flight => 'The boarding pass is now in the wallet too',
        TourTask.invite => 'A link or a code brings people into your trip',
        TourTask.group => 'Everyone keeps their own trip and chooses what to '
            'share',
      };
}

class _NoAccount extends AuthService {
  @override
  Null get currentUser => null;
  @override
  Stream<Never> get authStateChanges => const Stream.empty();
  @override
  Future<Null> signInWithGoogle() async => null;
  @override
  Future<Null> signInAnonymously() async => null;
  @override
  Future<void> signOut() async {}
}

class _NoPhotos extends IncomingPhotosNotifier {
  @override
  List<XFile> build() => const [];
}

class _NoInvite extends PendingGroupInviteCodeNotifier {
  @override
  String? build() => null;
}

class _NoFlow extends PendingAssistantFlowNotifier {
  @override
  bool build() => false;
}

/// The task that is being done, and what was there when it began
typedef _Current = ({
  TourTask task,
  Set<String> activities,
  Set<String> flights,
  String? trip
});

class _CurrentTask extends Notifier<_Current?> {
  @override
  _Current? build() => null;

  Future<void> begin(TourTask task) async {
    ref.read(tourPlacesProvider.notifier).clear();
    ref.read(activeTripIdProvider.notifier).selectTrip(sampleTripId);
    final repo = ref.read(tripRepositoryProvider);
    final activities = await repo.getActivities(sampleTripId);
    final flights = await repo.getFlights(sampleTripId);
    state = (
      task: task,
      activities: {for (final a in activities) a.id},
      flights: {for (final f in flights) f.id},
      trip: sampleTripId,
    );
  }

  void end() => state = null;
}

final _currentTaskProvider =
    NotifierProvider<_CurrentTask, _Current?>(_CurrentTask.new);

/// What to do next in the current task; null when it is done
final _hintProvider = Provider<String?>((ref) {
  final now = ref.watch(_currentTaskProvider);
  if (now == null) return null;
  final places = ref.watch(tourPlacesProvider);
  switch (now.task) {
    case TourTask.booking:
      if (places.contains(TourPlace.document)) return null;
      return places.contains(TourPlace.wallet)
          ? 'Open the booking of Alfama House'
          : 'Tap the wallet at the top';
    case TourTask.dinner:
      final plans = ref.watch(activeTripActivitiesProvider).value ?? const [];
      return plans.any((a) => !now.activities.contains(a.id))
          ? null
          : 'Tap Add, choose Activity, give it a name and save';
    case TourTask.flight:
      final added = [
        for (final f in ref.watch(activeTripFlightsProvider).value ??
            const <Flight>[])
          if (!now.flights.contains(f.id)) f,
      ];
      if (added.any((f) => f.attachments.isNotEmpty)) return null;
      return added.isEmpty
          ? 'Tap Add, choose Flight, type an airline and save'
          : 'Open the new flight, go to Docs and tap Upload. You get a '
              'sample.';
    case TourTask.invite:
      final switched = ref.watch(activeTripIdProvider) != now.trip;
      if (!switched) {
        return 'Tap the trip\'s name at the top and pick the other one';
      }
      return places.contains(TourPlace.invite)
          ? null
          : 'Now tap the three dots at the top, then Invite people';
    case TourTask.group:
      final joined = (ref.watch(userTripsProvider).value ?? const <Trip>[])
          .any((trip) => trip.groupId != null);
      return joined
          ? null
          : 'Tap Join with a code, type $sampleGroupCode and follow the steps';
  }
});

/// The app with the sample trip instead of the user's data. Nothing done in it
/// reaches the account.
class GuidedTourApp extends ConsumerStatefulWidget {
  const GuidedTourApp({super.key});

  @override
  ConsumerState<GuidedTourApp> createState() => _GuidedTourAppState();
}

class _GuidedTourAppState extends ConsumerState<GuidedTourApp> {
  final _navigator = GlobalKey<NavigatorState>();
  ProviderContainer? _sample;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    final repo = await sampleTrips(DateTime.now());
    final files = AttachmentCacheService();
    try {
      for (final MapEntry(key: url, value: bytes)
          in (await sampleDocuments()).entries) {
        await files.cacheBytesDirectly(url, bytes);
      }
    } catch (e) {
      // The tasks work without the pictures
      debugPrint('Could not draw the sample documents: $e');
    }
    if (!mounted) return;
    AttachmentUploadHelper.uploadOverride = () async => sampleBoardingPass;
    setState(() => _sample = ProviderContainer(overrides: [
          isSampleProvider.overrideWithValue(true),
          tripRepositoryProvider.overrideWithValue(repo),
          authServiceProvider.overrideWithValue(_NoAccount()),
          currentUserIdProvider.overrideWithValue(sampleUserId),
          incomingPhotosProvider.overrideWith(_NoPhotos.new),
          pendingGroupInviteCodeProvider.overrideWith(_NoInvite.new),
          pendingAssistantFlowProvider.overrideWith(_NoFlow.new),
        ]));
  }

  @override
  void dispose() {
    if (_sample != null) {
      AttachmentUploadHelper.uploadOverride = null;
      final files = AttachmentCacheService();
      for (final url in [sampleBooking, sampleBoardingPass]) {
        files.removeCached(url).ignore();
      }
    }
    // After the widgets that use it are gone
    final sample = _sample;
    if (sample != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => sample.dispose());
    }
    super.dispose();
  }

  void _end({bool connect = false}) {
    if (connect) ref.read(pendingAssistantFlowProvider.notifier).open();
    ref.read(guidedTourProvider.notifier).end();
  }

  Future<void> _begin(TourTask task) async {
    final sample = _sample!;
    await sample.read(_currentTaskProvider.notifier).begin(task);
    if (!mounted) return;
    final places = sample.read(navigationProvider.notifier);
    final today = DateUtils.dateOnly(DateTime.now());
    switch (task) {
      case TourTask.booking || TourTask.invite:
        places.openDay(today);
      case TourTask.dinner:
        places.openDay(DateTime(today.year, today.month, today.day + 1));
      case TourTask.flight:
        places.openPlans(PlansSection.flights);
      case TourTask.group:
        sample.read(tripsSectionProvider.notifier).open(TripsSection.groups);
        places.openTrips();
    }
    _navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const AppNavScaffold()));
  }

  void _backToList() {
    _navigator.currentState!.popUntil((route) => route.isFirst);
    _sample!.read(_currentTaskProvider.notifier).end();
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(themeModeProvider);
    final sample = _sample;
    if (sample == null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        home: const Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }
    return UncontrolledProviderScope(
      container: sample,
      child: MaterialApp(
        key: const ValueKey('guided_tour'),
        navigatorKey: _navigator,
        title: 'Trippy',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        builder: (context, child) =>
            _WithCoach(onNext: _backToList, child: child!),
        home: _TourList(onBegin: _begin, onEnd: _end),
      ),
    );
  }
}

/// The app, with the hint in its own place below it, where it covers nothing
class _WithCoach extends ConsumerWidget {
  final VoidCallback onNext;
  final Widget child;
  const _WithCoach({required this.onNext, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(_currentTaskProvider);
    final hint = ref.watch(_hintProvider);
    // The task counts as soon as nothing is left to do
    ref.listen(_hintProvider, (_, next) {
      final task = ref.read(_currentTaskProvider)?.task;
      if (next == null && task != null) {
        ref
            .read(tourTasksProvider.notifier)
            .choose({...ref.read(tourTasksProvider), task});
      }
    });
    final done = ref.watch(tourTasksProvider);
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final shown = now != null && !typing;
    return ColoredBox(
      color: context.tide.background,
      child: Column(children: [
        Expanded(
          child: MediaQuery.removePadding(
              context: context, removeBottom: shown, child: child),
        ),
        if (shown)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(TideSpace.s2),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: hint == null
                      ? CoachCard(
                          key: const ValueKey('tour_done'),
                          step: '${{...done, now.task}.length} of '
                              '${TourTask.values.length} done',
                          title: now.task.lesson,
                          action: FilledButton(
                            key: const ValueKey('tour_next'),
                            onPressed: onNext,
                            child: const Text('Next'),
                          ),
                        )
                      : CoachCard(
                          key: const ValueKey('tour_hint'),
                          step: now.task.look.$2,
                          title: hint,
                          action: TextButton(
                            key: const ValueKey('tour_stop'),
                            onPressed: onNext,
                            child: const Text('Stop'),
                          ),
                        ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _TourList extends ConsumerWidget {
  final ValueChanged<TourTask> onBegin;
  final void Function({bool connect}) onEnd;
  const _TourList({required this.onBegin, required this.onEnd});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = ref.watch(tourTasksProvider);
    const all = TourTask.values;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) onEnd();
      },
      child: PageFrame(
        key: const ValueKey('tour_list'),
        title: 'Show me around',
        subtitle: '${done.length} of ${all.length} done',
        footer: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                key: const ValueKey('tour_finish'),
                onPressed: onEnd,
                child: const Text('Finish'),
              ),
            ),
          ),
        ),
        body: PageList(maxWidth: 520, children: [
          StepsBar(done.length, all.length),
          Text(
              done.isEmpty
                  ? 'Try it with a sample trip'
                  : done.length == all.length
                      ? 'That\'s all. Well done!'
                      : 'Nice. What next?',
              style: TideText.title),
          Text(
              'Do as many as you like, in any order. Nothing you do here '
              'touches your own trips.',
              style: TideText.body.copyWith(color: context.tide.inkMuted)),
          RowBlock(children: [
            for (final task in all)
              RowEntry(
                key: ValueKey('tour_task_${task.name}'),
                leading: Icon(
                    done.contains(task) ? Icons.check_rounded : task.look.$1,
                    size: 22,
                    color: done.contains(task)
                        ? context.tide.primary
                        : context.tide.ink),
                title: task.look.$2,
                subtitle: done.contains(task) ? 'Done' : null,
                onTap: () => onBegin(task),
              ),
          ]),
          if (done.isNotEmpty)
            TintPanel(
              icon: Icons.smart_toy_outlined,
              title: 'Then let your AI do the work',
              children: [
                const Text('Everything you just did, your assistant can do '
                    'too.'),
                FilledButton(
                  key: const ValueKey('tour_connect'),
                  onPressed: () => onEnd(connect: true),
                  child: const Text('Connect my AI'),
                ),
              ],
            ),
        ]),
      ),
    );
  }
}
