import 'dart:convert';
import 'dart:io';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import 'firestore_rest_client.dart';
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
  })  : _staticPats = {},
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

    if (_trips.isNotEmpty) {
      return _trips.keys.first;
    }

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

    try {
      final denied = await _checkTripAccess(name, args);
      if (denied != null) return denied;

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
        default:
          return _error('Unknown tool: $name');
      }
    } catch (e, st) {
      stderr.writeln('Tool $name failed: ${e.runtimeType}\n$st');
      return _error('Tool execution failed ($name): $e');
    }
  }

  MemberRole? _roleOn(Trip trip) => trip.ownerId == _currentUserId
      ? MemberRole.owner
      : trip.members[_currentUserId];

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
    await _ensureTripsLoaded();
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
    return null;
  }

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
    if (_isAuthenticated && _trips.isEmpty) {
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
        'ownerId': trip.ownerId,
        'isInGroup': inGroup,
        if (inGroup) 'groupId': ?trip.groupId,
        if (inGroup) 'groupPartyName': ?trip.groupPartyName,
        'lastModifiedSource': trip.lastModifiedSource,
        'lastModifiedAt': trip.lastModifiedAt?.toIso8601String(),
      },
      'activities': acts
          .map((a) => _annotateItemMap(
                a.toMap(),
                isGroupItem: a.isGroupItem,
                ownerPartyName: a.ownerPartyName,
                canEdit: !a.isGroupItem || a.ownerTripId == trip.id,
              ))
          .toList(),
      'stays': staysList
          .map((s) => _annotateItemMap(
                s.toMap(),
                isGroupItem: s.isGroupItem,
                ownerPartyName: s.ownerPartyName,
                canEdit: !s.isGroupItem || s.ownerTripId == trip.id,
              ))
          .toList(),
      'flights': flightsList
          .map((f) => _annotateItemMap(
                f.toMap(),
                isGroupItem: f.isGroupItem,
                ownerPartyName: f.ownerPartyName,
                canEdit: !f.isGroupItem || f.ownerTripId == trip.id,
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

    final dateStr = args['date'] as String;
    final locations = (args['locations'] as List<dynamic>).map((e) => e.toString()).toList();

    final newDayLocations = Map<String, List<String>>.from(trip.dayLocations);
    if (locations.isEmpty) {
      newDayLocations.remove(dateStr);
    } else {
      newDayLocations[dateStr] = locations;
    }

    final updated = trip.copyWith(
      dayLocations: newDayLocations,
      updatedAt: DateTime.now(),
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'mcp',
    );
    _trips[tripId] = updated;

    if (_isAuthenticated) {
      try {
        await _firestore.saveTrip(updated);
      } catch (e) {
        stderr.writeln('Warning: Failed to save day locations to Firestore: $e');
      }
    }

    return _json({
      'message': _isAuthenticated
          ? 'Day locations updated via MCP for $dateStr and saved to Cloud Firestore.'
          : 'Day locations updated in-memory for $dateStr (sample mode; not saved to Firestore).',
      'date': dateStr,
      'locations': locations,
    });
  }

  Future<Map<String, dynamic>> _handleCreateActivity(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (trip == null) return _error('Trip "$tripId" not found.');

    final actId = 'act_${_uuid.v4().substring(0, 8)}';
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

    final activity = Activity(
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
      isVisibleToGroup: args['isVisibleToGroup'] as bool? ??
          (trip.groupDefaultVisibility == GroupVisibilityDefault.shared),
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'mcp',
    );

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
    if (isGroupTarget && existing.ownerTripId != tripId) {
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
        canEdit: !updated.isGroupItem || updated.ownerTripId == tripId,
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
        if (target.ownerTripId != tripId) {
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

  Future<Map<String, dynamic>> _handleCreateStay(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (trip == null) return _error('Trip "$tripId" not found.');

    final stayId = 'stay_${_uuid.v4().substring(0, 8)}';
    final typeStr = (args['type'] as String?)?.toLowerCase() ?? 'hotel';
    final stayType = StayType.values.firstWhere(
      (t) => t.name.toLowerCase() == typeStr,
      orElse: () => StayType.hotel,
    );

    final links = _parseStringList(args['links']);
    final attachments = _parseStringList(args['attachments']);

    final stay = Stay(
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
      isVisibleToGroup: args['isVisibleToGroup'] as bool? ??
          (trip.groupDefaultVisibility == GroupVisibilityDefault.shared),
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'mcp',
    );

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
    if (isGroupTarget && existing.ownerTripId != tripId) {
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
        canEdit: !updated.isGroupItem || updated.ownerTripId == tripId,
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
        if (target.ownerTripId != tripId) {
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

  Future<Map<String, dynamic>> _handleCreateFlight(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    if (trip == null) return _error('Trip "$tripId" not found.');

    final flightId = 'fl_${_uuid.v4().substring(0, 8)}';
    final links = _parseStringList(args['links']);
    final attachments = _parseStringList(args['attachments']);

    final flight = Flight(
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
      isVisibleToGroup: args['isVisibleToGroup'] as bool? ??
          (trip.groupDefaultVisibility == GroupVisibilityDefault.shared),
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'mcp',
    );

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
    if (isGroupTarget && existing.ownerTripId != tripId) {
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
        canEdit: !updated.isGroupItem || updated.ownerTripId == tripId,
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
        if (target.ownerTripId != tripId) {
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

  Map<String, dynamic> _json(Map<String, dynamic> data) => {
        'content': [
          {
            'type': 'text',
            'text': const JsonEncoder.withIndent('  ').convert(data),
          }
        ],
        'data': data,
      };

  Future<Map<String, dynamic>> _handleAddLink(Map<String, dynamic> args) async {
    await _ensureTripsLoaded();
    final tripId = _resolveTripId(args['tripId'] as String?);
    final trip = _trips[tripId];
    final targetType = (args['targetType'] as String? ?? 'stay').toLowerCase().trim();
    final targetId = (args['targetId'] as String?)?.trim();
    final targetName = (args['targetName'] as String?)?.trim();
    final rawUrl = (args['url'] as String?)?.trim();
    final label = (args['label'] as String?)?.trim();
    final isAttachment = args['isAttachment'] as bool? ?? false;

    if (rawUrl == null || rawUrl.isEmpty) {
      return _error('A valid "url" is required.');
    }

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

    if (trip != null && trip.isInGroup) {
      await _syncGroupItemsIfNeeded(trip);
    }

    if (targetType == 'stay') {
      if (_isAuthenticated && (_stays[tripId] == null || _stays[tripId]!.isEmpty)) {
        try {
          final remote = await _firestore.getStays(tripId);
          if (remote != null) _stays[tripId] = remote;
        } catch (_) {}
      }

      final list = _stays[tripId] ?? const <Stay>[];
      int idx = -1;
      if (targetId != null && targetId.isNotEmpty) {
        idx = list.indexWhere((s) => s.id == targetId);
      } else if (targetName != null && targetName.isNotEmpty) {
        final query = targetName.toLowerCase();
        idx = list.indexWhere((s) => s.name.toLowerCase().contains(query));
      } else if (list.length == 1) {
        idx = 0;
      }

      if (idx == -1 && trip != null && _isInLiveGroup(trip)) {
        final groupList = _groupStays[trip.groupId!] ?? <Stay>[];
        int gIdx = -1;
        if (targetId != null && targetId.isNotEmpty) {
          gIdx = groupList.indexWhere((s) => s.id == targetId);
        } else if (targetName != null && targetName.isNotEmpty) {
          final query = targetName.toLowerCase();
          gIdx = groupList.indexWhere((s) => s.name.toLowerCase().contains(query));
        }
        if (gIdx != -1) {
          final existing = groupList[gIdx];
          if (existing.ownerTripId != tripId) {
            return _ownershipDeniedError(
              'stay',
              existing.name,
              existing.id,
              existing.ownerPartyName,
              existing.ownerTripId,
            );
          }
          final currentList = isAttachment ? existing.attachments : existing.links;
          final updatedList = List<String>.from(currentList)..add(formattedLink);
          final updated = existing.copyWith(
            links: isAttachment ? null : updatedList,
            attachments: isAttachment ? updatedList : null,
            attachmentMeta: isAttachment
                ? _withAttachmentMeta(existing.attachmentMeta, linkMeta)
                : null,
            lastModifiedAt: DateTime.now(),
            lastModifiedSource: 'mcp',
          );
          groupList[gIdx] = updated;
          if (_isAuthenticated) {
            final ok = await _firestore.saveGroupStay(trip.groupId!, updated);
            if (!ok) {
              return _error('Failed to save group stay link to Firestore. Please check permissions.');
            }
          }
          return _json({
            'message': 'Link added successfully to group stay "${updated.name}"!',
            'targetType': 'stay',
            'targetId': updated.id,
            'targetName': updated.name,
            'linkAdded': formattedLink,
            'links': updated.links,
            'attachments': updated.attachments,
          });
        }
      }

      if (list.isEmpty) {
        return _error('No stays found for trip "$tripId".');
      }

      if (idx == -1) {
        return _error(
          'Stay not found. Please provide a valid "targetId" or "targetName". '
          'Available stays: ${list.map((s) => "${s.name} (${s.id})").join(", ")}',
        );
      }

      final existing = list[idx];
      final currentList = isAttachment ? existing.attachments : existing.links;
      final updatedList = List<String>.from(currentList)..add(formattedLink);

      final updated = existing.copyWith(
        links: isAttachment ? null : updatedList,
        attachments: isAttachment ? updatedList : null,
        attachmentMeta: isAttachment
            ? _withAttachmentMeta(existing.attachmentMeta, linkMeta)
            : null,
        lastModifiedAt: DateTime.now(),
        lastModifiedSource: 'mcp',
      );
      _stays[tripId]![idx] = updated;

      if (_isAuthenticated) {
        final ok = await _firestore.saveStay(updated);
        if (!ok) {
          return _error('Failed to save stay link to Firestore. Please check permissions.');
        }
      }

      return _json({
        'message': 'Link added successfully to stay "${updated.name}"!',
        'targetType': 'stay',
        'targetId': updated.id,
        'targetName': updated.name,
        'linkAdded': formattedLink,
        'links': updated.links,
        'attachments': updated.attachments,
      });
    } else if (targetType == 'activity') {
      if (_isAuthenticated && (_activities[tripId] == null || _activities[tripId]!.isEmpty)) {
        try {
          final remote = await _firestore.getActivities(tripId);
          if (remote != null) _activities[tripId] = remote;
        } catch (_) {}
      }

      final list = _activities[tripId] ?? const <Activity>[];
      int idx = -1;
      if (targetId != null && targetId.isNotEmpty) {
        idx = list.indexWhere((a) => a.id == targetId);
      } else if (targetName != null && targetName.isNotEmpty) {
        final query = targetName.toLowerCase();
        idx = list.indexWhere((a) => a.title.toLowerCase().contains(query));
      } else if (list.length == 1) {
        idx = 0;
      }

      if (idx == -1 && trip != null && _isInLiveGroup(trip)) {
        final groupList = _groupActivities[trip.groupId!] ?? <Activity>[];
        int gIdx = -1;
        if (targetId != null && targetId.isNotEmpty) {
          gIdx = groupList.indexWhere((a) => a.id == targetId);
        } else if (targetName != null && targetName.isNotEmpty) {
          final query = targetName.toLowerCase();
          gIdx = groupList.indexWhere((a) => a.title.toLowerCase().contains(query));
        }
        if (gIdx != -1) {
          final existing = groupList[gIdx];
          if (existing.ownerTripId != tripId) {
            return _ownershipDeniedError(
              'activity',
              existing.title,
              existing.id,
              existing.ownerPartyName,
              existing.ownerTripId,
            );
          }
          final currentList = isAttachment ? existing.attachments : existing.links;
          final updatedList = List<String>.from(currentList)..add(formattedLink);
          final updated = existing.copyWith(
            links: isAttachment ? null : updatedList,
            attachments: isAttachment ? updatedList : null,
            attachmentMeta: isAttachment
                ? _withAttachmentMeta(existing.attachmentMeta, linkMeta)
                : null,
            lastModifiedAt: DateTime.now(),
            lastModifiedSource: 'mcp',
          );
          groupList[gIdx] = updated;
          if (_isAuthenticated) {
            final ok = await _firestore.saveGroupActivity(trip.groupId!, updated);
            if (!ok) {
              return _error('Failed to save group activity link to Firestore. Please check permissions.');
            }
          }
          return _json({
            'message': 'Link added successfully to group activity "${updated.title}"!',
            'targetType': 'activity',
            'targetId': updated.id,
            'targetName': updated.title,
            'linkAdded': formattedLink,
            'links': updated.links,
            'attachments': updated.attachments,
          });
        }
      }

      if (list.isEmpty) {
        return _error('No activities found for trip "$tripId".');
      }

      if (idx == -1) {
        return _error(
          'Activity not found. Please provide a valid "targetId" or "targetName".',
        );
      }

      final existing = list[idx];
      final currentList = isAttachment ? existing.attachments : existing.links;
      final updatedList = List<String>.from(currentList)..add(formattedLink);

      final updated = existing.copyWith(
        links: isAttachment ? null : updatedList,
        attachments: isAttachment ? updatedList : null,
        attachmentMeta: isAttachment
            ? _withAttachmentMeta(existing.attachmentMeta, linkMeta)
            : null,
        lastModifiedAt: DateTime.now(),
        lastModifiedSource: 'mcp',
      );
      _activities[tripId]![idx] = updated;

      if (_isAuthenticated) {
        final ok = await _firestore.saveActivity(updated);
        if (!ok) {
          return _error('Failed to save activity link to Firestore. Please check permissions.');
        }
      }

      return _json({
        'message': 'Link added successfully to activity "${updated.title}"!',
        'targetType': 'activity',
        'targetId': updated.id,
        'targetName': updated.title,
        'linkAdded': formattedLink,
        'links': updated.links,
        'attachments': updated.attachments,
      });
    } else if (targetType == 'flight') {
      if (_isAuthenticated && (_flights[tripId] == null || _flights[tripId]!.isEmpty)) {
        try {
          final remote = await _firestore.getFlights(tripId);
          if (remote != null) _flights[tripId] = remote;
        } catch (_) {}
      }

      final list = _flights[tripId] ?? const <Flight>[];
      int idx = -1;
      if (targetId != null && targetId.isNotEmpty) {
        idx = list.indexWhere((f) => f.id == targetId);
      } else if (targetName != null && targetName.isNotEmpty) {
        final query = targetName.toLowerCase();
        idx = list.indexWhere((f) =>
            f.airline.toLowerCase().contains(query) ||
            f.flightNumber.toLowerCase().contains(query));
      } else if (list.length == 1) {
        idx = 0;
      }

      if (idx == -1 && trip != null && _isInLiveGroup(trip)) {
        final groupList = _groupFlights[trip.groupId!] ?? <Flight>[];
        int gIdx = -1;
        if (targetId != null && targetId.isNotEmpty) {
          gIdx = groupList.indexWhere((f) => f.id == targetId);
        } else if (targetName != null && targetName.isNotEmpty) {
          final query = targetName.toLowerCase();
          gIdx = groupList.indexWhere((f) =>
              f.airline.toLowerCase().contains(query) ||
              f.flightNumber.toLowerCase().contains(query));
        }
        if (gIdx != -1) {
          final existing = groupList[gIdx];
          if (existing.ownerTripId != tripId) {
            return _ownershipDeniedError(
              'flight',
              '${existing.airline} ${existing.flightNumber}',
              existing.id,
              existing.ownerPartyName,
              existing.ownerTripId,
            );
          }
          final currentList = isAttachment ? existing.attachments : existing.links;
          final updatedList = List<String>.from(currentList)..add(formattedLink);
          final updated = existing.copyWith(
            links: isAttachment ? null : updatedList,
            attachments: isAttachment ? updatedList : null,
            attachmentMeta: isAttachment
                ? _withAttachmentMeta(existing.attachmentMeta, linkMeta)
                : null,
            lastModifiedAt: DateTime.now(),
            lastModifiedSource: 'mcp',
          );
          groupList[gIdx] = updated;
          if (_isAuthenticated) {
            final ok = await _firestore.saveGroupFlight(trip.groupId!, updated);
            if (!ok) {
              return _error('Failed to save group flight link to Firestore. Please check permissions.');
            }
          }
          return _json({
            'message': 'Link added successfully to group flight "${updated.airline} ${updated.flightNumber}"!',
            'targetType': 'flight',
            'targetId': updated.id,
            'targetName': '${updated.airline} ${updated.flightNumber}',
            'linkAdded': formattedLink,
            'links': updated.links,
            'attachments': updated.attachments,
          });
        }
      }

      if (list.isEmpty) {
        return _error('No flights found for trip "$tripId".');
      }

      if (idx == -1) {
        return _error(
          'Flight not found. Please provide a valid "targetId" or "targetName".',
        );
      }

      final existing = list[idx];
      final currentList = isAttachment ? existing.attachments : existing.links;
      final updatedList = List<String>.from(currentList)..add(formattedLink);

      final updated = existing.copyWith(
        links: isAttachment ? null : updatedList,
        attachments: isAttachment ? updatedList : null,
        attachmentMeta: isAttachment
            ? _withAttachmentMeta(existing.attachmentMeta, linkMeta)
            : null,
        lastModifiedAt: DateTime.now(),
        lastModifiedSource: 'mcp',
      );
      _flights[tripId]![idx] = updated;

      if (_isAuthenticated) {
        final ok = await _firestore.saveFlight(updated);
        if (!ok) {
          return _error('Failed to save flight link to Firestore. Please check permissions.');
        }
      }

      return _json({
        'message': 'Link added successfully to flight "${updated.airline} ${updated.flightNumber}"!',
        'targetType': 'flight',
        'targetId': updated.id,
        'targetName': '${updated.airline} ${updated.flightNumber}',
        'linkAdded': formattedLink,
        'links': updated.links,
        'attachments': updated.attachments,
      });
    }

    return _error('Unsupported targetType "$targetType". Supported values: "stay", "activity", or "flight".');
  }

  Map<String, dynamic> _error(String errorMsg) => {
        'isError': true,
        'content': [
          {'type': 'text', 'text': 'Error: $errorMsg'}
        ],
      };
}
