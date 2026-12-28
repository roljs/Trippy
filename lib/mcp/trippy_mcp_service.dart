import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../core/logistics/trip_countries.dart';
import '../core/utils/countries.dart';
import '../models/models.dart';
import 'attachment_files.dart';
import 'document_tools.dart';
import 'firestore_rest_client.dart';
import 'group_plan_tools.dart';
import 'group_store.dart';
import 'group_tools.dart';
import 'trippy_mcp_models.dart';

/// Service implementing the business logic for all Trippy MCP tools.
///
/// An instance belongs to one caller: it holds that caller's identity and
/// trips. The HTTP server must use a new [forCaller] for every request.
class TrippyMcpService {
  final String projectId;
  final String? serverApiKey;
  final bool _isHttpMode;
  String? _authToken;
  String _currentUserId = 'sample_user';
  String? _currentUserEmail;
  bool _isAuthenticated = false;
  bool _canChange = true;

  /// Set when the trips of the user could not be loaded, which must not look
  /// like having no trips.
  bool _tripsUnavailable = false;

  /// The account that [serverApiKey] opens over HTTP.
  final String? _configuredUserId;
  final String? _configuredUserEmail;

  final Map<String, Map<String, String>> _staticPats;

  void _loadStaticPats(String? envPats) {
    if (envPats == null || envPats.trim().isEmpty) return;
    final trimmed = envPats.trim();
    if (trimmed.startsWith('{')) {
      try {
        final json = jsonDecode(trimmed) as Map<String, dynamic>;
        for (final entry in json.entries) {
          final data = entry.value as Map<String, dynamic>;
          final rawToken = entry.key;
          final hash = FirestoreRestClient.hashPat(rawToken);
          _staticPats[hash] = {
            'userId': data['userId']?.toString() ?? '',
            'userEmail': data['userEmail']?.toString() ?? '',
            'name': data['name']?.toString() ?? 'Preconfigured PAT',
          };
        }
        return;
      } catch (_) {}
    }
    final entries = trimmed.split(RegExp(r'[,;\n]'));
    for (final e in entries) {
      final parts = e.trim().split(':');
      if (parts.length == 2) {
        final email = parts[0].trim();
        final token = parts[1].trim();
        _staticPats[FirestoreRestClient.hashPat(token)] = {
          'userId': email,
          'userEmail': email,
          'name': 'Preconfigured PAT',
        };
      } else if (parts.length >= 3) {
        final email = parts[0].trim();
        final uid = parts[1].trim();
        final token = parts.sublist(2).join(':').trim();
        _staticPats[FirestoreRestClient.hashPat(token)] = {
          'userId': uid,
          'userEmail': email,
          'name': 'Preconfigured PAT',
        };
      }
    }
  }

  Future<Map<String, dynamic>?> _resolvePat(String rawToken) async {
    final clean = rawToken.trim();
    if (clean.isEmpty) return null;
    final hash = FirestoreRestClient.hashPat(clean);
    if (_staticPats.containsKey(hash)) {
      return _staticPats[hash];
    }
    return await _firestore.lookupPersonalAccessToken(clean);
  }

  final FirestoreRestClient _firestore;

  /// Where files can be sent to this server, without a slash at the end. Null
  /// if it has no public address.
  final String? publicUrl;
  final Future<Uint8List> Function(Uri address) _download;

  // In-memory / local storage backing for trips and group items
  final Map<String, Trip> _trips = {};
  final Map<String, List<Stay>> _stays = {};
  final Map<String, List<Activity>> _activities = {};
  final Map<String, List<Flight>> _flights = {};
  final Map<String, List<Stay>> _groupStays = {};
  final Map<String, List<Activity>> _groupActivities = {};
  final Map<String, List<Flight>> _groupFlights = {};

  /// Groups known to be deleted. Trips can stay linked to one until the party
  /// opens the app, and must be treated as not in a group meanwhile.
  final Set<String> _goneGroupIds = {};
  final Map<String, TripGroup> _groups = {};

  /// When the trips were last read, for connections that stay open
  DateTime? _tripsSince;

  /// The trip this call is about, if the user coordinates it for others
  Trip? _coordinated;

  TripBundle? _pristineSampleBundle;
  String _sampleTripId = 'trip_sample_pnw';

  final Uuid _uuid = const Uuid();

  TrippyMcpService({
    this.projectId = 'trippy-prod-4524f',
    String? initialAuthToken,
    String? initialUserId,
    String? initialUserEmail,
    String? serverApiKey,
    Map<String, Map<String, String>>? preconfiguredPats,
    FirestoreRestClient? firestore,
    this._isHttpMode = false,
    this.publicUrl,
    Future<Uint8List> Function(Uri address)? download,
  })  : _staticPats = {},
        _download = download ?? downloadPublicFile,
        _configuredUserId =
            initialUserId ?? Platform.environment['TRIPPY_USER_ID'],
        _configuredUserEmail =
            initialUserEmail ?? Platform.environment['TRIPPY_USER_EMAIL'],
        serverApiKey = serverApiKey ??
            Platform.environment['TRIPPY_API_KEY'] ??
            Platform.environment['TRIPPY_PASSCODE'] ??
            Platform.environment['TRIPPY_MCP_KEY'],
        _authToken = initialAuthToken ?? Platform.environment['TRIPPY_AUTH_TOKEN'],
        _currentUserId = initialUserId ??
            Platform.environment['TRIPPY_USER_ID'] ??
            'sample_user',
        _currentUserEmail = initialUserEmail ??
            Platform.environment['TRIPPY_USER_EMAIL'],
        _firestore = firestore ??
            FirestoreRestClient(
              projectId: projectId,
              initialToken:
                  initialAuthToken ?? Platform.environment['TRIPPY_AUTH_TOKEN'],
            ) {
    if (preconfiguredPats != null) {
      for (final entry in preconfiguredPats.entries) {
        final keyHash = entry.key.length == 64
            ? entry.key
            : FirestoreRestClient.hashPat(entry.key);
        _staticPats[keyHash] = entry.value;
      }
    }
    _loadStaticPats(
      Platform.environment['TRIPPY_PATS'] ??
          Platform.environment['TRIPPY_PERSONAL_ACCESS_TOKENS'],
    );
    _loadSampleBundle();
    if ((_currentUserEmail != null &&
            _currentUserEmail!.isNotEmpty &&
            _currentUserEmail != 'sample_user') ||
        (_authToken != null && _authToken!.isNotEmpty) ||
        (_currentUserId != 'sample_user' && _currentUserId.isNotEmpty)) {
      _isAuthenticated = true;
    } else {
      _isAuthenticated = false;
      _currentUserId = 'sample_user';
      _currentUserEmail = null;
      resetSampleData();
    }
  }

  /// A service without identity or trips for one HTTP request. It shares only
  /// what is the same for everybody: configuration and the database client.
  TrippyMcpService forCaller() => TrippyMcpService._forCaller(this);

  TrippyMcpService._forCaller(TrippyMcpService server)
      : projectId = server.projectId,
        serverApiKey = server.serverApiKey,
        _isHttpMode = true,
        _staticPats = server._staticPats,
        _configuredUserId = server._configuredUserId,
        _configuredUserEmail = server._configuredUserEmail,
        _firestore = server._firestore,
        publicUrl = server.publicUrl,
        _download = server._download,
        _pristineSampleBundle = server._pristineSampleBundle,
        _sampleTripId = server._sampleTripId {
    resetSampleData();
  }

  bool get isAuthenticated => _isAuthenticated;
  String get currentUserId => _currentUserId;
  String? get currentUserEmail => _currentUserEmail;
  String? get authToken => _authToken;

  void _loadSampleBundle() {
    try {
      final file = File('sample_trip.json');
      if (file.existsSync()) {
        final content = file.readAsStringSync();
        _pristineSampleBundle = TripBundle.fromJson(content);
        _sampleTripId = _pristineSampleBundle!.trip.id;
        return;
      }
    } catch (e) {
      stderr.writeln('Warning: Failed to load sample_trip.json: $e');
    }

    // In-memory fallback if sample_trip.json is not found on disk
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day + 10);
    final end = start.add(const Duration(days: 4));
    final fallbackTrip = Trip(
      id: 'trip_sample_pnw',
      title: 'Pacific Northwest Highlights: Seattle & Vancouver',
      destination: 'Seattle, WA & Vancouver, BC',
      startDate: start,
      endDate: end,
      coverImageUrl:
          'https://images.unsplash.com/photo-1502175353174-a7a70e73b362?auto=format&fit=crop&w=1200&q=80',
      ownerId: 'sample_user',
      inviteCode: 'PNW-2026',
      defaultInviteRole: MemberRole.editor,
      members: {'sample_user': MemberRole.owner},
      startLocation: 'Seattle',
      endLocation: 'Vancouver',
      dayLocations: {
        Trip.dateToKey(start): ['Seattle'],
        Trip.dateToKey(start.add(const Duration(days: 1))): ['Seattle'],
        Trip.dateToKey(start.add(const Duration(days: 2))): ['Seattle', 'Vancouver'],
        Trip.dateToKey(start.add(const Duration(days: 3))): ['Vancouver'],
        Trip.dateToKey(end): ['Vancouver'],
      },
      createdAt: now,
      updatedAt: now,
      lastModifiedAt: now,
      lastModifiedSource: 'ui',
    );

    _pristineSampleBundle = TripBundle(
      version: 1,
      trip: fallbackTrip,
      stays: const [],
      activities: const [],
      flights: const [],
    );
    _sampleTripId = fallbackTrip.id;
  }

  /// Resets unauthenticated state to the pristine sample trip.
  void resetSampleData() {
    _trips.clear();
    _stays.clear();
    _activities.clear();
    _flights.clear();
    _groupStays.clear();
    _groupActivities.clear();
    _groupFlights.clear();
    _goneGroupIds.clear();
      _groups.clear();

    if (_pristineSampleBundle != null) {
      _importBundle(_pristineSampleBundle!);
    }
  }

  void setAuth({
    String? token,
    String? userId,
    String? email,
  }) {
    final hasValidToken = token != null && token.isNotEmpty;
    final hasValidEmail =
        email != null && email.isNotEmpty && email != 'sample_user';
    final hasValidUser =
        userId != null && userId.isNotEmpty && userId != 'sample_user';

    if (hasValidToken || hasValidEmail || hasValidUser) {
      _isAuthenticated = true;
      if (hasValidToken && !token.startsWith('trippy_pat_')) {
        _authToken = token;
        // Over HTTP the client is shared, and must not act as one user
        if (!_isHttpMode) _firestore.setToken(token);
      }
      if (hasValidEmail) _currentUserEmail = email.trim();
      if (hasValidUser) {
        // A user ID always wins over an email address, which callers can
        // choose freely
        _currentUserId = userId;
        if (!hasValidEmail && userId.contains('@')) {
          _currentUserEmail = userId.trim();
        }
      } else if (hasValidEmail) {
        _currentUserId = email.trim();
      }
      // Clear sample trip data when authenticating into live user context
      _trips.clear();
      _stays.clear();
      _activities.clear();
      _flights.clear();
      _groupStays.clear();
      _groupActivities.clear();
      _groupFlights.clear();
      _goneGroupIds.clear();
      _groups.clear();
    } else {
      // Revert to sample unauthenticated mode
      _isAuthenticated = false;
      _currentUserId = 'sample_user';
      _currentUserEmail = null;
      _authToken = null;
      resetSampleData();
    }
  }

  /// Signs in an assistant that the user allowed.
  void signInAssistant(String userId, {required bool canChange}) {
    setAuth(userId: userId);
    _canChange = canChange;
  }

  String _resolveTripId(String? requestedTripId) {
    if (requestedTripId != null &&
        requestedTripId.isNotEmpty &&
        _trips.containsKey(requestedTripId)) {
      return requestedTripId;
    }
    if (requestedTripId != null && requestedTripId.isNotEmpty) {
      final lower = requestedTripId.toLowerCase();
      for (final entry in _trips.entries) {
        if (entry.key.toLowerCase() == lower ||
            entry.key.toLowerCase().contains(lower) ||
            entry.value.title.toLowerCase().contains(lower)) {
          return entry.key;
        }
      }
      if (lower != 'default' && lower != 'current') {
        return requestedTripId;
      }
    }

    if (!_isAuthenticated) {
      return _sampleTripId;
    }

    // A plan without a trip must not end up with somebody else
    for (final trip in _trips.values) {
      if (!_isForOthers(trip)) return trip.id;
    }
    if (_trips.isNotEmpty) return '';

    return _sampleTripId;
  }

  void importBundle(TripBundle bundle) => _importBundle(bundle);

  /// Seeds in-memory Group Trip items (primarily for testing or offline fixtures).
  void seedGroupItems({
    required String groupId,
    List<Activity> activities = const [],
    List<Stay> stays = const [],
    List<Flight> flights = const [],
    TripGroupStatus status = TripGroupStatus.active,
  }) {
    if (status == TripGroupStatus.dissolved) {
      _goneGroupIds.add(groupId);
    } else {
      _goneGroupIds.remove(groupId);
    }
    _groupActivities[groupId] = List.from(activities);
    _groupStays[groupId] = List.from(stays);
    _groupFlights[groupId] = List.from(flights);
  }

  /// Whether the user may change a shared plan through [trip]. Those of the
  /// coordinators belong to no trip.
  bool _mayChangeShared(Trip? trip, String? ownerTripId, bool byCoordinators) =>
      trip != null &&
      (byCoordinators
          ? _groups[trip.groupId]
                  ?.can(_currentUserId, GroupAction.manageCoordinatorPlans) ??
              false
          : ownerTripId == trip.id);

  bool _isInLiveGroup(Trip trip) =>
      trip.isInGroup && !_goneGroupIds.contains(trip.groupId);

  Future<void> _syncGroupItemsIfNeeded(Trip trip, {bool force = false}) async {
    if (!trip.isInGroup || !_isAuthenticated) return;
    final groupId = trip.groupId!;
    try {
      final remoteGroup = await _firestore.getTripGroup(groupId);
      if (remoteGroup != null) {
        if (remoteGroup.group?.isDissolved ?? true) {
          _goneGroupIds.add(groupId);
        } else {
          _goneGroupIds.remove(groupId);
          _groups[groupId] = remoteGroup.group!;
        }
      }
      if (!_isInLiveGroup(trip)) return;
      if (force || !_groupActivities.containsKey(groupId)) {
        final remote = await _firestore.getGroupActivities(groupId);
        if (remote != null) _groupActivities[groupId] = remote;
      }
      if (force || !_groupStays.containsKey(groupId)) {
        final remote = await _firestore.getGroupStays(groupId);
        if (remote != null) _groupStays[groupId] = remote;
      }
      if (force || !_groupFlights.containsKey(groupId)) {
        final remote = await _firestore.getGroupFlights(groupId);
        if (remote != null) _groupFlights[groupId] = remote;
      }
    } catch (e) {
      stderr.writeln('Firestore group sync failed for $groupId: $e');
    }
  }

  Map<String, dynamic> _annotateItemMap(
    Map<String, dynamic> raw, {
    required bool isGroupItem,
    String? ownerPartyName,
    required bool canEdit,
  }) {
    return {
      ...raw,
      'isGroupItem': isGroupItem,
      'ownerPartyName': ?ownerPartyName,
      'canEdit': canEdit,
    };
  }

  Map<String, dynamic> _ownershipDeniedError(
    String kind,
    String label,
    String id,
    String? ownerPartyName,
    String? ownerTripId,
  ) {
    final owner = (ownerPartyName != null && ownerPartyName.isNotEmpty)
        ? ownerPartyName
        : (ownerTripId ?? 'another party');
    return _error(
      'Permission denied: Group $kind "$label" ($id) is owned by "$owner" '
      'and is read-only for your party. Only the owning party can modify or delete it.',
    );
  }

  void _importBundle(TripBundle bundle) {
    _trips[bundle.trip.id] = bundle.trip;
    _stays[bundle.trip.id] = List.from(bundle.stays);
    _activities[bundle.trip.id] = List.from(bundle.activities);
    _flights[bundle.trip.id] = List.from(bundle.flights);
  }

  /// Dispatch and execute any MCP tool call.
  Future<Map<String, dynamic>> executeTool(
    String name,
    Map<String, dynamic>? arguments,
  ) async {
    final args = arguments ?? const <String, dynamic>{};
    _coordinated = null;

    try {
      final denied = await _checkTripAccess(name, args);
      if (denied != null) return denied;
      if (TrippyMcpToolDefinitions.forGroups.contains(name)) {
        return await _executeGroupTool(name, args);
      }

      switch (name) {
        case 'trippy_authenticate':
        case 'trippy_generate_pat':
        case 'trippy_revoke_pat':
          return _error(
            'Trippy does not take or create keys in a conversation. Ask the '
            'user to set up the connection in the settings of this app, and '
            'to manage access in Trippy under Settings. Never ask for a key.',
          );
        case 'trippy_list_trips':
          return await _handleListTrips(args);
        case 'trippy_get_trip_details':
          return await _handleGetTripDetails(args);
        case 'trippy_create_trip':
          return await _handleCreateTrip(args);
        case 'trippy_update_trip':
          return await _handleUpdateTrip(args);
        case 'trippy_set_day_locations':
          return await _handleSetDayLocations(args);
        case 'trippy_create_activity':
          return await _handleCreateActivity(args);
        case 'trippy_update_activity':
          return await _handleUpdateActivity(args);
        case 'trippy_delete_activity':
          return await _handleDeleteActivity(args);
        case 'trippy_create_stay':
          return await _handleCreateStay(args);
        case 'trippy_update_stay':
          return await _handleUpdateStay(args);
        case 'trippy_delete_stay':
          return await _handleDeleteStay(args);
        case 'trippy_create_flight':
          return await _handleCreateFlight(args);
        case 'trippy_update_flight':
          return await _handleUpdateFlight(args);
        case 'trippy_delete_flight':
          return await _handleDeleteFlight(args);
        case 'trippy_apply_suggested_itinerary':
          return await _handleApplySuggestedItinerary(args);
        case 'trippy_add_link':
          return await _handleAddLink(args);
        case 'trippy_upload_attachment':
          return await _handleUploadAttachment(args);
        case 'trippy_create_upload_link':
          return await _handleCreateUploadLink(args);
        default:
          return _error('Unknown tool: $name');
      }
    } catch (e, st) {
      stderr.writeln('Tool $name failed: ${e.runtimeType}\n$st');
      return _error('Tool execution failed ($name): $e');
    }
  }

  Future<Map<String, dynamic>> _executeGroupTool(
      String name, Map<String, dynamic> args) async {
    if (!_isAuthenticated) {
      return _error('Groups need a Trippy account. This is only a sample trip.');
    }
    await _ensureUserUidResolved();
    final store = GroupStore(_firestore, userId: _currentUserId);
    final groups = GroupTools(store);
    final plans = GroupPlanTools(store);
    try {
      return _json(await switch (name) {
        'trippy_list_groups' => groups.list(),
        'trippy_get_group' => groups.get(args),
        'trippy_create_group' => groups.create(args),
        'trippy_update_group' => groups.updateGroup(args),
        'trippy_add_travelers' => groups.addTravelers(args),
        'trippy_update_traveler' => groups.updateTraveler(args),
        'trippy_remove_from_group' => groups.removeFromGroup(args),
        'trippy_get_invitation' => groups.invitation(args),
        'trippy_manage_access' => groups.manageAccess(args),
        'trippy_add_to_trips' => plans.addToTrips(args, _newPlan(args)),
        'trippy_set_group_sharing' => plans.setSharing(args),
        'trippy_get_logistics' => plans.logistics(args),
        'trippy_set_journey_part' => plans.setJourneyPart(args),
        'trippy_list_travel_documents' => (await _documentTools()).list(args),
        'trippy_save_travel_document' => (await _documentTools()).save(args),
        'trippy_delete_travel_document' => (await _documentTools()).delete(args),
        'trippy_use_passport' => (await _documentTools()).usePassport(args),
        'trippy_set_entry_rules' => (await _documentTools()).setRules(args),
        _ => throw ToolProblem('Unknown tool: $name'),
      });
    } on ToolProblem catch (problem) {
      return _error(problem.text);
    } on StoreUnavailable {
      return _error('Trippy could not be reached right now, or too many '
          'changes were made at once. Read the group again before you retry.');
    } catch (e, st) {
      if (!TrippyMcpToolDefinitions.forDocuments.contains(name)) rethrow;
      DocumentTools.logFailure(name, e, st);
      return _error('A field has the wrong type. Nothing is known to have been '
          'changed; read the documents again before you retry.');
    } finally {
      if (!TrippyMcpToolDefinitions.onlyRead.contains(name)) _forgetTrips();
    }
  }

  Future<DocumentTools> _documentTools() async => DocumentTools(
        GroupStore(_firestore, userId: _currentUserId),
        isGuest: (await _firestore.accountOf(_currentUserId))?.isGuest ?? false,
      );

  /// Passports and visas, which are not stored like other files
  Future<Map<String, dynamic>> _withDocuments(
      Future<Map<String, Object?>> Function(DocumentTools tools) act) async {
    await _ensureUserUidResolved();
    try {
      return _json(await act(await _documentTools()));
    } on ToolProblem catch (problem) {
      return _error(problem.text);
    } on StoreUnavailable {
      return _error('The file could not be stored. Try again in a moment.');
    }
  }

  /// The next call reads them again
  void _forgetTrips() {
    _tripsSince = null;
    for (final kept in [
      _trips, _stays, _activities, _flights, _groups, //
      _groupStays, _groupActivities, _groupFlights,
    ]) {
      kept.clear();
    }
  }

  /// The plan that `trippy_add_to_trips` was given, or null for one that is
  /// in a trip already
  Object? _newPlan(Map<String, dynamic> args) {
    final plan = args['plan'];
    if (plan == null) return null;
    // A stay or a flight of one trip means nothing in the others
    final fields = {
      if (plan is Map)
        for (final MapEntry(:key, :value) in plan.entries)
          if (key != 'stayId' && key != 'flightId') '$key': value,
    };
    final (DateTime, DateTime?) times;
    final Object item;
    try {
      switch (args['type']) {
        case 'flight':
          final flight = item = _flightFrom(fields, '', '', isVisible: false);
          times = (flight.departureTime, null);
        case 'stay':
          final stay = item = _stayFrom(fields, '', '', isVisible: false);
          times = (stay.checkInDate, stay.checkOutDate);
        case 'activity':
          final activity =
              item = _activityFrom(fields, '', '', isVisible: false);
          times = (activity.date, null);
        default:
          throw const ToolProblem(
              '"type" must be "flight", "stay" or "activity".');
      }
    } on TypeError {
      throw const ToolProblem('A field of "plan" is missing or has the wrong '
          'type. It needs the fields of trippy_create_flight, '
          'trippy_create_stay or trippy_create_activity, without "tripId".');
    } on FormatException {
      throw const ToolProblem('A date or time in "plan" is not valid.');
    }
    final isNamed = switch (item) {
      Flight(:final airline, :final flightNumber) =>
        airline.trim().isNotEmpty && flightNumber.trim().isNotEmpty,
      Stay(:final name) => name.trim().isNotEmpty,
      Activity(:final title) => title.trim().isNotEmpty,
      _ => false,
    };
    if (!isNamed) throw const ToolProblem('"plan" needs a name.');
    if (times case (final start, final end?) when !end.isAfter(start)) {
      throw const ToolProblem('The check-out must be after the check-in.');
    }
    return item;
  }

  MemberRole? _roleOn(Trip trip) => trip.ownerId == _currentUserId
      ? MemberRole.owner
      : trip.members[_currentUserId];

  /// Whether the user only coordinates [trip] and does not travel on it
  bool _isForOthers(Trip trip) =>
      trip.isCoordinatedBy(_currentUserId) &&
      !trip.travelerUserIds.containsKey(_currentUserId);

  /// Trips for others often have the same title, so a title is not enough.
  Map<String, dynamic>? _checkWhichTrip(String? requested) {
    String list(Iterable<Trip> trips) => trips
        .map((t) => '"${t.titleFor(_currentUserId)}"'
            '${t.travelerNames.isEmpty ? '' : ' for ${t.travelerNames}'} (${t.id})')
        .join(', ');
    final asked = requested?.toLowerCase() ?? '';
    if (asked.isEmpty || asked == 'default' || asked == 'current') {
      return _resolveTripId(requested).isEmpty
          ? _error('Say which "tripId" you mean: ${list(_trips.values.take(50))}')
          : null;
    }
    if (_trips.keys.any((id) => id.toLowerCase() == asked)) return null;
    final fitting = [
      for (final t in _trips.values)
        if (t.id.toLowerCase().contains(asked) ||
            t.title.toLowerCase().contains(asked))
          t,
    ];
    return fitting.length > 1 && fitting.any((t) => t.isCoordinated)
        ? _error('Several trips fit. Use the "tripId" of one: ${list(fitting)}')
        : null;
  }

  /// The database lets this server read and write everything, so membership
  /// and role are checked here, for every tool that works on a trip.
  Future<Map<String, dynamic>?> _checkTripAccess(
    String name,
    Map<String, dynamic> args,
  ) async {
    if (!_canChange && !TrippyMcpToolDefinitions.onlyRead.contains(name)) {
      return _error('The user allowed you to see trips, not to change them. '
          'To change that, they connect you to Trippy again.');
    }
    if (!_isAuthenticated ||
        name == 'trippy_list_trips' ||
        name == 'trippy_create_trip' ||
        !TrippyMcpToolDefinitions.tools.any((t) => t.name == name)) {
      return null;
    }
    if (TrippyMcpToolDefinitions.forGroups.contains(name)) return null;
    // It may be a passport of the account, without a trip
    if (_isForDocument(name, args)) return null;
    await _ensureTripsLoaded();
    final unclear = _checkWhichTrip(args['tripId'] as String?);
    if (unclear != null) return unclear;
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    final role = trip == null ? null : _roleOn(trip);
    if (role == null) {
      return _tripsUnavailable
          ? _tripsUnavailableError()
          : _error('Trip "$tripId" not found.');
    }
    if (name != 'trippy_get_trip_details' && !role.canEdit) {
      return _error(
        'Permission denied: the user is a Viewer of "${trip!.title}" and '
        'cannot change it. The owner of the trip can change that in Trippy.',
      );
    }
    if (trip!.isCoordinatedBy(_currentUserId)) _coordinated = trip;
    return null;
  }

  static bool _isForDocument(String name, Map<String, dynamic> args) =>
      const {'trippy_upload_attachment', 'trippy_create_upload_link'}
          .contains(name) &&
      DocumentTools.isForFile(args);

  Map<String, dynamic> _tripsUnavailableError() => _error(
        'The trips could not be loaded right now. Try again in a moment, and '
        'do not create a trip again that may already exist.',
      );

  // ---------------------------------------------------------------------------
  // User Resolution & Sync Helpers
  // ---------------------------------------------------------------------------

  /// Ensures current user UID is resolved to a real Firebase Auth UID.
  Future<void> _ensureUserUidResolved() async {
    if (!_isAuthenticated) return;
    if (_currentUserEmail != null &&
        (_currentUserId == _currentUserEmail || _currentUserId == 'sample_user')) {
      try {
        final lookedUpUid = await _firestore.lookupUidByEmail(_currentUserEmail!);
        if (lookedUpUid != null && lookedUpUid.isNotEmpty) {
          _currentUserId = lookedUpUid;
        }
      } catch (e) {
        stderr.writeln('Dynamic UID lookup error: $e');
      }
    }
  }

  /// Syncs remote trips from Firestore and filters by current user (owner or member).
  Future<void> _syncRemoteTripsForCurrentUser() async {
    if (!_isAuthenticated) return;
    await _ensureUserUidResolved();
    try {
      final remoteTrips = await _firestore.getTrips();
      if (remoteTrips != null) _tripsSince = DateTime.now();
      _tripsUnavailable = remoteTrips == null && _trips.isEmpty;
      if (remoteTrips != null && remoteTrips.isNotEmpty) {
        _trips.clear();
        for (final t in remoteTrips) {
          if (t.ownerId == _currentUserId ||
              t.members.containsKey(_currentUserId)) {
            _trips[t.id] = t;
          }
        }
      }
    } catch (e) {
      _tripsUnavailable = _trips.isEmpty;
      stderr.writeln('Firestore sync failed: $e');
    }
  }

  /// Ensures trips are loaded into in-memory state if authenticated and currently empty.
  Future<void> _ensureTripsLoaded() async {
    // Roles and travelers can change while a connection stays open
    final since = _tripsSince;
    final isOld = since != null &&
        DateTime.now().difference(since) > const Duration(seconds: 10);
    if (_isAuthenticated && (_trips.isEmpty || isOld)) {
      if (isOld) _groups.clear();
      await _syncRemoteTripsForCurrentUser();
    }
  }

  // ---------------------------------------------------------------------------
  // Handlers
  // ---------------------------------------------------------------------------

  /// Signs this caller in. Returns null, or why it was refused.
  ///
  /// This is not a tool: credentials come from the connection, never from the
  /// AI model. [userId] and [email] alone are only enough for a server that
  /// runs locally on the user's own computer.
  Future<String?> authenticate({
    String? key,
    String? idToken,
    String? userId,
    String? email,
  }) async {
    if (key != null && key.isNotEmpty) {
      final pat = await _resolvePat(key);
      if (pat != null) {
        final patUserId = pat['userId'] as String;
        final patEmail = pat['userEmail'] as String;
        if (email != null &&
            email.trim().isNotEmpty &&
            email.trim().toLowerCase() != patEmail.trim().toLowerCase()) {
          return 'This key belongs to another account.';
        }
        setAuth(userId: patUserId, email: patEmail);
        return _isAuthenticated ? null : 'The key has no account.';
      }
    }

    if (idToken != null && idToken.isNotEmpty) {
      final verified = await _firestore.verifyIdToken(idToken);
      final uid = verified?['uid'];
      if (uid == null || uid.isEmpty) return 'The sign-in is not valid.';
      setAuth(token: idToken, userId: uid, email: verified!['email']);
      return null;
    }

    final passcode = serverApiKey;
    if (passcode != null && passcode.isNotEmpty) {
      if (key == null || !_sameText(key, passcode)) {
        return 'The key is not valid.';
      }
      if (_isHttpMode) {
        // Everybody who knows the passcode shares one account, so it must not
        // open others
        setAuth(userId: _configuredUserId, email: _configuredUserEmail);
        return _isAuthenticated ? null : 'No account is set up for this key.';
      }
    } else if (_isHttpMode || (key != null && key.isNotEmpty)) {
      return 'The key is not valid.';
    }

    setAuth(userId: userId, email: email);
    return null;
  }

  /// Compares in the same time wherever the texts differ.
  static bool _sameText(String a, String b) {
    final x = FirestoreRestClient.hashPat(a);
    final y = FirestoreRestClient.hashPat(b);
    var diff = 0;
    for (var i = 0; i < x.length; i++) {
      diff |= x.codeUnitAt(i) ^ y.codeUnitAt(i);
    }
    return diff == 0;
  }

  Future<void> _loadPlans(String tripId) async {
    final (activities, stays, flights) = await (
      _firestore.getActivities(tripId),
      _firestore.getStays(tripId),
      _firestore.getFlights(tripId),
    ).wait;
    if (activities != null) _activities[tripId] = activities;
    if (stays != null) _stays[tripId] = stays;
    if (flights != null) _flights[tripId] = flights;
  }

  Future<Map<String, dynamic>> _handleListTrips(Map<String, dynamic> args) async {
    if (_isAuthenticated) {
      await _syncRemoteTripsForCurrentUser();
      if (_tripsUnavailable) return _tripsUnavailableError();
      await Future.wait(_trips.keys.toList().map(_loadPlans));
    } else {
      // Unauthenticated: ensure sample trip is populated
      if (_trips.isEmpty && _pristineSampleBundle != null) {
        resetSampleData();
      }
    }

    final tripsList = _trips.values.toList();

    final result = tripsList.map((t) {
      // Null means unknown, so it does not look like an empty trip
      final unknown = _isAuthenticated ? null : 0;
      final actCount = _activities[t.id]?.length ?? unknown;
      final stayCount = _stays[t.id]?.length ?? unknown;
      final flightCount = _flights[t.id]?.length ?? unknown;
      final role = t.ownerId == _currentUserId
          ? 'owner'
          : (t.members[_currentUserId]?.name ?? 'editor');

      return {
        'id': t.id,
        'title': t.title,
        'destination': t.destination,
        'startDate': t.startDate.toIso8601String().split('T').first,
        'endDate': t.endDate.toIso8601String().split('T').first,
        'durationDays': t.daysCount,
        'activitiesCount': actCount,
        'staysCount': stayCount,
        'flightsCount': flightCount,
        'ownerId': t.ownerId,
        'userRole': role,
        ..._travelersOf(t),
        'isCurrentUser': _isAuthenticated &&
            (t.ownerId == _currentUserId ||
                t.members.containsKey(_currentUserId)),
        'lastModifiedSource': t.lastModifiedSource ?? 'ui',
        'lastModifiedAt': t.lastModifiedAt?.toIso8601String(),
      };
    }).toList();

    return _json({
      'authenticated': _isAuthenticated,
      'currentUserEmail': _currentUserEmail,
      'currentUserId': _currentUserId,
      'mode': _isAuthenticated ? 'live_firestore' : 'sample_in_memory',
      'count': result.length,
      'trips': result,
    });
  }

  Map<String, dynamic> _travelersOf(Trip trip) => {
        if (trip.travelers.isNotEmpty)
          'travelers': [for (final t in trip.travelers) t.name],
        'coordinatedByYou': trip.isCoordinatedBy(_currentUserId),
        // Without these, somebody else's trip looks like the user's own
        if (_isForOthers(trip))
          'note': 'The user plans this trip for ${trip.travelerNames.isEmpty ? 'others' : trip.travelerNames} '
              'and does not travel on it.',
      };

  Future<Map<String, dynamic>> _handleGetTripDetails(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final requestedTripId = args['tripId'] as String?;
    final tripId = _resolveTripId(requestedTripId);

    // Sync latest from Firestore if authenticated
    if (_isAuthenticated) {
      try {
        final remoteActs = await _firestore.getActivities(tripId);
        if (remoteActs != null) _activities[tripId] = remoteActs;

        final remoteStays = await _firestore.getStays(tripId);
        if (remoteStays != null) _stays[tripId] = remoteStays;

        final remoteFlights = await _firestore.getFlights(tripId);
        if (remoteFlights != null) _flights[tripId] = remoteFlights;
      } catch (e) {
        stderr.writeln('Firestore sync in get_trip_details: $e');
      }
    }

    final trip = _trips[tripId];
    if (trip == null) {
      return _error('Trip "$tripId" not found.');
    }

    await _syncGroupItemsIfNeeded(trip, force: true);
    final inGroup = _isInLiveGroup(trip);

    final dateFilter = args['date'] as String?;
    DateTime? filterDate;
    if (dateFilter != null) {
      filterDate = DateTime.tryParse(dateFilter);
    }

    final personalActs = _activities[tripId] ?? const <Activity>[];
    final groupActs = inGroup
        ? (_groupActivities[trip.groupId!] ?? const <Activity>[])
            .where((a) => a.appliesToParty(trip.id))
            .toList()
        : const <Activity>[];
    var acts = <Activity>[...personalActs, ...groupActs];
    if (filterDate != null) {
      acts = acts
          .where((a) =>
              a.date.year == filterDate!.year &&
              a.date.month == filterDate.month &&
              a.date.day == filterDate.day)
          .toList();
    }
    acts.sort((a, b) => a.startDateTime.compareTo(b.startDateTime));

    final personalStays = _stays[tripId] ?? const <Stay>[];
    final groupStays = inGroup
        ? (_groupStays[trip.groupId!] ?? const <Stay>[])
            .where((s) => s.appliesToParty(trip.id))
            .toList()
        : const <Stay>[];
    final staysList = <Stay>[...personalStays, ...groupStays];

    final personalFlights = _flights[tripId] ?? const <Flight>[];
    final groupFlights = inGroup
        ? (_groupFlights[trip.groupId!] ?? const <Flight>[])
            .where((f) => f.appliesToParty(trip.id))
            .toList()
        : const <Flight>[];
    final flightsList = <Flight>[...personalFlights, ...groupFlights];

    final albums = !_isAuthenticated
        ? const <PhotoAlbum>[]
        : (await Future.wait([
            _firestore.getPhotoAlbums(tripId: trip.id),
            if (inGroup) _firestore.getPhotoAlbums(groupId: trip.groupId),
          ]))
            .expand((list) => list ?? const <PhotoAlbum>[])
            .sortedForHub;

    final result = {
      'trip': {
        'id': trip.id,
        'title': trip.title,
        'destination': trip.destination,
        'startDate': trip.startDate.toIso8601String().split('T').first,
        'endDate': trip.endDate.toIso8601String().split('T').first,
        'dayLocations': trip.dayLocations,
        'countries': [
          for (final visit in visitsOf(countriesByDay(
            trip,
            stays: staysList,
            flights: flightsList,
            activities: _activitiesOf(trip),
          )))
            {
              'code': visit.code,
              'name': visit.name,
              'dates': [
                for (final p in visit.periods)
                  {
                    'from': Trip.dateToKey(p.from),
                    'until': Trip.dateToKey(p.until),
                  },
              ],
            },
        ],
        'ownerId': trip.ownerId,
        'isInGroup': inGroup,
        if (inGroup) 'groupId': ?trip.groupId,
        if (inGroup) 'groupPartyName': ?trip.groupPartyName,
        ..._travelersOf(trip),
        'lastModifiedSource': trip.lastModifiedSource,
        'lastModifiedAt': trip.lastModifiedAt?.toIso8601String(),
      },
      'activities': acts
          .map((a) => _annotateItemMap(
                a.toMap(),
                isGroupItem: a.isGroupItem,
                ownerPartyName: a.ownerPartyName,
                canEdit: !a.isGroupItem ||
                    _mayChangeShared(
                        trip, a.ownerTripId, a.ownedByCoordinators),
              ))
          .toList(),
      'stays': staysList
          .map((s) => _annotateItemMap(
                s.toMap(),
                isGroupItem: s.isGroupItem,
                ownerPartyName: s.ownerPartyName,
                canEdit: !s.isGroupItem ||
                    _mayChangeShared(
                        trip, s.ownerTripId, s.ownedByCoordinators),
              ))
          .toList(),
      'flights': flightsList
          .map((f) => _annotateItemMap(
                f.toMap(),
                isGroupItem: f.isGroupItem,
                ownerPartyName: f.ownerPartyName,
                canEdit: !f.isGroupItem ||
                    _mayChangeShared(
                        trip, f.ownerTripId, f.ownedByCoordinators),
              ))
          .toList(),
      'photoAlbums': [
        for (final album in albums)
          {
            'title': album.title,
            'provider': album.provider.label,
            'webUrl': album.webUrl,
            'isPrimary': album.isPrimary,
            'ownerPartyName': ?album.ownerPartyName,
          },
      ],
    };

    return _json(result);
  }

  Future<Map<String, dynamic>> _handleCreateTrip(Map<String, dynamic> args) async {
    await _ensureUserUidResolved();
    final now = DateTime.now();
    final tripId = 'trip_${_uuid.v4().substring(0, 8)}';
    final startDate = DateTime.parse(args['startDate'] as String);
    final endDate = DateTime.parse(args['endDate'] as String);
    final links = _parseStringList(args['links']);
    final attachments = _parseStringList(args['attachments']);

    final trip = Trip(
      id: tripId,
      title: args['title'] as String,
      destination: args['destination'] as String,
      startDate: startDate,
      endDate: endDate,
      coverImageUrl: args['coverImageUrl'] as String?,
      ownerId: _currentUserId,
      inviteCode: _uuid.v4().substring(0, 8).toUpperCase(),
      defaultInviteRole: MemberRole.editor,
      members: {_currentUserId: MemberRole.owner},
      startLocation: args['startLocation'] as String?,
      endLocation: args['endLocation'] as String?,
      notes: args['notes'] as String?,
      links: links,
      attachments: attachments,
      attachmentMeta:
          _withAttachmentMeta(const {}, [args['attachments']]),
      createdAt: now,
      updatedAt: now,
      lastModifiedAt: now,
      lastModifiedSource: 'mcp',
    );

    _trips[trip.id] = trip;
    _stays[trip.id] = [];
    _activities[trip.id] = [];
    _flights[trip.id] = [];

    if (_isAuthenticated) {
      try {
        await _firestore.createTrip(trip);
        await _firestore.saveTripInvite(trip);
      } catch (e) {
        stderr.writeln('Warning: Failed to save trip to Firestore: $e');
      }
    }

    return _json({
      'message': _isAuthenticated
          ? 'Trip created successfully via MCP and saved to Cloud Firestore.'
          : 'Trip created in sample mode (in-memory only; not saved to Firestore).',
      'trip': trip.toMap(),
    });
  }

  Future<Map<String, dynamic>> _handleUpdateTrip(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final existing = _trips[tripId];
    if (existing == null) return _error('Trip "$tripId" not found.');

    List<String>? updatedLinks;
    if (args.containsKey('links')) {
      updatedLinks = _parseStringList(args['links']);
    } else if (args.containsKey('addLinks')) {
      final toAdd = _parseStringList(args['addLinks']);
      if (toAdd.isNotEmpty) {
        updatedLinks = {...existing.links, ...toAdd}.toList();
      }
    }

    List<String>? updatedAttachments;
    if (args.containsKey('attachments')) {
      updatedAttachments = _parseStringList(args['attachments']);
    } else if (args.containsKey('addAttachments')) {
      final toAdd = _parseStringList(args['addAttachments']);
      if (toAdd.isNotEmpty) {
        updatedAttachments = {...existing.attachments, ...toAdd}.toList();
      }
    }

    final updated = existing.copyWith(
      title: args['title'] as String?,
      destination: args['destination'] as String?,
      startDate: args['startDate'] != null
          ? DateTime.parse(args['startDate'] as String)
          : null,
      endDate: args['endDate'] != null
          ? DateTime.parse(args['endDate'] as String)
          : null,
      coverImageUrl: args['coverImageUrl'] as String?,
      startLocation: args['startLocation'] as String?,
      endLocation: args['endLocation'] as String?,
      notes: args.containsKey('notes') ? (args['notes'] as String?) : existing.notes,
      links: updatedLinks,
      attachments: updatedAttachments,
      attachmentMeta: _withAttachmentMeta(
        existing.attachmentMeta,
        [args['attachments'], args['addAttachments']],
      ),
      updatedAt: DateTime.now(),
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'mcp',
    );

    _trips[tripId] = updated;

    if (_isAuthenticated) {
      try {
        await _firestore.saveTrip(updated);
      } catch (e) {
        stderr.writeln('Warning: Failed to update trip in Firestore: $e');
      }
    }

    return _json({
      'message': _isAuthenticated
          ? 'Trip updated successfully via MCP and saved to Cloud Firestore.'
          : 'Trip updated in sample mode (in-memory only; not saved to Firestore).',
      'trip': updated.toMap(),
    });
  }

  Future<Map<String, dynamic>> _handleSetDayLocations(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (trip == null) return _error('Trip "$tripId" not found.');

    final from = DateTime.tryParse('${args['date']}');
    final until =
        args['untilDate'] == null ? from : DateTime.tryParse('${args['untilDate']}');
    if (from == null || until == null || until.isBefore(from)) {
      return _error('"date" and "untilDate" must be dates as YYYY-MM-DD, the '
          'earlier one first.');
    }
    final dates = [
      for (var d = from; !d.isAfter(until); d = DateTime(d.year, d.month, d.day + 1))
        Trip.dateToKey(d),
    ];
    if (dates.length > 366) return _error('These are too many days.');
    final locations = (args['locations'] as List?)?.map((e) => '$e').toList();
    final otherNames = (args['otherCountries'] as List?)?.map((e) => '$e').toList();
    final mainName = args['mainCountry'] as String?;
    if (locations == null && otherNames == null && mainName == null) {
      return _error('Give "mainCountry", "otherCountries" or "locations".');
    }

    final codes = <String, String>{};
    for (final name in [?mainName, ...?otherNames]) {
      final country = Country.byCode(name) ?? Country.byName(name);
      if (country == null) {
        final close = Country.similarTo(name).map((c) => c.name).join(', ');
        return _error('"$name" is not a country of the list, so nothing was '
            'changed. ${close.isEmpty ? 'Use its English name or its ISO 3166-1 code.' : 'Did you mean $close?'} '
            'Other places go in "locations".');
      }
      codes[name] = country.code;
    }

    final dayLocations = {...trip.dayLocations};
    final dayCountries = {...trip.dayCountries};
    final worked = otherNames != null && mainName == null
        ? countriesByDay(
            trip,
            stays: _staysOf(trip),
            flights: _flightsOf(trip),
            activities: _activitiesOf(trip),
          )
        : const <DayCountries>[];
    for (final date in dates) {
      if (locations != null) dayLocations[date] = locations;
      if (locations?.isEmpty ?? false) dayLocations.remove(date);
      if (codes.isEmpty && otherNames == null) continue;
      final main = codes[mainName] ??
          dayCountries[date]?.firstOrNull ??
          worked
              .where((d) => Trip.dateToKey(d.date) == date)
              .firstOrNull
              ?.main;
      if (main == null) {
        return _error('$date has no main country yet, so give "mainCountry" too. '
            'Nothing was changed.');
      }
      dayCountries[date] = {
        main,
        ...otherNames?.map((name) => codes[name]!) ??
            (dayCountries[date] ?? const []).skip(1),
      }.toList();
    }

    final updated = trip.copyWith(
      dayLocations: dayLocations,
      dayCountries: dayCountries,
      updatedAt: DateTime.now(),
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'mcp',
    );
    if (_isAuthenticated) {
      var saved = false;
      try {
        // Only these, so that nothing else goes back to what it was
        saved = await _firestore.updateDocument('trips/$tripId', {
          'dayLocations': updated.dayLocations,
          'dayCountries': updated.dayCountries,
          'updatedAt': updated.updatedAt.toIso8601String(),
          'lastModifiedAt': updated.updatedAt.toIso8601String(),
          'lastModifiedSource': 'mcp',
        });
      } on StoreUnavailable {
        // Said below
      }
      if (!saved) {
        return _error('The places could not be saved right now. Nothing was '
            'changed. Try again in a moment.');
      }
    }
    _trips[tripId] = updated;

    final when = dates.length == 1 ? dates.first : '${dates.first} to ${dates.last}';
    return _json({
      'message': _isAuthenticated
          ? 'Day locations updated via MCP for $when and saved to Cloud Firestore.'
          : 'Day locations updated in-memory for $when (sample mode; not saved to Firestore).',
      'date': dates.first,
      if (dates.length > 1) 'untilDate': dates.last,
      'locations': ?locations,
      if (dayCountries[dates.first] case final set?)
        'countries': [for (final code in set) Country.nameOf(code)],
    });
  }

  // The plans of a trip with those shared ones it takes part in, as loaded
  List<T> _withShared<T>(Trip trip, List<T>? own, Map<String, List<T>> shared,
          bool Function(T) applies) =>
      [
        ...?own,
        if (_isInLiveGroup(trip)) ...?shared[trip.groupId!]?.where(applies),
      ];
  List<Stay> _staysOf(Trip trip) => _withShared(trip, _stays[trip.id],
      _groupStays, (s) => s.appliesToParty(trip.id));
  List<Flight> _flightsOf(Trip trip) => _withShared(trip, _flights[trip.id],
      _groupFlights, (f) => f.appliesToParty(trip.id));
  List<Activity> _activitiesOf(Trip trip) => _withShared(trip,
      _activities[trip.id], _groupActivities, (a) => a.appliesToParty(trip.id));

  Activity _activityFrom(Map<String, dynamic> args, String actId, String tripId,
      {required bool isVisible}) {
    final date = DateTime.parse(args['date'] as String);

    final catStr = (args['category'] as String?)?.toLowerCase() ?? 'attraction';
    final category = ActivityCategory.values.firstWhere(
      (c) => c.name.toLowerCase() == catStr,
      orElse: () => ActivityCategory.attraction,
    );

    final statusStr = (args['bookingStatus'] as String?)?.toLowerCase() ?? 'planned';
    final bookingStatus = BookingStatus.values.firstWhere(
      (b) => b.name.toLowerCase() == statusStr,
      orElse: () => BookingStatus.planned,
    );

    final links = _parseStringList(args['links']);
    final attachments = _parseStringList(args['attachments']);
    final rawLocations = args['locations'] != null
        ? _parseStringList(args['locations'])
        : (args['location'] != null && (args['location'] as String).isNotEmpty
            ? [args['location'] as String]
            : const <String>[]);
    final location = args['location'] as String? ??
        (rawLocations.isNotEmpty ? rawLocations.first : null);

    return Activity(
      id: actId,
      tripId: tripId,
      date: date,
      startTime: args['startTime'] as String,
      endTime: args['endTime'] as String?,
      title: args['title'] as String,
      category: category,
      location: location,
      locations: rawLocations,
      notes: args['notes'] as String?,
      cost: (args['cost'] as num?)?.toDouble(),
      bookingStatus: bookingStatus,
      confirmationRef: args['confirmationRef'] as String?,
      ticketUrl: args['ticketUrl'] as String?,
      links: links,
      attachments: attachments,
      attachmentMeta:
          _withAttachmentMeta(const {}, [args['attachments']]),
      mealType: args['mealType'] as String?,
      stayId: args['stayId'] as String?,
      flightId: args['flightId'] as String?,
      isVisibleToGroup: args['isVisibleToGroup'] as bool? ?? isVisible,
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'mcp',
    );
  }

  Future<Map<String, dynamic>> _handleCreateActivity(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (trip == null) return _error('Trip "$tripId" not found.');

    final actId = 'act_${_uuid.v4().substring(0, 8)}';
    final activity = _activityFrom(args, actId, tripId,
        isVisible:
            trip.groupDefaultVisibility == GroupVisibilityDefault.shared);

    final list = _activities.putIfAbsent(tripId, () => []);
    list.add(activity);

    if (_isAuthenticated) {
      try {
        await _firestore.saveActivity(activity);
      } catch (e) {
        stderr.writeln('Warning: Failed to save activity to Firestore: $e');
      }
    }

    return _json({
      'message': _isAuthenticated
          ? 'Activity created successfully via MCP and saved to Cloud Firestore.'
          : 'Activity created in sample trip (in-memory only; not saved to Firestore).',
      'activity': activity.toMap(),
    });
  }

  Future<Map<String, dynamic>> _handleUpdateActivity(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (_isAuthenticated && (_activities[tripId] == null || _activities[tripId]!.isEmpty)) {
      try {
        final remoteActs = await _firestore.getActivities(tripId);
        if (remoteActs != null) _activities[tripId] = remoteActs;
      } catch (_) {}
    }
    final activityId = args['activityId'] as String;
    final list = _activities[tripId];
    final personalIdx = list?.indexWhere((a) => a.id == activityId) ?? -1;

    bool isGroupTarget = false;
    List<Activity>? groupList;
    int groupIdx = -1;
    if (personalIdx == -1 && trip != null && trip.isInGroup) {
      await _syncGroupItemsIfNeeded(trip);
      groupList = _isInLiveGroup(trip) ? _groupActivities[trip.groupId!] : null;
      groupIdx = groupList?.indexWhere((a) => a.id == activityId) ?? -1;
      if (groupIdx != -1) {
        isGroupTarget = true;
      }
    }

    if (personalIdx == -1 && !isGroupTarget) {
      if (list == null && (groupList == null || groupList.isEmpty)) {
        return _error('No activities found for trip "$tripId".');
      }
      return _error('Activity "$activityId" not found.');
    }

    final existing = isGroupTarget ? groupList![groupIdx] : list![personalIdx];
    if (isGroupTarget &&
        !_mayChangeShared(
            trip, existing.ownerTripId, existing.ownedByCoordinators)) {
      return _ownershipDeniedError(
        'activity',
        existing.title,
        existing.id,
        existing.ownerPartyName,
        existing.ownerTripId,
      );
    }

    ActivityCategory? category;
    if (args['category'] != null) {
      final catStr = (args['category'] as String).toLowerCase();
      category = ActivityCategory.values.firstWhere(
        (c) => c.name.toLowerCase() == catStr,
        orElse: () => existing.category,
      );
    }

    BookingStatus? bookingStatus;
    if (args['bookingStatus'] != null) {
      final statusStr = (args['bookingStatus'] as String).toLowerCase();
      bookingStatus = BookingStatus.values.firstWhere(
        (b) => b.name.toLowerCase() == statusStr,
        orElse: () => existing.bookingStatus,
      );
    }

    List<String>? updatedLinks;
    if (args.containsKey('links')) {
      updatedLinks = _parseStringList(args['links']);
    }
    if (args.containsKey('addLinks')) {
      final toAdd = _parseStringList(args['addLinks']);
      updatedLinks = List<String>.from(updatedLinks ?? existing.links)..addAll(toAdd);
    }

    List<String>? updatedAttachments;
    if (args.containsKey('attachments')) {
      updatedAttachments = _parseStringList(args['attachments']);
    }
    if (args.containsKey('addAttachments')) {
      final toAdd = _parseStringList(args['addAttachments']);
      updatedAttachments = List<String>.from(updatedAttachments ?? existing.attachments)..addAll(toAdd);
    }

    List<String>? updatedLocations;
    if (args.containsKey('locations')) {
      updatedLocations = _parseStringList(args['locations']);
    }

    final ticketUrl = args.containsKey('ticketUrl')
        ? (args['ticketUrl'] as String?)
        : existing.ticketUrl;

    final updated = existing.copyWith(
      date: args['date'] != null ? DateTime.parse(args['date'] as String) : null,
      startTime: args['startTime'] as String?,
      endTime: args['endTime'] as String?,
      title: args['title'] as String?,
      category: category,
      location: args['location'] as String?,
      locations: updatedLocations,
      notes: args['notes'] as String?,
      cost: (args['cost'] as num?)?.toDouble(),
      bookingStatus: bookingStatus,
      confirmationRef: args['confirmationRef'] as String?,
      ticketUrl: ticketUrl,
      links: updatedLinks,
      attachments: updatedAttachments,
      attachmentMeta: _withAttachmentMeta(
        existing.attachmentMeta,
        [args['attachments'], args['addAttachments']],
      ),
      mealType: args['mealType'] as String?,
      isCompleted: args['isCompleted'] as bool?,
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'mcp',
    );

    if (isGroupTarget) {
      groupList![groupIdx] = updated;
    } else {
      list![personalIdx] = updated;
    }

    if (_isAuthenticated) {
      try {
        if (isGroupTarget && trip?.groupId != null) {
          await _firestore.saveGroupActivity(trip!.groupId!, updated);
        } else {
          await _firestore.saveActivity(updated);
        }
      } catch (e) {
        stderr.writeln('Warning: Failed to update activity in Firestore: $e');
      }
    }

    return _json({
      'message': _isAuthenticated
          ? 'Activity updated successfully via MCP and saved to Cloud Firestore.'
          : 'Activity updated in sample trip (in-memory only; not saved to Firestore).',
      'activity': _annotateItemMap(
        updated.toMap(),
        isGroupItem: updated.isGroupItem,
        ownerPartyName: updated.ownerPartyName,
        canEdit: !updated.isGroupItem ||
            _mayChangeShared(
                trip, updated.ownerTripId, updated.ownedByCoordinators),
      ),
    });
  }

  Future<Map<String, dynamic>> _handleDeleteActivity(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (_isAuthenticated && (_activities[tripId] == null || _activities[tripId]!.isEmpty)) {
      try {
        final remoteActs = await _firestore.getActivities(tripId);
        if (remoteActs != null) _activities[tripId] = remoteActs;
      } catch (_) {}
    }
    final activityId = args['activityId'] as String;
    final list = _activities[tripId];
    final personalIdx = list?.indexWhere((a) => a.id == activityId) ?? -1;

    if (personalIdx == -1 && trip != null && trip.isInGroup) {
      await _syncGroupItemsIfNeeded(trip);
      final groupList =
          _isInLiveGroup(trip) ? _groupActivities[trip.groupId!] : null;
      final groupIdx = groupList?.indexWhere((a) => a.id == activityId) ?? -1;
      if (groupIdx != -1) {
        final target = groupList![groupIdx];
        if (!_mayChangeShared(
            trip, target.ownerTripId, target.ownedByCoordinators)) {
          return _ownershipDeniedError(
            'activity',
            target.title,
            target.id,
            target.ownerPartyName,
            target.ownerTripId,
          );
        }
        groupList.removeAt(groupIdx);
        if (_isAuthenticated) {
          try {
            await _firestore.deleteGroupActivity(trip.groupId!, activityId);
          } catch (e) {
            stderr.writeln('Warning: Failed to delete group activity from Firestore: $e');
          }
        }
        return _json({
          'message': _isAuthenticated
              ? 'Group activity "$activityId" deleted via MCP and removed from Cloud Firestore.'
              : 'Group activity "$activityId" deleted (in-memory only).',
        });
      }
    }

    if (list == null) return _error('No activities found for trip "$tripId".');
    if (personalIdx == -1) return _error('Activity "$activityId" not found.');

    list.removeAt(personalIdx);

    if (_isAuthenticated) {
      try {
        await _firestore.deleteActivity(tripId, activityId);
      } catch (e) {
        stderr.writeln('Warning: Failed to delete activity from Firestore: $e');
      }
    }

    return _json({
      'message': _isAuthenticated
          ? 'Activity "$activityId" deleted via MCP and removed from Cloud Firestore.'
          : 'Activity "$activityId" deleted from sample trip (in-memory only).',
    });
  }

  Stay _stayFrom(Map<String, dynamic> args, String stayId, String tripId,
      {required bool isVisible}) {
    final typeStr = (args['type'] as String?)?.toLowerCase() ?? 'hotel';
    final stayType = StayType.values.firstWhere(
      (t) => t.name.toLowerCase() == typeStr,
      orElse: () => StayType.hotel,
    );

    final links = _parseStringList(args['links']);
    final attachments = _parseStringList(args['attachments']);

    return Stay(
      id: stayId,
      tripId: tripId,
      type: stayType,
      name: args['name'] as String,
      address: args['address'] as String?,
      checkInDate: DateTime.parse(args['checkInDate'] as String),
      checkInTime: args['checkInTime'] as String? ?? '15:00',
      checkOutDate: DateTime.parse(args['checkOutDate'] as String),
      checkOutTime: args['checkOutTime'] as String? ?? '11:00',
      confirmationCode: args['confirmationCode'] as String?,
      notes: args['notes'] as String?,
      links: links,
      attachments: attachments,
      attachmentMeta:
          _withAttachmentMeta(const {}, [args['attachments']]),
      isVisibleToGroup: args['isVisibleToGroup'] as bool? ?? isVisible,
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'mcp',
    );
  }

  Future<Map<String, dynamic>> _handleCreateStay(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (trip == null) return _error('Trip "$tripId" not found.');

    final stayId = 'stay_${_uuid.v4().substring(0, 8)}';
    final stay = _stayFrom(args, stayId, tripId,
        isVisible:
            trip.groupDefaultVisibility == GroupVisibilityDefault.shared);

    final list = _stays.putIfAbsent(tripId, () => []);
    list.add(stay);

    if (_isAuthenticated) {
      try {
        await _firestore.saveStay(stay);
      } catch (e) {
        stderr.writeln('Warning: Failed to save stay to Firestore: $e');
      }
    }

    return _json({
      'message': _isAuthenticated
          ? 'Stay created successfully via MCP and saved to Firestore.'
          : 'Stay created in sample trip (in-memory only; not saved to Firestore).',
      'stay': stay.toMap(),
    });
  }

  Future<Map<String, dynamic>> _handleUpdateStay(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (_isAuthenticated && (_stays[tripId] == null || _stays[tripId]!.isEmpty)) {
      try {
        final remoteStays = await _firestore.getStays(tripId);
        if (remoteStays != null) _stays[tripId] = remoteStays;
      } catch (_) {}
    }
    final stayId = args['stayId'] as String;
    final list = _stays[tripId];
    final personalIdx = list?.indexWhere((s) => s.id == stayId) ?? -1;

    bool isGroupTarget = false;
    List<Stay>? groupList;
    int groupIdx = -1;
    if (personalIdx == -1 && trip != null && trip.isInGroup) {
      await _syncGroupItemsIfNeeded(trip);
      groupList = _isInLiveGroup(trip) ? _groupStays[trip.groupId!] : null;
      groupIdx = groupList?.indexWhere((s) => s.id == stayId) ?? -1;
      if (groupIdx != -1) {
        isGroupTarget = true;
      }
    }

    if (personalIdx == -1 && !isGroupTarget) {
      if (list == null && (groupList == null || groupList.isEmpty)) {
        return _error('No stays found for trip "$tripId".');
      }
      return _error('Stay "$stayId" not found.');
    }

    final existing = isGroupTarget ? groupList![groupIdx] : list![personalIdx];
    if (isGroupTarget &&
        !_mayChangeShared(
            trip, existing.ownerTripId, existing.ownedByCoordinators)) {
      return _ownershipDeniedError(
        'stay',
        existing.name,
        existing.id,
        existing.ownerPartyName,
        existing.ownerTripId,
      );
    }

    List<String>? updatedLinks;
    if (args.containsKey('links')) {
      updatedLinks = _parseStringList(args['links']);
    }
    if (args.containsKey('addLinks')) {
      final toAdd = _parseStringList(args['addLinks']);
      updatedLinks = List<String>.from(updatedLinks ?? existing.links)..addAll(toAdd);
    }

    List<String>? updatedAttachments;
    if (args.containsKey('attachments')) {
      updatedAttachments = _parseStringList(args['attachments']);
    }
    if (args.containsKey('addAttachments')) {
      final toAdd = _parseStringList(args['addAttachments']);
      updatedAttachments = List<String>.from(updatedAttachments ?? existing.attachments)..addAll(toAdd);
    }

    final updated = existing.copyWith(
      name: args['name'] as String?,
      address: args['address'] as String?,
      checkInDate: args['checkInDate'] != null ? DateTime.parse(args['checkInDate']) : null,
      checkInTime: args['checkInTime'] as String?,
      checkOutDate: args['checkOutDate'] != null ? DateTime.parse(args['checkOutDate']) : null,
      checkOutTime: args['checkOutTime'] as String?,
      confirmationCode: args['confirmationCode'] as String?,
      notes: args['notes'] as String?,
      links: updatedLinks,
      attachments: updatedAttachments,
      attachmentMeta: _withAttachmentMeta(
        existing.attachmentMeta,
        [args['attachments'], args['addAttachments']],
      ),
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'mcp',
    );

    if (isGroupTarget) {
      groupList![groupIdx] = updated;
    } else {
      list![personalIdx] = updated;
    }

    if (_isAuthenticated) {
      try {
        if (isGroupTarget && trip?.groupId != null) {
          await _firestore.saveGroupStay(trip!.groupId!, updated);
        } else {
          await _firestore.saveStay(updated);
        }
      } catch (e) {
        stderr.writeln('Warning: Failed to update stay in Firestore: $e');
      }
    }

    return _json({
      'message': _isAuthenticated
          ? 'Stay updated successfully via MCP and saved to Firestore.'
          : 'Stay updated in sample trip (in-memory only; not saved to Firestore).',
      'stay': _annotateItemMap(
        updated.toMap(),
        isGroupItem: updated.isGroupItem,
        ownerPartyName: updated.ownerPartyName,
        canEdit: !updated.isGroupItem ||
            _mayChangeShared(
                trip, updated.ownerTripId, updated.ownedByCoordinators),
      ),
    });
  }

  Future<Map<String, dynamic>> _handleDeleteStay(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (_isAuthenticated && (_stays[tripId] == null || _stays[tripId]!.isEmpty)) {
      try {
        final remoteStays = await _firestore.getStays(tripId);
        if (remoteStays != null) _stays[tripId] = remoteStays;
      } catch (_) {}
    }
    final stayId = args['stayId'] as String;
    final list = _stays[tripId];
    final personalIdx = list?.indexWhere((s) => s.id == stayId) ?? -1;

    if (personalIdx == -1 && trip != null && trip.isInGroup) {
      await _syncGroupItemsIfNeeded(trip);
      final groupList =
          _isInLiveGroup(trip) ? _groupStays[trip.groupId!] : null;
      final groupIdx = groupList?.indexWhere((s) => s.id == stayId) ?? -1;
      if (groupIdx != -1) {
        final target = groupList![groupIdx];
        if (!_mayChangeShared(
            trip, target.ownerTripId, target.ownedByCoordinators)) {
          return _ownershipDeniedError(
            'stay',
            target.name,
            target.id,
            target.ownerPartyName,
            target.ownerTripId,
          );
        }
        groupList.removeAt(groupIdx);
        if (_isAuthenticated) {
          try {
            await _firestore.deleteGroupStay(trip.groupId!, stayId);
          } catch (e) {
            stderr.writeln('Warning: Failed to delete group stay from Firestore: $e');
          }
        }
        return _json({
          'message': _isAuthenticated
              ? 'Group stay "$stayId" deleted via MCP and removed from Firestore.'
              : 'Group stay "$stayId" deleted (in-memory only).',
        });
      }
    }

    if (list == null) return _error('No stays found for trip "$tripId".');
    if (personalIdx == -1) return _error('Stay "$stayId" not found.');

    list.removeAt(personalIdx);

    if (_isAuthenticated) {
      try {
        await _firestore.deleteStay(tripId, stayId);
      } catch (e) {
        stderr.writeln('Warning: Failed to delete stay from Firestore: $e');
      }
    }

    return _json({
      'message': _isAuthenticated
          ? 'Stay "$stayId" deleted via MCP and removed from Firestore.'
          : 'Stay "$stayId" deleted from sample trip (in-memory only).',
    });
  }

  Flight _flightFrom(Map<String, dynamic> args, String flightId, String tripId,
      {required bool isVisible}) {
    final links = _parseStringList(args['links']);
    final attachments = _parseStringList(args['attachments']);

    return Flight(
      id: flightId,
      tripId: tripId,
      airline: args['airline'] as String,
      flightNumber: args['flightNumber'] as String,
      departureAirport: args['departureAirport'] as String,
      arrivalAirport: args['arrivalAirport'] as String,
      departureTime: DateTime.parse(args['departureTime'] as String),
      arrivalTime: DateTime.parse(args['arrivalTime'] as String),
      terminal: args['terminal'] as String?,
      gate: args['gate'] as String?,
      seat: args['seat'] as String?,
      bookingRef: args['bookingRef'] as String?,
      notes: args['notes'] as String?,
      links: links,
      attachments: attachments,
      attachmentMeta:
          _withAttachmentMeta(const {}, [args['attachments']]),
      isOvernight: args['isOvernight'] as bool? ?? false,
      isNightStay: args['isNightStay'] as bool? ?? false,
      isVisibleToGroup: args['isVisibleToGroup'] as bool? ?? isVisible,
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'mcp',
    );
  }

  Future<Map<String, dynamic>> _handleCreateFlight(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (trip == null) return _error('Trip "$tripId" not found.');

    final flightId = 'fl_${_uuid.v4().substring(0, 8)}';
    final flight = _flightFrom(args, flightId, tripId,
        isVisible:
            trip.groupDefaultVisibility == GroupVisibilityDefault.shared);

    final list = _flights.putIfAbsent(tripId, () => []);
    list.add(flight);

    if (_isAuthenticated) {
      try {
        await _firestore.saveFlight(flight);
      } catch (e) {
        stderr.writeln('Warning: Failed to save flight to Firestore: $e');
      }
    }

    return _json({
      'message': _isAuthenticated
          ? 'Flight created successfully via MCP and saved to Firestore.'
          : 'Flight created in sample trip (in-memory only; not saved to Firestore).',
      'flight': flight.toMap(),
    });
  }

  Future<Map<String, dynamic>> _handleUpdateFlight(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (_isAuthenticated && (_flights[tripId] == null || _flights[tripId]!.isEmpty)) {
      try {
        final remoteFlights = await _firestore.getFlights(tripId);
        if (remoteFlights != null) _flights[tripId] = remoteFlights;
      } catch (_) {}
    }
    final flightId = args['flightId'] as String;
    final list = _flights[tripId];
    final personalIdx = list?.indexWhere((f) => f.id == flightId) ?? -1;

    bool isGroupTarget = false;
    List<Flight>? groupList;
    int groupIdx = -1;
    if (personalIdx == -1 && trip != null && trip.isInGroup) {
      await _syncGroupItemsIfNeeded(trip);
      groupList = _isInLiveGroup(trip) ? _groupFlights[trip.groupId!] : null;
      groupIdx = groupList?.indexWhere((f) => f.id == flightId) ?? -1;
      if (groupIdx != -1) {
        isGroupTarget = true;
      }
    }

    if (personalIdx == -1 && !isGroupTarget) {
      if (list == null && (groupList == null || groupList.isEmpty)) {
        return _error('No flights found for trip "$tripId".');
      }
      return _error('Flight "$flightId" not found.');
    }

    final existing = isGroupTarget ? groupList![groupIdx] : list![personalIdx];
    if (isGroupTarget &&
        !_mayChangeShared(
            trip, existing.ownerTripId, existing.ownedByCoordinators)) {
      return _ownershipDeniedError(
        'flight',
        '${existing.airline} ${existing.flightNumber}',
        existing.id,
        existing.ownerPartyName,
        existing.ownerTripId,
      );
    }

    List<String>? updatedLinks;
    if (args.containsKey('links')) {
      updatedLinks = _parseStringList(args['links']);
    }
    if (args.containsKey('addLinks')) {
      final toAdd = _parseStringList(args['addLinks']);
      updatedLinks = List<String>.from(updatedLinks ?? existing.links)..addAll(toAdd);
    }

    List<String>? updatedAttachments;
    if (args.containsKey('attachments')) {
      updatedAttachments = _parseStringList(args['attachments']);
    }
    if (args.containsKey('addAttachments')) {
      final toAdd = _parseStringList(args['addAttachments']);
      updatedAttachments = List<String>.from(updatedAttachments ?? existing.attachments)..addAll(toAdd);
    }

    final updated = existing.copyWith(
      airline: args['airline'] as String?,
      flightNumber: args['flightNumber'] as String?,
      departureAirport: args['departureAirport'] as String?,
      arrivalAirport: args['arrivalAirport'] as String?,
      departureTime: args['departureTime'] != null ? DateTime.parse(args['departureTime']) : null,
      arrivalTime: args['arrivalTime'] != null ? DateTime.parse(args['arrivalTime']) : null,
      terminal: args['terminal'] as String?,
      gate: args['gate'] as String?,
      seat: args['seat'] as String?,
      bookingRef: args['bookingRef'] as String?,
      notes: args['notes'] as String?,
      links: updatedLinks,
      attachments: updatedAttachments,
      attachmentMeta: _withAttachmentMeta(
        existing.attachmentMeta,
        [args['attachments'], args['addAttachments']],
      ),
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'mcp',
    );

    if (isGroupTarget) {
      groupList![groupIdx] = updated;
    } else {
      list![personalIdx] = updated;
    }

    if (_isAuthenticated) {
      try {
        if (isGroupTarget && trip?.groupId != null) {
          await _firestore.saveGroupFlight(trip!.groupId!, updated);
        } else {
          await _firestore.saveFlight(updated);
        }
      } catch (e) {
        stderr.writeln('Warning: Failed to update flight in Firestore: $e');
      }
    }

    return _json({
      'message': _isAuthenticated
          ? 'Flight updated successfully via MCP and saved to Firestore.'
          : 'Flight updated in sample trip (in-memory only; not saved to Firestore).',
      'flight': _annotateItemMap(
        updated.toMap(),
        isGroupItem: updated.isGroupItem,
        ownerPartyName: updated.ownerPartyName,
        canEdit: !updated.isGroupItem ||
            _mayChangeShared(
                trip, updated.ownerTripId, updated.ownedByCoordinators),
      ),
    });
  }

  Future<Map<String, dynamic>> _handleDeleteFlight(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (_isAuthenticated && (_flights[tripId] == null || _flights[tripId]!.isEmpty)) {
      try {
        final remoteFlights = await _firestore.getFlights(tripId);
        if (remoteFlights != null) _flights[tripId] = remoteFlights;
      } catch (_) {}
    }
    final flightId = args['flightId'] as String;
    final list = _flights[tripId];
    final personalIdx = list?.indexWhere((f) => f.id == flightId) ?? -1;

    if (personalIdx == -1 && trip != null && trip.isInGroup) {
      await _syncGroupItemsIfNeeded(trip);
      final groupList =
          _isInLiveGroup(trip) ? _groupFlights[trip.groupId!] : null;
      final groupIdx = groupList?.indexWhere((f) => f.id == flightId) ?? -1;
      if (groupIdx != -1) {
        final target = groupList![groupIdx];
        if (!_mayChangeShared(
            trip, target.ownerTripId, target.ownedByCoordinators)) {
          return _ownershipDeniedError(
            'flight',
            '${target.airline} ${target.flightNumber}',
            target.id,
            target.ownerPartyName,
            target.ownerTripId,
          );
        }
        groupList.removeAt(groupIdx);
        if (_isAuthenticated) {
          try {
            await _firestore.deleteGroupFlight(trip.groupId!, flightId);
          } catch (e) {
            stderr.writeln('Warning: Failed to delete group flight from Firestore: $e');
          }
        }
        return _json({
          'message': _isAuthenticated
              ? 'Group flight "$flightId" deleted via MCP and removed from Firestore.'
              : 'Group flight "$flightId" deleted (in-memory only).',
        });
      }
    }

    if (list == null) return _error('No flights found for trip "$tripId".');
    if (personalIdx == -1) return _error('Flight "$flightId" not found.');

    list.removeAt(personalIdx);

    if (_isAuthenticated) {
      try {
        await _firestore.deleteFlight(tripId, flightId);
      } catch (e) {
        stderr.writeln('Warning: Failed to delete flight from Firestore: $e');
      }
    }

    return _json({
      'message': _isAuthenticated
          ? 'Flight "$flightId" deleted via MCP and removed from Firestore.'
          : 'Flight "$flightId" deleted from sample trip (in-memory only).',
    });
  }

  // ---------------------------------------------------------------------------
  // PRIMARY USE CASE: Apply Proposed Daily Itinerary
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> _handleApplySuggestedItinerary(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final requestedTripId = args['tripId'] as String?;
    final tripId = _resolveTripId(requestedTripId);

    final trip = _trips[tripId];
    if (trip == null) return _error('Trip "$tripId" not found.');

    final dateStr = args['date'] as String?;
    if (dateStr == null || dateStr.isEmpty) return _error('date (YYYY-MM-DD) is required.');

    final targetDate = DateTime.parse(dateStr);
    final bool clearExisting = args['clearExistingActivities'] as bool? ?? false;
    final now = DateTime.now();

    // Ensure remote collections are loaded if authenticated
    if (_isAuthenticated) {
      if (_activities[tripId] == null || _activities[tripId]!.isEmpty) {
        try {
          final remoteActs = await _firestore.getActivities(tripId);
          if (remoteActs != null) _activities[tripId] = remoteActs;
        } catch (_) {}
      }
      if (_stays[tripId] == null || _stays[tripId]!.isEmpty) {
        try {
          final remoteStays = await _firestore.getStays(tripId);
          if (remoteStays != null) _stays[tripId] = remoteStays;
        } catch (_) {}
      }
      if (_flights[tripId] == null || _flights[tripId]!.isEmpty) {
        try {
          final remoteFlights = await _firestore.getFlights(tripId);
          if (remoteFlights != null) _flights[tripId] = remoteFlights;
        } catch (_) {}
      }
    }

    // 1. Clear existing activities for this date if explicitly requested
    final actList = _activities.putIfAbsent(tripId, () => []);
    if (clearExisting) {
      final toRemove = actList.where((a) =>
          a.date.year == targetDate.year &&
          a.date.month == targetDate.month &&
          a.date.day == targetDate.day).toList();
      if (_isAuthenticated) {
        for (final oldAct in toRemove) {
          try {
            await _firestore.deleteActivity(tripId, oldAct.id);
          } catch (_) {}
        }
      }
      actList.removeWhere((a) => toRemove.contains(a));
    }

    // 2. Add or update proposed activities
    final rawActivities = (args['activities'] as List<dynamic>?) ?? [];
    final appliedActivities = <Activity>[];
    final updatedActivities = <String>[];
    final createdActivities = <String>[];

    for (final raw in rawActivities) {
      final item = raw as Map<String, dynamic>;
      final title = item['title'] as String? ?? 'Planned Activity';
      final startTime = item['startTime'] as String? ?? '10:00';
      final endTime = item['endTime'] as String?;
      final location = item['location'] as String?;
      final notes = item['notes'] as String?;
      final cost = (item['cost'] as num?)?.toDouble();
      final mealType = item['mealType'] as String?;
      final ticketUrl = item['ticketUrl'] as String?;
      final confirmationRef = item['confirmationRef'] as String?;
      final links = _parseStringList(item['links']);
      final attachments = _parseStringList(item['attachments']);

      final catStr = (item['category'] as String?)?.toLowerCase() ?? 'attraction';
      final category = ActivityCategory.values.firstWhere(
        (c) => c.name.toLowerCase() == catStr,
        orElse: () => ActivityCategory.attraction,
      );

      final bookingStatus = BookingStatus.fromString(item['bookingStatus'] as String?);

      final matchIdx = clearExisting
          ? -1
          : _findMatchingActivityIndex(actList, targetDate, item, title, startTime);

      if (matchIdx != -1) {
        // Smart update existing activity instead of duplicating!
        final existing = actList[matchIdx];

        // Merge links & attachments without duplicates
        final mergedLinks = <String>{
          ...existing.links,
          ...links,
        }.toList();
        final mergedAttachments = <String>{
          ...existing.attachments,
          ...attachments,
        }.toList();

        // Merge notes intelligently
        String? updatedNotes = existing.notes;
        if (notes != null && notes.trim().isNotEmpty) {
          if (existing.notes == null || existing.notes!.trim().isEmpty) {
            updatedNotes = notes.trim();
          } else if (!existing.notes!.contains(notes.trim()) && !notes.trim().contains(existing.notes!)) {
            updatedNotes = '${existing.notes}\n${notes.trim()}';
          }
        }

        final updated = existing.copyWith(
          title: title.isNotEmpty ? title : existing.title,
          startTime: (item['startTime'] != null && startTime.isNotEmpty) ? startTime : existing.startTime,
          endTime: endTime ?? existing.endTime,
          category: (item['category'] != null) ? category : existing.category,
          location: (location != null && location.isNotEmpty) ? location : existing.location,
          notes: updatedNotes,
          cost: cost ?? existing.cost,
          bookingStatus: (item['bookingStatus'] != null) ? bookingStatus : existing.bookingStatus,
          confirmationRef: (confirmationRef != null && confirmationRef.isNotEmpty) ? confirmationRef : existing.confirmationRef,
          ticketUrl: (ticketUrl != null && ticketUrl.isNotEmpty) ? ticketUrl : existing.ticketUrl,
          links: mergedLinks,
          attachments: mergedAttachments,
          attachmentMeta: _withAttachmentMeta(
            existing.attachmentMeta,
            [item['attachments']],
          ),
          mealType: (item['mealType'] != null && mealType != null) ? mealType : existing.mealType,
          lastModifiedAt: now,
          lastModifiedSource: 'mcp',
        );

        actList[matchIdx] = updated;
        appliedActivities.add(updated);
        updatedActivities.add(updated.title);

        if (_isAuthenticated) {
          try {
            await _firestore.saveActivity(updated);
          } catch (e) {
            stderr.writeln('Warning: Failed to update activity in Firestore: $e');
          }
        }
      } else {
        // Create new activity
        final act = Activity(
          id: 'act_${_uuid.v4().substring(0, 8)}',
          tripId: tripId,
          date: targetDate,
          startTime: startTime,
          endTime: endTime,
          title: title,
          category: category,
          location: location,
          notes: notes,
          cost: cost,
          bookingStatus: bookingStatus,
          confirmationRef: confirmationRef,
          ticketUrl: ticketUrl,
          links: links,
          attachments: attachments,
          attachmentMeta:
              _withAttachmentMeta(const {}, [item['attachments']]),
          mealType: mealType,
          lastModifiedAt: now,
          lastModifiedSource: 'mcp',
        );

        actList.add(act);
        appliedActivities.add(act);
        createdActivities.add(act.title);

        if (_isAuthenticated) {
          try {
            await _firestore.saveActivity(act);
          } catch (e) {
            stderr.writeln('Warning: Failed to save activity to Firestore: $e');
          }
        }
      }
    }

    // Sort activities by time
    actList.sort((a, b) => a.startDateTime.compareTo(b.startDateTime));

    // 3. Update dayLocations if provided
    final rawLocations = args['locations'] as List<dynamic>?;
    List<String>? updatedLocations;
    if (rawLocations != null) {
      updatedLocations = rawLocations.map((e) => e.toString()).toList();
      final newLocationsMap = Map<String, List<String>>.from(trip.dayLocations);
      newLocationsMap[dateStr] = updatedLocations;
      final updatedTrip = trip.copyWith(
        dayLocations: newLocationsMap,
        updatedAt: now,
        lastModifiedAt: now,
        lastModifiedSource: 'mcp',
      );
      _trips[tripId] = updatedTrip;
      if (_isAuthenticated) {
        try {
          await _firestore.saveTrip(updatedTrip);
        } catch (e) {
          stderr.writeln('Warning: Failed to save trip locations to Firestore: $e');
        }
      }
    }

    // 4. Stays (if included)
    final rawStays = args['stays'] as List<dynamic>?;
    final appliedStays = <Stay>[];
    if (rawStays != null && rawStays.isNotEmpty) {
      final stayList = _stays.putIfAbsent(tripId, () => []);
      for (final raw in rawStays) {
        final item = raw as Map<String, dynamic>;
        final stayName = item['name'] as String? ?? 'Lodging';
        final checkInDate = DateTime.parse(item['checkInDate'] as String);
        final checkOutDate = DateTime.parse(item['checkOutDate'] as String);
        final stayLinks = _parseStringList(item['links']);
        final stayAttachments = _parseStringList(item['attachments']);

        final matchIdx = _findMatchingStayIndex(stayList, item, stayName, checkInDate);
        if (matchIdx != -1) {
          final existing = stayList[matchIdx];
          final mergedLinks = <String>{...existing.links, ...stayLinks}.toList();
          final mergedAttachments = <String>{...existing.attachments, ...stayAttachments}.toList();
          final updated = existing.copyWith(
            name: stayName,
            address: item['address'] as String? ?? existing.address,
            checkInDate: checkInDate,
            checkInTime: item['checkInTime'] as String? ?? existing.checkInTime,
            checkOutDate: checkOutDate,
            checkOutTime: item['checkOutTime'] as String? ?? existing.checkOutTime,
            confirmationCode: item['confirmationCode'] as String? ?? existing.confirmationCode,
            notes: item['notes'] as String? ?? existing.notes,
            links: mergedLinks,
            attachments: mergedAttachments,
            attachmentMeta: _withAttachmentMeta(
              existing.attachmentMeta,
              [item['attachments']],
            ),
            lastModifiedAt: now,
            lastModifiedSource: 'mcp',
          );
          stayList[matchIdx] = updated;
          appliedStays.add(updated);
          if (_isAuthenticated) {
            try {
              await _firestore.saveStay(updated);
            } catch (_) {}
          }
        } else {
          final stay = Stay(
            id: 'stay_${_uuid.v4().substring(0, 8)}',
            tripId: tripId,
            type: StayType.fromString(item['type'] as String?),
            name: stayName,
            address: item['address'] as String?,
            checkInDate: checkInDate,
            checkInTime: item['checkInTime'] as String? ?? '15:00',
            checkOutDate: checkOutDate,
            checkOutTime: item['checkOutTime'] as String? ?? '11:00',
            confirmationCode: item['confirmationCode'] as String?,
            notes: item['notes'] as String?,
            links: stayLinks,
            attachments: stayAttachments,
            attachmentMeta:
                _withAttachmentMeta(const {}, [item['attachments']]),
            lastModifiedAt: now,
            lastModifiedSource: 'mcp',
          );
          stayList.add(stay);
          appliedStays.add(stay);
          if (_isAuthenticated) {
            try {
              await _firestore.saveStay(stay);
            } catch (_) {}
          }
        }
      }
    }

    // 5. Flights (if included)
    final rawFlights = args['flights'] as List<dynamic>?;
    final appliedFlights = <Flight>[];
    if (rawFlights != null && rawFlights.isNotEmpty) {
      final flightList = _flights.putIfAbsent(tripId, () => []);
      for (final raw in rawFlights) {
        final item = raw as Map<String, dynamic>;
        final flightNumber = item['flightNumber'] as String? ?? '';
        final departureTime = DateTime.parse(item['departureTime'] as String);
        final flightLinks = _parseStringList(item['links']);
        final flightAttachments = _parseStringList(item['attachments']);

        final matchIdx = _findMatchingFlightIndex(flightList, item, flightNumber, departureTime);
        if (matchIdx != -1) {
          final existing = flightList[matchIdx];
          final mergedLinks = <String>{...existing.links, ...flightLinks}.toList();
          final mergedAttachments = <String>{...existing.attachments, ...flightAttachments}.toList();
          final updated = existing.copyWith(
            airline: item['airline'] as String? ?? existing.airline,
            flightNumber: flightNumber.isNotEmpty ? flightNumber : existing.flightNumber,
            departureAirport: item['departureAirport'] as String? ?? existing.departureAirport,
            arrivalAirport: item['arrivalAirport'] as String? ?? existing.arrivalAirport,
            departureTime: departureTime,
            arrivalTime: DateTime.parse(item['arrivalTime'] as String? ?? existing.arrivalTime.toIso8601String()),
            terminal: item['terminal'] as String? ?? existing.terminal,
            gate: item['gate'] as String? ?? existing.gate,
            seat: item['seat'] as String? ?? existing.seat,
            bookingRef: item['bookingRef'] as String? ?? existing.bookingRef,
            notes: item['notes'] as String? ?? existing.notes,
            links: mergedLinks,
            attachments: mergedAttachments,
            attachmentMeta: _withAttachmentMeta(
              existing.attachmentMeta,
              [item['attachments']],
            ),
            lastModifiedAt: now,
            lastModifiedSource: 'mcp',
          );
          flightList[matchIdx] = updated;
          appliedFlights.add(updated);
          if (_isAuthenticated) {
            try {
              await _firestore.saveFlight(updated);
            } catch (_) {}
          }
        } else {
          final flt = Flight(
            id: 'fl_${_uuid.v4().substring(0, 8)}',
            tripId: tripId,
            airline: item['airline'] as String,
            flightNumber: flightNumber,
            departureAirport: item['departureAirport'] as String,
            arrivalAirport: item['arrivalAirport'] as String,
            departureTime: departureTime,
            arrivalTime: DateTime.parse(item['arrivalTime'] as String),
            terminal: item['terminal'] as String?,
            gate: item['gate'] as String?,
            seat: item['seat'] as String?,
            bookingRef: item['bookingRef'] as String?,
            notes: item['notes'] as String?,
            links: flightLinks,
            attachments: flightAttachments,
            attachmentMeta:
                _withAttachmentMeta(const {}, [item['attachments']]),
            lastModifiedAt: now,
            lastModifiedSource: 'mcp',
          );
          flightList.add(flt);
          appliedFlights.add(flt);
          if (_isAuthenticated) {
            try {
              await _firestore.saveFlight(flt);
            } catch (_) {}
          }
        }
      }
    }

    // Build user-friendly human readable confirmation summary
    final buffer = StringBuffer();
    buffer.writeln('✨ Proposed daily itinerary successfully applied to Trippy!');
    buffer.writeln('Trip: ${trip.title} (${trip.destination})');
    buffer.writeln('Date: $dateStr');
    if (updatedLocations != null && updatedLocations.isNotEmpty) {
      buffer.writeln('Locations: ${updatedLocations.join(", ")}');
    }
    if (updatedActivities.isNotEmpty) {
      buffer.writeln('\nUpdated Existing Activities (${updatedActivities.length}):');
      for (final title in updatedActivities) {
        buffer.writeln('  • $title (updated in-place, preserved IDs & links)');
      }
    }
    if (createdActivities.isNotEmpty) {
      buffer.writeln('\nNew Activities Added (${createdActivities.length}):');
      for (final title in createdActivities) {
        buffer.writeln('  • $title (new activity created)');
      }
    }
    if (appliedStays.isNotEmpty) {
      buffer.writeln('\nStays (${appliedStays.length}):');
      for (final s in appliedStays) {
        buffer.writeln('  • ${s.name} (${s.checkInTime} check-in) (via MCP)');
      }
    }
    if (appliedFlights.isNotEmpty) {
      buffer.writeln('\nFlights (${appliedFlights.length}):');
      for (final f in appliedFlights) {
        buffer.writeln('  • ${f.airline} ${f.flightNumber}: ${f.departureAirport} → ${f.arrivalAirport} (via MCP)');
      }
    }
    if (_isAuthenticated) {
      buffer.writeln('\n✨ All changes saved to Cloud Firestore.');
    } else {
      buffer.writeln('\nℹ️ Applied to sample trip in-memory (unauthenticated mode). Changes will not persist.');
    }
    buffer.writeln('All objects stamped with lastModifiedSource="mcp" and timestamp.');

    return {
      'content': [
        {'type': 'text', 'text': buffer.toString()}
      ],
      'data': {
        'tripId': tripId,
        'date': dateStr,
        'activitiesCount': appliedActivities.length,
        'updatedActivitiesCount': updatedActivities.length,
        'createdActivitiesCount': createdActivities.length,
        'newActivitiesCount': createdActivities.length,
        'staysCount': appliedStays.length,
        'flightsCount': appliedFlights.length,
        'activities': appliedActivities.map((a) => a.toMap()).toList(),
        'stays': appliedStays.map((s) => s.toMap()).toList(),
        'flights': appliedFlights.map((f) => f.toMap()).toList(),
      },
    };
  }

  // ---------------------------------------------------------------------------
  // Matching Helpers
  // ---------------------------------------------------------------------------

  String _normalizeString(String str) =>
      str.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  int _findMatchingActivityIndex(
    List<Activity> list,
    DateTime targetDate,
    Map<String, dynamic> item,
    String proposedTitle,
    String proposedStartTime,
  ) {
    // 1. Explicit ID match
    final explicitId = (item['id'] ?? item['activityId']) as String?;
    if (explicitId != null && explicitId.isNotEmpty) {
      final idx = list.indexWhere((a) => a.id == explicitId);
      if (idx != -1) return idx;
    }

    final pNorm = _normalizeString(proposedTitle);
    if (pNorm.isEmpty) return -1;

    // Check candidate activities on the same date
    final sameDayIndices = <int>[];
    for (int i = 0; i < list.length; i++) {
      final a = list[i];
      if (a.date.year == targetDate.year &&
          a.date.month == targetDate.month &&
          a.date.day == targetDate.day) {
        sameDayIndices.add(i);
      }
    }

    // 2. Exact normalized title match on the same day
    for (final i in sameDayIndices) {
      final a = list[i];
      if (_normalizeString(a.title) == pNorm) {
        return i;
      }
    }

    // 3. Substring / containment match on the same day
    for (final i in sameDayIndices) {
      final a = list[i];
      final aNorm = _normalizeString(a.title);
      if (aNorm.isNotEmpty) {
        if (aNorm.contains(pNorm) || pNorm.contains(aNorm)) {
          final shorter = aNorm.length < pNorm.length ? aNorm.length : pNorm.length;
          if (shorter >= 4) {
            return i;
          }
        }
      }
    }

    // 4. Time match + location overlap on the same day
    final proposedLocation = (item['location'] as String?)?.trim();
    if (proposedLocation != null && proposedLocation.isNotEmpty) {
      final locNorm = _normalizeString(proposedLocation);
      for (final i in sameDayIndices) {
        final a = list[i];
        if (a.location != null && a.location!.isNotEmpty) {
          final aLocNorm = _normalizeString(a.location!);
          if (aLocNorm.contains(locNorm) || locNorm.contains(aLocNorm)) {
            if (a.startTime == proposedStartTime) {
              return i;
            }
          }
        }
      }
    }

    return -1;
  }

  int _findMatchingStayIndex(
    List<Stay> list,
    Map<String, dynamic> item,
    String proposedName,
    DateTime checkInDate,
  ) {
    final explicitId = (item['id'] ?? item['stayId']) as String?;
    if (explicitId != null && explicitId.isNotEmpty) {
      final idx = list.indexWhere((s) => s.id == explicitId);
      if (idx != -1) return idx;
    }

    final pNorm = _normalizeString(proposedName);
    if (pNorm.isEmpty) return -1;

    for (int i = 0; i < list.length; i++) {
      final s = list[i];
      if (_normalizeString(s.name) == pNorm) {
        return i;
      }
    }

    for (int i = 0; i < list.length; i++) {
      final s = list[i];
      final sNorm = _normalizeString(s.name);
      if (sNorm.isNotEmpty) {
        if (sNorm.contains(pNorm) || pNorm.contains(sNorm)) {
          final shorter = sNorm.length < pNorm.length ? sNorm.length : pNorm.length;
          if (shorter >= 5) {
            return i;
          }
        }
      }
    }

    return -1;
  }

  int _findMatchingFlightIndex(
    List<Flight> list,
    Map<String, dynamic> item,
    String flightNumber,
    DateTime departureTime,
  ) {
    final explicitId = (item['id'] ?? item['flightId']) as String?;
    if (explicitId != null && explicitId.isNotEmpty) {
      final idx = list.indexWhere((f) => f.id == explicitId);
      if (idx != -1) return idx;
    }

    final fNorm = _normalizeString(flightNumber);
    if (fNorm.isEmpty) return -1;

    for (int i = 0; i < list.length; i++) {
      final f = list[i];
      if (_normalizeString(f.flightNumber) == fNorm) {
        if (f.departureTime.year == departureTime.year &&
            f.departureTime.month == departureTime.month &&
            f.departureTime.day == departureTime.day) {
          return i;
        }
      }
    }

    return -1;
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  List<String> _parseStringList(dynamic raw) {
    if (raw == null) return [];
    if (raw is List) {
      final result = <String>[];
      for (final item in raw) {
        if (item is String) {
          final trimmed = item.trim();
          if (trimmed.isNotEmpty) result.add(trimmed);
        } else if (item is Map) {
          final label = item['label'] ?? item['title'] ?? item['name'];
          final url = item['url'] ?? item['link'] ?? item['path'] ?? item['uri'];
          if (label != null && url != null && label.toString().trim().isNotEmpty) {
            result.add('${label.toString().trim()}|${url.toString().trim()}');
          } else if (url != null && url.toString().trim().isNotEmpty) {
            result.add(url.toString().trim());
          } else if (label != null && label.toString().trim().isNotEmpty) {
            result.add(label.toString().trim());
          }
        } else if (item != null) {
          final str = item.toString().trim();
          if (str.isNotEmpty) result.add(str);
        }
      }
      return result;
    } else if (raw is String) {
      final trimmed = raw.trim();
      return trimmed.isNotEmpty ? [trimmed] : [];
    }
    return [];
  }

  /// [existing] plus the optional `category` and `isPinned` given with any
  /// structured attachment object in [rawLists].
  Map<String, AttachmentMeta> _withAttachmentMeta(
    Map<String, AttachmentMeta> existing,
    List<dynamic> rawLists,
  ) {
    var result = existing;
    for (final item in rawLists.whereType<List>().expand((list) => list)) {
      if (item is! Map) continue;
      final category = AttachmentCategory.tryParse(item['category']);
      final isPinned = item['isPinned'];
      if (category == null && isPinned is! bool) continue;
      // The entry exactly as it is stored, so both lead to the same key.
      final stored = _parseStringList([item]);
      if (stored.isEmpty) continue;
      result = result.withMeta(
        stored.first,
        result.of(stored.first).copyWith(
              category: category,
              isPinned: isPinned is bool ? isPinned : null,
            ),
      );
    }
    return result;
  }

  Map<String, dynamic> _json(Map<String, dynamic> result) {
    final data = {
      ...result,
      // So that the assistant can say for whom it did this
      if (_coordinated case final trip? when trip.travelers.isNotEmpty)
        'inTripOf': trip.travelerNames,
    };
    return {
      'content': [
        {
          'type': 'text',
          'text': const JsonEncoder.withIndent('  ').convert(data),
        }
      ],
      'data': data,
    };
  }

  Future<Map<String, dynamic>> _handleAddLink(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final rawUrl = (args['url'] as String?)?.trim();
    final label = (args['label'] as String?)?.trim();
    final isAttachment = args['isAttachment'] as bool? ?? false;
    if (rawUrl == null || rawUrl.isEmpty) {
      return _error('A valid "url" is required.');
    }

    final (found, problem) = await _findTarget(args);
    if (found == null) return problem!;

    final formattedLink = (label != null && label.isNotEmpty) ? '$label|$rawUrl' : rawUrl;
    final linkMeta = [
      [
        {
          'url': rawUrl,
          'category': args['category'],
          'isPinned': args['isPinned'],
        },
      ],
    ];
    final links = isAttachment ? found.links : [...found.links, formattedLink];
    final attachments =
        isAttachment ? [...found.attachments, formattedLink] : found.attachments;
    final ok = await found.save(
      links,
      attachments,
      isAttachment ? _withAttachmentMeta(found.meta, linkMeta) : found.meta,
    );
    if (!ok) {
      return _error('Failed to save ${found.kind} link to Firestore. Please check permissions.');
    }
    return _json({
      'message': 'Link added successfully to ${found.kind} "${found.name}"!',
      'targetType': found.type,
      'targetId': found.id,
      'targetName': found.name,
      'linkAdded': formattedLink,
      'links': links,
      'attachments': attachments,
    });
  }

  // ---------------------------------------------------------------------------
  // Finding what a link or file is added to
  // ---------------------------------------------------------------------------

  /// Finds the flight, stay, activity or trip that [args] name, or says why
  /// not.
  ///
  /// With [forFile], the target must be named clearly, is read again from the
  /// database, and for a group item of another party it is the own party's
  /// details of that item.
  Future<(_Target?, Map<String, dynamic>?)> _findTarget(
    Map<String, dynamic> args, {
    bool forFile = false,
  }) async {
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (trip == null) return (null, _error('Trip "$tripId" not found.'));
    final type = (args['targetType'] as String? ?? 'stay').toLowerCase().trim();
    if (type != 'trip') await _syncGroupItemsIfNeeded(trip, force: forFile);

    return switch (type) {
      'trip' => (
          (
            type: type,
            kind: type,
            id: trip.id,
            name: trip.title,
            links: trip.links,
            attachments: trip.attachments,
            meta: trip.attachmentMeta,
            save: (links, attachments, meta) async {
              final updated = _trips[tripId] = trip.copyWith(
                links: links,
                attachments: attachments,
                attachmentMeta: meta,
                updatedAt: DateTime.now(),
                lastModifiedAt: DateTime.now(),
                lastModifiedSource: 'mcp',
              );
              return !_isAuthenticated || await _firestore.saveTrip(updated);
            },
          ),
          null,
        ),
      'stay' => await _findItem<Stay>(
          args, trip, 'stay', 'stays', _stays, _groupStays,
          forFile: forFile,
          load: _firestore.getStays,
          about: (s) => (
            id: s.id,
            name: s.name,
            search: s.name,
            ownerTripId: s.ownerTripId,
            byCoordinators: s.ownedByCoordinators,
            ownerPartyName: s.ownerPartyName,
            links: s.links,
            attachments: s.attachments,
            meta: s.attachmentMeta,
            appliesHere: s.appliesToParty(trip.id),
          ),
          change: (s, links, attachments, meta) => s.copyWith(
            links: links,
            attachments: attachments,
            attachmentMeta: meta,
            lastModifiedAt: DateTime.now(),
            lastModifiedSource: 'mcp',
          ),
          store: _firestore.saveStay,
          storeInGroup: _firestore.saveGroupStay,
        ),
      'activity' => await _findItem<Activity>(
          args, trip, 'activity', 'activities', _activities, _groupActivities,
          forFile: forFile,
          load: _firestore.getActivities,
          about: (a) => (
            id: a.id,
            name: a.title,
            search: a.title,
            ownerTripId: a.ownerTripId,
            byCoordinators: a.ownedByCoordinators,
            ownerPartyName: a.ownerPartyName,
            links: a.links,
            attachments: a.attachments,
            meta: a.attachmentMeta,
            appliesHere: a.appliesToParty(trip.id),
          ),
          change: (a, links, attachments, meta) => a.copyWith(
            links: links,
            attachments: attachments,
            attachmentMeta: meta,
            lastModifiedAt: DateTime.now(),
            lastModifiedSource: 'mcp',
          ),
          store: _firestore.saveActivity,
          storeInGroup: _firestore.saveGroupActivity,
        ),
      'flight' => await _findItem<Flight>(
          args, trip, 'flight', 'flights', _flights, _groupFlights,
          forFile: forFile,
          load: _firestore.getFlights,
          about: (f) => (
            id: f.id,
            name: '${f.airline} ${f.flightNumber}',
            search: '${f.airline} ${f.flightNumber}',
            ownerTripId: f.ownerTripId,
            byCoordinators: f.ownedByCoordinators,
            ownerPartyName: f.ownerPartyName,
            links: f.links,
            attachments: f.attachments,
            meta: f.attachmentMeta,
            appliesHere: f.appliesToParty(trip.id),
          ),
          change: (f, links, attachments, meta) => f.copyWith(
            links: links,
            attachments: attachments,
            attachmentMeta: meta,
            lastModifiedAt: DateTime.now(),
            lastModifiedSource: 'mcp',
          ),
          store: _firestore.saveFlight,
          storeInGroup: _firestore.saveGroupFlight,
        ),
      _ => (
          null,
          _error('Unsupported targetType "$type". Supported values: "stay", "activity", "flight", or "trip".'),
        ),
    };
  }

  Future<(_Target?, Map<String, dynamic>?)> _findItem<T>(
    Map<String, dynamic> args,
    Trip trip,
    String type,
    String plural,
    Map<String, List<T>> own,
    Map<String, List<T>> ofGroups, {
    required bool forFile,
    required Future<List<T>?> Function(String tripId) load,
    required _About Function(T) about,
    required T Function(T, List<String>, List<String>, Map<String, AttachmentMeta>) change,
    required Future<bool> Function(T) store,
    required Future<bool> Function(String groupId, T) storeInGroup,
  }) async {
    if (_isAuthenticated && (forFile || (own[trip.id] ?? const []).isEmpty)) {
      final remote = await load(trip.id);
      if (remote != null) {
        own[trip.id] = remote;
      } else if (forFile) {
        return (null, _tripsUnavailableError());
      }
    }
    final list = own[trip.id] ?? <T>[];
    final groupId = _isInLiveGroup(trip) ? trip.groupId : null;
    final groupList = [
      for (final item in ofGroups[groupId] ?? <T>[])
        // A file must not end up on something the user does not see
        if (!forFile || about(item).appliesHere) item,
    ];

    final id = (args['targetId'] as String?)?.trim() ?? '';
    final name = (args['targetName'] as String?)?.trim().toLowerCase() ?? '';
    List<T> matching(List<T> items) => id.isNotEmpty
        ? items.where((x) => about(x).id == id).toList()
        : name.isNotEmpty
            ? items.where((x) => about(x).search.toLowerCase().contains(name)).toList()
            : const [];

    var inOwn = matching(list);
    if (id.isEmpty && name.isEmpty && !forFile && list.length == 1) inOwn = list;
    final inGroup = matching(groupList);
    if (forFile && inOwn.length + inGroup.length > 1) {
      return (
        null,
        _error('Several $plural fit. Use the "targetId" of one: '
            '${[...inOwn, ...inGroup].map((x) => '${about(x).name} (${about(x).id})').join(', ')}'),
      );
    }

    final item = inOwn.firstOrNull ?? inGroup.firstOrNull;
    if (item == null) {
      if (list.isEmpty && groupList.isEmpty) {
        return (null, _error('No $plural found for trip "${trip.id}".'));
      }
      return (
        null,
        _error('${type[0].toUpperCase()}${type.substring(1)} not found. '
            'Please provide a valid "targetId" or "targetName". Available '
            '$plural: ${[...list, ...groupList].map((x) => '${about(x).name} (${about(x).id})').join(', ')}'),
      );
    }

    final info = about(item);
    final isOfGroup = inOwn.isEmpty;
    if (isOfGroup &&
        !_mayChangeShared(trip, info.ownerTripId, info.byCoordinators)) {
      if (forFile) {
        return (await _partyDetails(trip, groupId!, type, plural, info), null);
      }
      return (
        null,
        _ownershipDeniedError(type, info.name, info.id, info.ownerPartyName, info.ownerTripId),
      );
    }
    return (
      (
        type: type,
        kind: isOfGroup ? 'group $type' : type,
        id: info.id,
        name: info.name,
        links: info.links,
        attachments: info.attachments,
        meta: info.meta,
        save: (links, attachments, meta) async {
          final updated = change(item, links, attachments, meta);
          final home = isOfGroup ? ofGroups[groupId]! : list;
          home[home.indexWhere((x) => about(x).id == info.id)] = updated;
          return !_isAuthenticated ||
              await (isOfGroup ? storeInGroup(groupId!, updated) : store(updated));
        },
      ),
      null,
    );
  }

  /// What the own party keeps with a group item of another party, such as its
  /// own boarding pass. Others in the group see it only if the user chose so
  /// in the app.
  Future<_Target> _partyDetails(
    Trip trip,
    String groupId,
    String type,
    String plural,
    _About item,
  ) async {
    final path = 'trip_groups/$groupId/$plural/${item.id}/party_details/${trip.id}';
    final stored = await _firestore.readDocument(path);
    final details = stored == null
        ? GroupPartyDetails(
            partyTripId: trip.id,
            partyDisplayName: trip.groupPartyName ?? 'Traveler',
            groupId: groupId,
            itemType: GroupItemType.fromString(type),
            itemId: item.id,
            updatedAt: DateTime.now(),
          )
        : GroupPartyDetails.fromMap(stored.data);
    return (
      type: type,
      kind: details.isSharedWithGroup
          ? "your party's details, shared with the group, of the group $type"
          : "your party's private details of the group $type",
      id: item.id,
      name: item.name,
      links: details.links,
      attachments: details.attachments,
      meta: details.attachmentMeta,
      save: (links, attachments, meta) async {
        final updated = details
            .copyWith(
              links: links,
              attachments: attachments,
              attachmentMeta: meta,
              updatedAt: DateTime.now(),
            )
            .toMap();
        try {
          if (stored == null) {
            await _firestore.createDocument(path, updated);
            return true;
          }
          return await _firestore.updateDocument(path, updated,
              ifUnchangedSince: stored.version);
        } on StoreUnavailable {
          return false;
        }
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Files
  // ---------------------------------------------------------------------------

  static const uploadLinkLasts = Duration(minutes: 15);

  /// Next to the codes of the sign-in, which the database deletes by itself.
  static String _uploadPath(String token) =>
      'mcp_codes/upload_${FirestoreRestClient.hashPat(token)}';

  Map<String, dynamic>? _noFiles() => _isAuthenticated
      ? null
      : _error('Files can only be added to trips of a signed-in user, not to the sample trip.');

  Future<Map<String, dynamic>> _handleUploadAttachment(Map<String, dynamic> args) async {
    if (_noFiles() case final problem?) return problem;
    final data = args['data'] as String?;
    final passed = args['file'] is Map ? args['file'] as Map : null;
    final address = args['fileUrl'] as String?;
    if ([data, passed, address].nonNulls.length != 1) {
      return _error('Give the file in exactly one way: "fileUrl", "file" or "data".');
    }
    // Before a large download, which would be for nothing
    if (DocumentTools.isForFile(args)) {
      final checked = await _withDocuments((tools) async {
        await tools.fileTarget(args);
        return const {};
      });
      if (checked['isError'] == true) return checked;
    } else {
      final (found, problem) = await _findTarget(args, forFile: true);
      if (found == null) return problem!;
    }

    final url = Uri.tryParse((address ?? passed?['download_url'] ?? '').toString().trim());
    if (data == null && url == null) return _error('The address of the file is not valid.');
    try {
      final bytes = data != null ? decodeFile(data) : await _download(url!);
      // The trip may have changed during the download
      if (data == null) await _syncRemoteTripsForCurrentUser();
      final name = args['fileName'] ??
          passed?['file_name'] ??
          (address != null ? url!.pathSegments.lastOrNull : null);
      return await attachFile(args, bytes, name: name?.toString(), wasWritten: data != null);
    } on FileProblem catch (e) {
      return _error(e.text);
    }
  }

  /// Stores [bytes] and adds them to what [args] name. The caller must have
  /// checked that the user may change the trip.
  Future<Map<String, dynamic>> attachFile(
    Map<String, dynamic> args,
    Uint8List bytes, {
    String? name,
    bool wasWritten = false,
  }) async {
    if (DocumentTools.isForFile(args)) {
      return _withDocuments((tools) =>
          tools.saveFile(args, bytes, name: name, wasWritten: wasWritten));
    }
    final label = (args['label'] as String? ?? '')
        .replaceAll(RegExp(r'[|\s]+'), ' ')
        .trim();
    final CheckedFile file;
    try {
      file = checkFile(
        bytes,
        name: name != null && name.trim().isNotEmpty ? name : label,
        wasWritten: wasWritten,
      );
    } on FileProblem catch (e) {
      return _error(e.text);
    }

    // Read again, as receiving the file can take long
    final (found, problem) = await _findTarget(args, forFile: true);
    if (found == null) return problem!;
    if (found.attachments.length >= 100) {
      return _error('"${found.name}" already has 100 attachments, which is the limit.');
    }

    final tripId = _resolveTripId(args['tripId'] as String?);
    final path = 'trips/$tripId/attachments/'
        '${DateTime.now().microsecondsSinceEpoch}_${file.name}';
    final url = await _firestore.storeFile(path, file.bytes,
        mimeType: file.mimeType, owner: _currentUserId);
    if (url == null) {
      return _error('The file could not be stored, and nothing was added. Try again in a moment.');
    }

    final entry = label.isEmpty
        ? url
        : '${label.length > 200 ? label.substring(0, 200) : label}|$url';
    final saved = await found.save(
      found.links,
      [...found.attachments, entry],
      found.meta.withMeta(
        entry,
        AttachmentMeta(
          category: AttachmentCategory.tryParse(args['category']),
          isPinned: args['isPinned'] == true,
          mimeType: file.mimeType,
        ),
      ),
    );
    if (!saved) {
      await _firestore.removeFile(path);
      return _error('The file could not be added to ${found.kind} "${found.name}". Try again in a moment.');
    }
    return _json({
      'message': 'File added to ${found.kind} "${found.name}". The user can open it in Trippy.',
      'targetType': found.type,
      'targetId': found.id,
      'targetName': found.name,
      'fileName': file.name,
      'mimeType': file.mimeType,
      'sizeBytes': file.bytes.length,
      'sha256': sha256.convert(file.bytes).toString(),
      'attachment': entry,
    });
  }

  Future<Map<String, dynamic>> _handleCreateUploadLink(Map<String, dynamic> args) async {
    if (_noFiles() case final problem?) return problem;
    final server = publicUrl;
    if (server == null) {
      return _error('This server has no public address for uploads. Use trippy_upload_attachment.');
    }
    final Map<String, Object?> target;
    final String targetName;
    if (DocumentTools.isForFile(args)) {
      String? name;
      final checked = await _withDocuments((tools) async {
        name = (await tools.fileTarget(args)).name;
        return const {};
      });
      if (name == null) return checked;
      targetName = name!;
      target = {
        for (final key in [
          'tripId', 'targetType', 'targetId', 'travelerId', 'countries', //
          'alsoInTrips', 'category', 'fileName',
        ])
          key: ?args[key],
      };
    } else {
      final (found, problem) = await _findTarget(args, forFile: true);
      if (found == null) return problem!;
      targetName = found.name;
      target = {
        'tripId': _resolveTripId(args['tripId'] as String?),
        'targetType': found.type,
        'targetId': found.id,
        for (final key in ['fileName', 'label', 'category', 'isPinned'])
          key: ?args[key],
      };
    }

    final random = Random.secure();
    final token = base64Url
        .encode([for (var i = 0; i < 32; i++) random.nextInt(256)])
        .replaceAll('=', '');
    final ends = DateTime.now().add(uploadLinkLasts);
    await _firestore.createDocument(_uploadPath(token), {
      'userId': _currentUserId,
      'target': target,
      'expiresAt': ends.toUtc().toIso8601String(),
      'deleteAt': FirestoreTime(ends.add(const Duration(days: 1))),
    });
    final url = '$server/upload/$token/';
    return _json({
      'message': 'Send the file with a PUT request, its bytes as the body and its '
          'name at the end of the address. The link works once.',
      'uploadUrl': url,
      'command': "curl -T 'FILE' '$url'",
      'maxBytes': maxFileBytes - 1,
      'expiresAt': ends.toUtc().toIso8601String(),
      'targetName': targetName,
    });
  }

  /// Whether [token] is of a link that still works. Asked before the file is
  /// received.
  Future<bool> isUploadOpen(String token) async =>
      await _openUpload(token) != null;

  Future<({Map<String, dynamic> data, String version})?> _openUpload(String token) async {
    final link = await _firestore.readDocument(_uploadPath(token));
    if (link == null || link.data['usedAt'] != null) return null;
    final ends = DateTime.tryParse('${link.data['expiresAt']}');
    return ends != null && DateTime.now().isBefore(ends) ? link : null;
  }

  /// Adds a file that was sent to an upload link. Null if the link does not
  /// work any more. Only for a new service, which becomes that of the user.
  Future<Map<String, dynamic>?> receiveUpload(
    String token,
    Uint8List bytes, {
    String? name,
  }) async {
    final link = await _openUpload(token);
    if (link == null) return null;
    final path = _uploadPath(token);
    // Only one of several uploads at the same time gets it
    if (!await _firestore.updateDocument(
      path,
      {'usedAt': DateTime.now().toUtc().toIso8601String()},
      ifUnchangedSince: link.version,
    )) {
      return null;
    }

    Map<String, dynamic> result;
    try {
      signInAssistant(link.data['userId'] as String, canChange: true);
      final args = Map<String, dynamic>.from(link.data['target'] as Map);
      // The user may have lost access to the trip since
      result = await _checkTripAccess('trippy_upload_attachment', args) ??
          await attachFile(args, bytes,
              name: name != null && name.isNotEmpty ? name : args['fileName'] as String?);
    } catch (e) {
      stderr.writeln('An upload failed: ${e.runtimeType}');
      result = _error('The file could not be added. Try again in a moment.');
    }
    // So that the link can be used again with a better file
    if (result['isError'] == true) {
      await _firestore.updateDocument(path, {'usedAt': null});
    }
    return result;
  }

  Map<String, dynamic> _error(String errorMsg) => {
        'isError': true,
        'content': [
          {'type': 'text', 'text': 'Error: $errorMsg'}
        ],
      };
}

/// Something that links and attachments can be added to
typedef _Target = ({
  String type,

  /// The type in words, such as "group stay"
  String kind,
  String id,
  String name,
  List<String> links,
  List<String> attachments,
  Map<String, AttachmentMeta> meta,

  /// Returns false if it could not be saved
  Future<bool> Function(
    List<String> links,
    List<String> attachments,
    Map<String, AttachmentMeta> meta,
  ) save,
});

/// What flights, stays and activities have in common here
typedef _About = ({
  String id,
  String name,
  String search,
  String? ownerTripId,
  bool byCoordinators,
  String? ownerPartyName,
  List<String> links,
  List<String> attachments,
  Map<String, AttachmentMeta> meta,
  bool appliesHere,
});
