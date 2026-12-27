import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/countries.dart';
import '../../models/access_request.dart';
import '../../models/models.dart';
import '../../state/confirm_providers.dart';
import '../../state/dissolved_group_cleanup.dart';
import '../../state/travel_documents.dart';
import '../../state/trip_providers.dart';
import '../auth/sign_in_screen.dart';
import '../coordination/co_managers_screen.dart';
import '../dashboard/group_trip_dialogs.dart';
import '../ui/ui.dart';
import 'hero_page.dart';

/// Asks the user to confirm a change that an assistant prepared. What it says
/// comes from the trip and the group themselves, never from the assistant.
class ConfirmAccessScreen extends ConsumerStatefulWidget {
  const ConfirmAccessScreen({super.key});

  @override
  ConsumerState<ConfirmAccessScreen> createState() =>
      _ConfirmAccessScreenState();
}

typedef _Question = ({
  String title,
  String text,
  String action,
  bool destructive,
  String done,
});

class _ConfirmAccessScreenState extends ConsumerState<ConfirmAccessScreen> {
  bool _busy = false;
  String? _problem;
  String? _done;

  /// The link works once, but the change may need a second attempt.
  bool _isUsed = false;

  @override
  Widget build(BuildContext context) {
    ref.watch(authStateChangesProvider);
    final user = ref.watch(authServiceProvider).currentUser;
    if (user == null || user.isAnonymous) {
      return const SignInScreen(
        title: 'Confirm a change in Trippy',
        text: 'Your assistant prepared a change. Sign in to see what it is. '
            'Nothing was changed yet.',
        allowsGuests: false,
      );
    }
    if (_done case final done?) {
      return HeroPage(
        key: const ValueKey('confirm_done'),
        scene: TripScene.road,
        title: done,
        footer: [_open('Open Trippy', isMain: true)],
        children: const [HeroText('Your assistant sees it when it asks next.')],
      );
    }
    final asked = ref.watch(askedChangeProvider);
    if (asked.isLoading) {
      return const HeroPage(
        scene: TripScene.road,
        title: 'Getting the change',
        footer: [],
        children: [LinearProgressIndicator()],
      );
    }
    if (asked.hasError) {
      return HeroPage(
        key: const ValueKey('confirm_failed'),
        scene: TripScene.road,
        title: 'The change couldn\'t be loaded',
        footer: [
          FilledButton(
            key: const ValueKey('confirm_retry'),
            onPressed: () => ref.invalidate(askedChangeProvider),
            child: const Text('Try again'),
          ),
          _open('Open Trippy'),
        ],
        children: const [
          HeroText('Check your connection, then try again. Nothing was '
              'changed.'),
        ],
      );
    }
    final change = asked.value;
    final question = change == null ? null : _questionOf(change, user.uid);
    if (change == null || question == null) {
      return HeroPage(
        key: const ValueKey('confirm_ended'),
        scene: TripScene.road,
        title: change == null
            ? 'This link doesn\'t work any more'
            : 'This can\'t be changed any more',
        footer: [_open('Open Trippy', isMain: true)],
        children: [
          HeroText(change == null
              ? 'It works once, for one hour, and only for the account whose '
                  'assistant made it. You are signed in as ${user.email}.'
              : 'The trip or the group is different now, or the change was '
                  'made already.'),
        ],
      );
    }
    return HeroPage(
      key: const ValueKey('confirm_screen'),
      scene: TripScene.road,
      lowPicture: true,
      title: question.title,
      footer: [
        if (_problem case final problem?)
          Semantics(
            liveRegion: true,
            child: NoteBanner(
                icon: Icons.error_outline_rounded,
                tone: NoteTone.bad,
                title: problem),
          ),
        if (question.destructive && !_busy)
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey('confirm_yes'),
              style: dangerButton(context),
              onPressed: () => _confirm(change, question),
              child: Text(question.action),
            ),
          )
        else
          BusyButton(
            key: const ValueKey('confirm_yes'),
            label: question.action,
            busyLabel: 'Changing it',
            busy: _busy,
            onPressed: () => _confirm(change, question),
          ),
        _open('Don\'t change anything'),
      ],
      children: [
        HeroText(question.text),
        const NoteBanner(
          icon: Icons.info_outline_rounded,
          title: 'Your assistant prepared this',
          text: 'Confirm it only if you asked for it.',
        ),
      ],
    );
  }

  Widget _open(String label, {bool isMain = false}) {
    void leave() => ref.read(pendingConfirmProvider.notifier).clear();
    return isMain
        ? FilledButton(
            key: const ValueKey('confirm_leave'),
            onPressed: leave,
            child: Text(label))
        : TextButton(
            key: const ValueKey('confirm_leave'),
            onPressed: _busy ? null : leave,
            child: Text(label));
  }

  /// Null if the user can't do this, or not any more
  _Question? _questionOf(AskedChange change, String me) {
    final (:request, :group, :trip, :passport) = change;
    bool mayGroup(GroupAction action) =>
        group != null && !group.isDissolved && group.can(me, action);
    bool mayTrip(TripAction action) => trip != null && trip.can(me, action);
    switch (request.action) {
      case AccessAction.appointCoManager:
        if (!mayGroup(GroupAction.appointCoordinators)) return null;
        return (
          title: 'Add a co-manager to ${group!.title}?',
          text: 'They get to see and change every trip you coordinate in this '
              'group, private plans and documents too. You choose who gets '
              'the invitation.',
          action: 'Choose the person',
          destructive: false,
          done: 'You can close this page',
        );
      case AccessAction.handOverGroup:
        final to = request.userId;
        if (!mayGroup(GroupAction.transfer) ||
            to == null ||
            to == me ||
            !group!.isCoordinator(to)) {
          return null;
        }
        final name = group.coordinatorName(to);
        return (
          title: 'Hand over ${group.title} to $name?',
          text: '$name gets the group and the trips you made for travelers, '
              'and can remove you. Trips that travelers own stay theirs. You '
              'stay a co-manager.',
          action: 'Hand over',
          destructive: false,
          done: '$name owns ${group.title} now',
        );
      case AccessAction.deleteGroup:
        if (!mayGroup(GroupAction.delete)) return null;
        return (
          title: 'Delete ${group!.title}?',
          text: deleteGroupText(group, me),
          action: 'Delete group',
          destructive: true,
          done: '${group.title} was deleted',
        );
      case AccessAction.allowCoordination:
        if (!mayTrip(TripAction.allowCoordination) || group == null) {
          return null;
        }
        final names = joinNames(group.coordinatorNames);
        return (
          title: 'Let $names manage ${trip!.titleFor(me)}?',
          text: '$names and later co-managers can see and change everything '
              'on this trip, private plans and documents too. You can end '
              'this at any time in the group.',
          action: 'Allow it',
          destructive: false,
          done: 'Your trip is managed for you now',
        );
      case AccessAction.makeTravelerOwner:
        final person = trip?.travelers
            .where((t) => t.id == trip.travelerUserIds[request.userId])
            .firstOrNull;
        if (!mayTrip(TripAction.makeTravelerOwner) || person == null) {
          return null;
        }
        return (
          title: 'Make ${person.name} the owner?',
          text: '${trip!.titleFor(me)} then belongs to ${person.name}. You '
              'keep coordinating it until ${person.name} ends that, and only '
              '${person.name} can delete it.',
          action: 'Make owner',
          destructive: false,
          done: '${person.name} owns the trip now',
        );
      case AccessAction.deleteTrip:
        if (!mayTrip(TripAction.delete)) return null;
        return (
          title: 'Delete ${trip!.titleFor(me)}?',
          text: 'Its flights, stays, activities, notes and documents are '
              'deleted for everyone on the trip. This can\'t be undone.',
          action: 'Delete trip',
          destructive: true,
          done: '${trip.titleFor(me)} was deleted',
        );
      case AccessAction.usePassport:
        final person = trip?.documentTravelers
            .where((t) => t.id == request.travelerId)
            .firstOrNull;
        if (!mayTrip(TripAction.editPlans) ||
            passport == null ||
            person == null) {
          return null;
        }
        final others = trip!.namesOf(
            trip.documentReaders(person.id).where((id) => id != me), group);
        final where = switch (request.countries) {
          null => 'the whole trip',
          final codes => joinNames([for (final c in codes) Country.nameOf(c)]),
        };
        return (
          title: 'Use your ${passport.name} in ${trip.titleFor(me)}?',
          text: 'It is for ${person.name} in $where. '
              '${others.isEmpty ? 'Only you can open it there' : '${joinNames(others)} can then open it, with its number and picture'}. '
              'You can remove it from the trip at any time.',
          action: 'Use passport',
          destructive: false,
          done: 'The passport is in the trip now',
        );
    }
  }

  Future<void> _confirm(AskedChange change, _Question question) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final repo = ref.read(tripRepositoryProvider);
    final (:request, :group, :trip, :passport) = change;
    try {
      if (!_isUsed) {
        final idToken =
            await ref.read(authServiceProvider).currentUser?.getIdToken();
        final still = idToken == null
            ? null
            : await ref.read(accessRequestServiceProvider).open(
                ref.read(pendingConfirmProvider)!,
                idToken: idToken,
                use: true);
        if (!mounted) return;
        if (still == null) {
          ref.invalidate(askedChangeProvider);
          setState(() => _busy = false);
          return;
        }
        _isUsed = true;
      }
      switch (request.action) {
        case AccessAction.appointCoManager:
          if (!mounted) return;
          setState(() => _busy = false);
          await InviteCoManagerSheet.show(context, group!);
        case AccessAction.handOverGroup:
          await repo.transferGroupOwnership(group!.id, request.userId!);
        case AccessAction.deleteGroup:
          await ref
              .read(dissolvedGroupCleanupProvider.notifier)
              .deleteOwnedGroup(group!.id);
        case AccessAction.allowCoordination:
          await repo.allowCoordination(trip!.id);
        case AccessAction.makeTravelerOwner:
          await repo.makeTravelerOwner(trip!.id, request.userId!);
        case AccessAction.deleteTrip:
          await repo.deleteTrip(trip!.id);
        case AccessAction.usePassport:
          await ref.read(travelDocumentServerProvider).use(
              passport!.id, trip!.id,
              travelerId: request.travelerId!, countries: request.countries);
      }
      if (mounted) setState(() => _done = question.done);
    } catch (e) {
      debugPrint('A confirmed change failed: ${e.runtimeType}');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _problem = 'It couldn\'t be changed. Check your connection, then try '
            'again.';
      });
    }
  }
}
