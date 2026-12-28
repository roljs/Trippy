import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/date_formatters.dart';
import '../../data/repositories/firestore_trip_repository.dart';
import '../../models/models.dart';
import '../../services/auth/auth_service.dart';
import '../../services/export_import/file_upload_helper.dart';
import '../../services/export_import/trip_export_service.dart';
import '../../state/onboarding_providers.dart';
import '../../state/travel_wallet_providers.dart';
import '../../state/trip_providers.dart';
import '../../state/waiting_invite.dart';
import '../auth/sign_in_screen.dart';
import '../common/user_account_button.dart';
import '../coordination/personal_invite_screen.dart';
import '../ui/ui.dart';
import 'group_trip_dialogs.dart';

/// Saves [trip] as a file.
Future<void> exportTrip(BuildContext context, WidgetRef ref, Trip trip) =>
    _export(context, () async {
      final bundle = await TripExportService.exportSingleTrip(
          ref.read(tripRepositoryProvider), trip.id);
      if (bundle == null) throw StateError('No trip');
      TripExportService.downloadSingleTrip(bundle);
      return ('${trip.title} exported', bundle.toJson(pretty: true));
    });

/// Saves all trips as one file.
Future<void> exportAllTrips(BuildContext context, WidgetRef ref) =>
    _export(context, () async {
      final all = await TripExportService.exportAllTrips(
          ref.read(tripRepositoryProvider), ref.read(currentUserIdProvider));
      TripExportService.downloadAllTrips(all);
      final count = all.trips.length;
      return (
        count == 1 ? '1 trip exported' : '$count trips exported',
        all.toJson(pretty: true)
      );
    });

Future<void> _export(BuildContext context,
    Future<(String, String)> Function() export) async {
  try {
    final (done, json) = await export();
    if (!context.mounted) return;
    showMessage(context, '$done. Travel documents are not included.',
        action: 'Copy',
        onAction: () => Clipboard.setData(ClipboardData(text: json)));
  } catch (e) {
    debugPrint('Could not export: $e');
    if (context.mounted) {
      showMessage(
          context, 'The export didn\'t work. Check your connection.');
    }
  }
}

/// Joins a trip or group with its code, or the link that carries it. Joining
/// needs an account; a guest signs in on the way and keeps the code.
/// Without a connection the code waits, and is looked up once back online.
class JoinTripSheet extends ConsumerStatefulWidget {
  final String? code;

  /// Goes on by itself once the code is found, as after following a link
  final bool goesOn;

  const JoinTripSheet({super.key, this.code, this.goesOn = false});

  /// Done once joined or closed. A group code goes on to choosing the trip.
  static Future<void> show(BuildContext context,
      {String? code, bool goesOn = false}) async {
    final navigator = Navigator.of(context);
    final found = await showEditor<InviteLookup>(
        context, (_) => JoinTripSheet(code: code, goesOn: goesOn));
    if (found == null || !navigator.mounted) return;
    if (found.personal case final personal?) {
      await PersonalInviteScreen.open(navigator.context, personal);
      return;
    }
    await JoinGroupTripDialog.show(navigator.context,
        initialInviteCode: found.code, choosing: true);
  }

  @override
  ConsumerState<JoinTripSheet> createState() => _JoinTripSheetState();
}

class _JoinTripSheetState extends ConsumerState<JoinTripSheet> {
  late final _code = TextEditingController(text: widget.code ?? '');
  late final WaitingInviteNotifier _waiting;
  bool _busy = false;
  String? _error;
  InviteLookup? _found;

  /// The code that waits for a connection
  String? _offline;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    _waiting = ref.read(waitingInviteProvider.notifier);
    if (_code.text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _find());
    }
  }

  @override
  void dispose() {
    _retry?.cancel();
    // Closed before the connection came back: the app keeps looking.
    final waiting = _offline;
    if (waiting != null) _waiting.wait(waiting);
    _code.dispose();
    super.dispose();
  }

  bool get _guest {
    try {
      return ref.read(authServiceProvider).currentUser?.isAnonymous ?? false;
    } catch (_) {
      // No sign-in service, such as in tests
      return false;
    }
  }

  Future<void> _find({bool again = false}) async {
    final code = inviteCodeIn(_code.text);
    if (code == null) {
      setState(() => _error = _code.text.trim().isEmpty
          ? 'Enter the code you got.'
          : 'This isn\'t an invite code. Check it and try again.');
      return;
    }
    if (_code.text != code) _code.text = code;
    if (!again) {
      setState(() {
        _busy = true;
        _error = null;
      });
    }
    InviteLookup? found;
    try {
      found = await lookUpInvite(ref.read(tripRepositoryProvider), code);
    } catch (e) {
      debugPrint('Could not look up an invite: $e');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _offline = code;
      });
      _retry ??= Timer.periodic(
          const Duration(seconds: 15), (_) => _find(again: true));
      return;
    }
    if (!mounted || inviteCodeIn(_code.text) != code) return;
    final wasOffline = _offline != null;
    _retry?.cancel();
    _retry = null;
    setState(() {
      _busy = false;
      _offline = null;
      _found = found;
      if (found == null) {
        _error = 'This code no longer works. It was replaced, or the trip '
            'was deleted. Ask for a new invite.';
      }
    });
    if (found == null) return;
    final group = found.group;
    if (wasOffline) {
      showMessage(context,
          group == null ? 'Back online' : 'Back online. Found ${group.title}');
    }
    if (widget.goesOn && !_guest) await _continue();
  }

  void _edited() {
    if (_found == null && _error == null && _offline == null) return;
    _retry?.cancel();
    _retry = null;
    setState(() => _found = _error = _offline = null);
  }

  Future<void> _continue({bool withApple = false}) async {
    final found = _found;
    if (found == null) return;
    if (_guest &&
        !await (withApple ? signInWithApple : signInWithGoogle)(context, ref)) {
      return;
    }
    if (!mounted) return;
    if (found.group != null || found.personal != null) {
      Navigator.pop(context, found);
      return;
    }
    await _joinTrip(found.code);
  }

  Future<void> _joinTrip(String code) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(tripRepositoryProvider);
    final userId = ref.read(currentUserIdProvider);
    final active = ref.read(activeTripIdProvider.notifier);
    String error;
    try {
      if (await repo
          .joinTripWithCode(code, userId)
          .timeout(const Duration(seconds: 20))) {
        final trip = await repo.getTripByInviteCode(code);
        if (trip != null) active.selectTrip(trip.id);
        if (!mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context);
        messenger.showSnackBar(SnackBar(
            content: Text(
                trip == null ? 'You joined the trip' : 'You joined ${trip.title}')));
        return;
      }
      error = 'This code does not work. Check it, or ask the trip owner to '
          'open Trippy and send it again.';
    } catch (e) {
      debugPrint('Could not join a trip: $e');
      error = 'Could not join. Check your connection and try again.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    final group = found?.group;
    final personal = found?.personal;
    final offline = _offline;
    final guest = _guest;
    return SheetFrame(
      title: 'Join with a code',
      footer: offline != null
          ? const FilledButton(
              key: ValueKey('join_waiting_button'),
              onPressed: null,
              child: Text('Waiting for a connection'),
            )
          : found == null
              ? BusyButton(
                  key: const ValueKey('join_find_button'),
                  label: 'Find it',
                  busyLabel: 'Looking for it',
                  busy: _busy,
                  onPressed: _find,
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: TideSpace.s2,
                  children: [
                    BusyButton(
                      key: const ValueKey('join_trip_button'),
                      label: guest ? 'Sign in with Google to join' : 'Continue',
                      busyLabel: 'Joining',
                      busy: _busy,
                      onPressed: _continue,
                    ),
                    if (guest && AuthService.offersApple)
                      AppleSignInButton(
                        label: 'Sign in with Apple to join',
                        onPressed:
                            _busy ? null : () => _continue(withApple: true),
                      ),
                  ],
                ),
      children: [
        TextField(
          key: const ValueKey('join_code_field'),
          controller: _code,
          autofocus: _code.text.isEmpty,
          autocorrect: false,
          textCapitalization: TextCapitalization.characters,
          onSubmitted: (_) => _find(),
          onChanged: (_) => _edited(),
          style: TideText.heading.copyWith(letterSpacing: 2),
          decoration: InputDecoration(
            labelText: 'Invite code',
            hintText: 'Such as GRP-7K9XQ2M4',
            errorText: _error,
            errorMaxLines: 3,
          ),
        ),
        if (group != null)
          RowBlock(children: [
            RowEntry(
              key: const ValueKey('join_found_group'),
              icon: Icons.groups_outlined,
              title: group.title,
              subtitle: 'Group trip · '
                  '${DateFormatters.tripDates(group.startDate, group.endDate)}'
                  ' · ${group.partyCount == 1 ? '1 party' : '${group.partyCount} parties'}'
                  ' · by ${group.hostPartyName}',
              subtitleLines: 3,
            ),
          ])
        else if (personal != null)
          RowBlock(children: [
            RowEntry(
              key: const ValueKey('join_found_personal'),
              icon: personal.isForCoordinator
                  ? Icons.groups_outlined
                  : Icons.luggage_outlined,
              title: personal.title,
              subtitle: [
                if (personal.isForCoordinator)
                  'Help coordinate this group'
                else
                  'A trip planned for ${personal.travelerName}',
                if (personal.coordinatorNames.isNotEmpty)
                  'by ${personal.coordinatorNames.first}',
              ].join(' · '),
            ),
          ])
        else if (found != null)
          RowBlock(children: [
            RowEntry(
              key: const ValueKey('join_found_trip'),
              icon: Icons.luggage_outlined,
              title: 'A shared trip',
              subtitle: 'You see it once you join',
            ),
          ]),
        if (offline != null)
          NoteBanner(
            key: const ValueKey('join_offline_note'),
            icon: Icons.wifi_off_rounded,
            tone: NoteTone.warn,
            title: 'You\'re offline',
            text: 'Trippy looks up $offline once you\'re back online. You can '
                'close this.',
          )
        else if (found != null && guest)
          NoteBanner(
            key: const ValueKey('join_sign_in_note'),
            icon: Icons.person_outline_rounded,
            title: 'Sign in to join',
            text: '${group != null ? 'Group' : 'Shared'} trips need an '
                'account, so you can always get back to them. Your trips come '
                'along.',
          )
        else if (found == null)
          Text(
            'The person who invited you finds the code under Invite people. '
            'With a link, just open it.',
            style: TideText.body.copyWith(color: context.tide.inkMuted),
          ),
      ],
    );
  }
}

/// Reads trips from a file, and says what will happen before it does.
class ImportTripsSheet extends ConsumerStatefulWidget {
  const ImportTripsSheet({super.key});

  static Future<void> show(BuildContext context) =>
      showEditor(context, (_) => const ImportTripsSheet());

  @override
  ConsumerState<ImportTripsSheet> createState() => _ImportTripsSheetState();
}

class _ImportTripsSheetState extends ConsumerState<ImportTripsSheet> {
  String? _json;
  List<Trip> _found = const [];
  bool _busy = false;
  String? _error;

  void _read(String? text) {
    if (text == null || text.trim().isEmpty) return;
    try {
      final data = jsonDecode(text);
      final entries = data is List
          ? data
          : data is Map && data['trips'] is List
              ? data['trips'] as List
              : [data];
      final trips = [
        for (final entry in entries)
          TripBundle.fromMap(entry as Map<String, dynamic>).trip
      ];
      if (trips.isEmpty) throw const FormatException();
      setState(() {
        _json = text;
        _found = trips;
        _error = null;
      });
    } catch (_) {
      setState(() {
        _json = null;
        _found = const [];
        _error = 'There are no trips from Trippy in this. Choose a file that '
            'Trippy exported.';
      });
    }
  }

  Future<void> _pickFile() async {
    try {
      _read(await pickJsonFile());
    } catch (e) {
      debugPrint('Could not read a file: $e');
      setState(() => _error = 'This file could not be read. Try another one.');
    }
  }

  Future<void> _import() async {
    final repo = ref.read(tripRepositoryProvider);
    final userId = ref.read(currentUserIdProvider);
    if (userId.isEmpty && repo is FirestoreTripRepository) {
      setState(() => _error = 'Sign in to import trips.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final active = ref.read(activeTripIdProvider.notifier);
    try {
      final result =
          await TripExportService.importFromJson(repo, _json!, userId);
      if (result.importedTripIds.isNotEmpty) {
        active.selectTrip(result.importedTripIds.first);
      }
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(SnackBar(
          content: Text(result.tripsCount == 1
              ? '${result.importedTripTitles.first} imported'
              : '${result.tripsCount} trips imported')));
    } catch (e) {
      debugPrint('Could not import: $e');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'The import stopped. Check your connection and try again. '
            'Trips that were imported already are only updated.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mine = {
      for (final t in ref.watch(userTripsProvider).value ?? const <Trip>[])
        if (t.ownerId == ref.watch(currentUserIdProvider)) t.id
    };
    final now = ref.watch(currentTimeProvider);
    final count = _found.length;
    final choose = ButtonRow(children: [
      OutlinedButton.icon(
        key: const ValueKey('import_choose_file'),
        onPressed: _busy ? null : _pickFile,
        icon: const Icon(Icons.folder_open_outlined),
        label: Text(count == 0 ? 'Choose a file' : 'Another file'),
      ),
      TextButton(
        key: const ValueKey('import_paste'),
        onPressed: _busy
            ? null
            : () async => _read(
                (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '-'),
        child: const Text('Paste instead'),
      ),
    ]);
    return SheetFrame(
      title: 'Import trips',
      footer: BusyButton(
        key: const ValueKey('import_trips_button'),
        label: count == 0
            ? 'Import'
            : 'Import $count ${count == 1 ? 'trip' : 'trips'}',
        busyLabel: 'Importing',
        busy: _busy,
        onPressed: count == 0 ? null : _import,
      ),
      children: [
        if (_error != null)
          NoteBanner(
              icon: Icons.error_outline_rounded,
              tone: NoteTone.bad,
              title: _error!),
        if (count == 0)
          Text(
            'Choose a file that you exported from Trippy. You see what is in '
            'it before anything changes.',
            style: TideText.body.copyWith(color: context.tide.inkMuted),
          )
        else ...[
          GroupTitle(count == 1 ? '1 trip found' : '$count trips found'),
          RowBlock(children: [
            for (final trip in _found)
              RowEntry(
                icon: mine.contains(trip.id)
                    ? Icons.sync_rounded
                    : Icons.add_rounded,
                title: trip.title,
                subtitle:
                    '${DateFormatters.tripDates(trip.startDate, trip.endDate, now: now)}\n'
                    '${mine.contains(trip.id) ? 'Updates your trip' : 'Added as a new trip'}',
              ),
          ]),
        ],
        choose,
      ],
    );
  }
}
