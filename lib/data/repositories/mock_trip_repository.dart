import 'dart:async';
import '../../models/models.dart';
import 'trip_group_link.dart';
import 'trip_repository.dart';

class MockTripRepository implements TripRepository {
  final List<Trip> _trips = [];
  final Map<String, List<Stay>> _stays = {};
  final Map<String, List<Activity>> _activities = {};
  final Map<String, List<Flight>> _flights = {};

  // Group Trips state
  final Map<String, TripGroup> _groups = {};
  final Map<String, GroupInvitePreview> _groupInvites = {};
  final Map<String, List<Activity>> _groupActivities = {};
  final Map<String, List<Stay>> _groupStays = {};
  final Map<String, List<Flight>> _groupFlights = {};
  // Key: "$groupId|${itemType.collectionName}|$itemId" -> Map<partyTripId, GroupPartyDetails>
  final Map<String, Map<String, GroupPartyDetails>> _groupPartyDetails = {};

  /// Every photo album, by id; [PhotoAlbum.groupId] says where it is stored.
  final Map<String, PhotoAlbum> _photoAlbums = {};
  final StreamController<void> _photoAlbumsChanged =
      StreamController<void>.broadcast();

  final StreamController<List<Trip>> _tripsController =
      StreamController<List<Trip>>.broadcast();
  final Map<String, StreamController<List<Stay>>> _staysControllers = {};
  final Map<String, StreamController<List<Activity>>> _activitiesControllers = {};
  final Map<String, StreamController<List<Flight>>> _flightsControllers = {};
  final Map<String, StreamController<TripGroup?>> _groupControllers = {};
  final StreamController<void> _groupsChanged =
      StreamController<void>.broadcast();
  final Map<String, StreamController<List<Activity>>> _groupActivitiesControllers = {};
  final Map<String, StreamController<List<Stay>>> _groupStaysControllers = {};
  final Map<String, StreamController<List<Flight>>> _groupFlightsControllers = {};
  final Map<String, StreamController<List<GroupPartyDetails>>>
      _groupPartyDetailsControllers = {};

  MockTripRepository() {
    _seedInitialData();
  }

  void _seedInitialData() {
    final now = DateTime.now();
    final day1 = DateTime(now.year, now.month, now.day + 15);
    final day2 = day1.add(const Duration(days: 1));
    final day3 = day1.add(const Duration(days: 2));
    final day4 = day1.add(const Duration(days: 3));
    final day5 = day1.add(const Duration(days: 4));

    final trip1 = Trip(
      id: 'trip_japan_2026',
      title: 'Japan Odyssey: Tokyo & Kyoto',
      destination: 'Tokyo & Kyoto, Japan',
      startDate: day1,
      endDate: day5,
      coverImageUrl:
          'https://images.unsplash.com/photo-1503899036084-c55cdd92da26?auto=format&fit=crop&w=1200&q=80',
      ownerId: 'user_current',
      inviteCode: 'TYO-8821',
      defaultInviteRole: MemberRole.editor,
      members: {
        'user_current': MemberRole.owner,
        'user_alex': MemberRole.editor,
        'user_sam': MemberRole.viewer,
      },
      dayLocations: {
        Trip.dateToKey(day1): ['Japan', 'Tokyo'],
        Trip.dateToKey(day2): ['Japan', 'Tokyo'],
        Trip.dateToKey(day3): ['Japan', 'Kyoto'],
        Trip.dateToKey(day4): ['Japan', 'Kyoto'],
        Trip.dateToKey(day5): ['Japan', 'Osaka'],
      },
      startLocation: 'San Francisco, CA',
      endLocation: 'San Francisco, CA',
      createdAt: now.subtract(const Duration(days: 10)),
      updatedAt: now,
    );

    _trips.add(trip1);

    // Stays
    final staysList = [
      Stay(
        id: 'stay_01',
        tripId: trip1.id,
        type: StayType.hotel,
        name: 'Grand Hyatt Tokyo',
        address: '6-10-3 Roppongi, Minato City, Tokyo',
        checkInDate: day1,
        checkInTime: '15:00',
        checkOutDate: day3,
        checkOutTime: '11:00',
        confirmationCode: 'GH-82910',
        notes: 'Requested high floor non-smoking view of Tokyo Tower',
      ),
      Stay(
        id: 'stay_02',
        tripId: trip1.id,
        type: StayType.hotel,
        name: 'The Celestine Kyoto Gion',
        address: '572 Komatsucho, Higashiyama Ward, Kyoto',
        checkInDate: day3,
        checkInTime: '15:00',
        checkOutDate: day5,
        checkOutTime: '11:00',
        confirmationCode: 'CEL-4491',
        notes: 'Includes traditional Japanese breakfast',
      ),
    ];
    _stays[trip1.id] = staysList;

    // Activities
    final activitiesList = [
      // Day 1
      Activity(
        id: 'act_101',
        tripId: trip1.id,
        date: day1,
        startTime: '09:30',
        endTime: '10:45',
        title: 'Arrival at Tokyo Haneda (HND)',
        category: ActivityCategory.transport,
        location: 'Haneda Airport Terminal 3',
        bookingStatus: BookingStatus.ticketed,
        confirmationRef: 'ANA-9921',
      ),
      Activity(
        id: 'act_102',
        tripId: trip1.id,
        date: day1,
        startTime: '11:30',
        endTime: '12:30',
        title: 'Keikyu Airport Line & Monorail to Hotel',
        category: ActivityCategory.transport,
        location: 'Haneda to Roppongi',
        bookingStatus: BookingStatus.planned,
      ),
      Activity(
        id: 'act_103',
        tripId: trip1.id,
        date: day1,
        startTime: '15:00',
        title: 'Check-in & Unpack at Grand Hyatt',
        category: ActivityCategory.attraction,
        location: 'Grand Hyatt Tokyo Lobby',
        bookingStatus: BookingStatus.booked,
      ),
      Activity(
        id: 'act_104',
        tripId: trip1.id,
        date: day1,
        startTime: '18:30',
        endTime: '21:00',
        title: 'Shibuya Crossing & Izakaya Alley',
        category: ActivityCategory.dining,
        location: 'Shibuya Nonbei Yokocho',
        bookingStatus: BookingStatus.planned,
        notes: 'Try yakitori and local craft beers',
      ),

      // Day 2
      Activity(
        id: 'act_201',
        tripId: trip1.id,
        date: day2,
        startTime: '08:30',
        endTime: '10:00',
        title: 'Tsukiji Outer Market Food Crawl',
        category: ActivityCategory.dining,
        location: 'Tsukiji, Chuo City',
        bookingStatus: BookingStatus.planned,
        notes: 'Tamagoyaki & fresh sashimi bowl',
      ),
      Activity(
        id: 'act_202',
        tripId: trip1.id,
        date: day2,
        startTime: '10:30',
        endTime: '13:00',
        title: 'Senso-ji Temple & Asakusa Walking Tour',
        category: ActivityCategory.attraction,
        location: 'Asakusa, Taito City',
        bookingStatus: BookingStatus.ticketed,
        confirmationRef: 'SENSO-440',
      ),
      Activity(
        id: 'act_203',
        tripId: trip1.id,
        date: day2,
        startTime: '14:30',
        endTime: '17:00',
        title: 'Akihabara Electric Town & Retro Games',
        category: ActivityCategory.entertainment,
        location: 'Soto-Kanda, Chiyoda City',
        bookingStatus: BookingStatus.planned,
      ),
      Activity(
        id: 'act_204',
        tripId: trip1.id,
        date: day2,
        startTime: '19:00',
        endTime: '21:30',
        title: 'Roppongi Hills Mori Tower Observation Deck',
        category: ActivityCategory.attraction,
        location: 'Tokyo City View 52F',
        bookingStatus: BookingStatus.booked,
        confirmationRef: 'MORI-9102',
      ),

      // Day 3
      Activity(
        id: 'act_301',
        tripId: trip1.id,
        date: day3,
        startTime: '10:00',
        endTime: '12:15',
        title: 'Shinkansen Nozomi Bullet Train to Kyoto',
        category: ActivityCategory.transport,
        location: 'Tokyo Station -> Kyoto Station',
        bookingStatus: BookingStatus.ticketed,
        confirmationRef: 'JR-BULLET-71',
        notes: 'Reserved Car 5, Seats 8D & 8E (Mount Fuji side!)',
      ),
      Activity(
        id: 'act_302',
        tripId: trip1.id,
        date: day3,
        startTime: '15:30',
        endTime: '18:30',
        title: 'Fushimi Inari-Taisha Sunset Hike',
        category: ActivityCategory.attraction,
        location: '68 Fukakusa Yabunouchicho, Fushimi Ward',
        bookingStatus: BookingStatus.planned,
        notes: 'Hike through the 10,000 Vermilion Torii Gates',
      ),

      // Day 4
      Activity(
        id: 'act_401',
        tripId: trip1.id,
        date: day4,
        startTime: '09:00',
        endTime: '11:30',
        title: 'Kinkaku-ji (The Golden Pavilion)',
        category: ActivityCategory.attraction,
        location: 'Kinkakujicho, Kita Ward, Kyoto',
        bookingStatus: BookingStatus.ticketed,
      ),
      Activity(
        id: 'act_402',
        tripId: trip1.id,
        date: day4,
        startTime: '13:00',
        endTime: '16:00',
        title: 'Arashiyama Bamboo Grove & Monkey Park',
        category: ActivityCategory.attraction,
        location: 'Sagatenryuji, Ukyo Ward',
        bookingStatus: BookingStatus.planned,
      ),
      Activity(
        id: 'act_403',
        tripId: trip1.id,
        date: day4,
        startTime: '19:00',
        endTime: '21:30',
        title: 'Gion Kaiseki Traditional Multi-Course Dinner',
        category: ActivityCategory.dining,
        location: 'Gion Hanamikoji, Higashiyama',
        bookingStatus: BookingStatus.booked,
        confirmationRef: 'KAISEKI-202',
      ),

      // Day 5
      Activity(
        id: 'act_501',
        tripId: trip1.id,
        date: day5,
        startTime: '10:00',
        endTime: '12:00',
        title: 'Nishiki Market Souvenir Shopping',
        category: ActivityCategory.dining,
        location: 'Nakagyo Ward, Kyoto',
        bookingStatus: BookingStatus.planned,
      ),
      Activity(
        id: 'act_502',
        tripId: trip1.id,
        date: day5,
        startTime: '16:00',
        endTime: '17:30',
        title: 'Haruka Express Train to Kansai Airport (KIX)',
        category: ActivityCategory.transport,
        location: 'Kyoto Station -> KIX Airport',
        bookingStatus: BookingStatus.ticketed,
        confirmationRef: 'HARUKA-550',
      ),
      Activity(
        id: 'act_503',
        tripId: trip1.id,
        date: day5,
        startTime: '21:15',
        title: 'Overnight Flight JL060 Departure to SFO',
        category: ActivityCategory.transport,
        location: 'Kansai Int Airport Terminal 1',
        bookingStatus: BookingStatus.ticketed,
        confirmationRef: 'JAL-99882',
      ),
    ];
    _activities[trip1.id] = activitiesList;

    // Flights
    final flightsList = [
      Flight(
        id: 'flt_01',
        tripId: trip1.id,
        airline: 'All Nippon Airways',
        flightNumber: 'NH203',
        departureAirport: 'SFO (San Francisco)',
        arrivalAirport: 'HND (Tokyo Haneda)',
        departureTime: day1.subtract(const Duration(hours: 11)),
        arrivalTime: DateTime(day1.year, day1.month, day1.day, 9, 30),
        isMainArrival: true,
        terminal: 'I',
        gate: 'G102',
        seat: '18A',
        bookingRef: 'ANA-9921',
        notes: 'Includes window seat & vegetarian meal',
      ),
      Flight(
        id: 'flt_02',
        tripId: trip1.id,
        airline: 'Japan Airlines',
        flightNumber: 'JL060',
        departureAirport: 'KIX (Osaka Kansai)',
        arrivalAirport: 'SFO (San Francisco)',
        departureTime: DateTime(day5.year, day5.month, day5.day, 21, 15),
        arrivalTime: DateTime(day5.year, day5.month, day5.day + 1, 15, 05),
        isOvernight: true,
        isNightStay: false,
        isMainDeparture: true,
        terminal: '1',
        gate: '28',
        seat: '12K',
        bookingRef: 'JAL-99882',
        notes: 'Overnight flight across Pacific',
      ),
    ];
    _flights[trip1.id] = flightsList;

    // Seed Trip 2: Italian Dolce Vita (Rome, Florence & Amalfi)
    final itDay1 = DateTime(now.year, now.month, now.day + 30);
    final itDay2 = itDay1.add(const Duration(days: 1));
    final itDay3 = itDay1.add(const Duration(days: 2));
    final itDay4 = itDay1.add(const Duration(days: 3));
    final itDay5 = itDay1.add(const Duration(days: 4));
    final itDay6 = itDay1.add(const Duration(days: 5));

    final trip2 = Trip(
      id: 'trip_italy_2026',
      title: 'Italian Dolce Vita: Rome, Florence & Amalfi',
      destination: 'Rome, Florence & Positano, Italy',
      startDate: itDay1,
      endDate: itDay6,
      coverImageUrl:
          'https://images.unsplash.com/photo-1529260830199-42c24126f198?auto=format&fit=crop&w=1200&q=80',
      ownerId: 'user_current',
      inviteCode: 'ITA-4029',
      defaultInviteRole: MemberRole.editor,
      members: {
        'user_current': MemberRole.owner,
        'user_sophia': MemberRole.editor,
        'user_marco': MemberRole.viewer,
      },
      dayLocations: {
        Trip.dateToKey(itDay1): ['Italy', 'Rome'],
        Trip.dateToKey(itDay2): ['Italy', 'Rome', 'Vatican City'],
        Trip.dateToKey(itDay3): ['Italy', 'Florence'],
        Trip.dateToKey(itDay4): ['Italy', 'Florence'],
        Trip.dateToKey(itDay5): ['Italy', 'Positano'],
        Trip.dateToKey(itDay6): ['Italy', 'Naples'],
      },
      startLocation: 'New York (JFK)',
      endLocation: 'New York (JFK)',
      createdAt: now.subtract(const Duration(days: 5)),
      updatedAt: now,
    );
    _trips.add(trip2);

    final itStays = [
      Stay(
        id: 'stay_it_01',
        tripId: trip2.id,
        type: StayType.hotel,
        name: 'Hotel Artemide',
        address: 'Via Nazionale, 22, 00184 Roma RM, Italy',
        checkInDate: itDay1,
        checkInTime: '14:00',
        checkOutDate: itDay3,
        checkOutTime: '11:00',
        confirmationCode: 'ART-99214',
        notes: 'Includes rooftop panoramic breakfast overlooking Rome',
      ),
      Stay(
        id: 'stay_it_02',
        tripId: trip2.id,
        type: StayType.hotel,
        name: 'Villa Cora',
        address: 'Viale Machiavelli, 18, 50125 Firenze FI, Italy',
        checkInDate: itDay3,
        checkInTime: '15:00',
        checkOutDate: itDay5,
        checkOutTime: '12:00',
        confirmationCode: 'CORA-7741',
        notes: 'Historic 19th-century villa with heated outdoor pool and gardens',
      ),
      Stay(
        id: 'stay_it_03',
        tripId: trip2.id,
        type: StayType.rental,
        name: 'Le Sirenuse Villa',
        address: 'Via Cristoforo Colombo, 30, 84017 Positano SA, Italy',
        checkInDate: itDay5,
        checkInTime: '16:00',
        checkOutDate: itDay6,
        checkOutTime: '11:00',
        confirmationCode: 'SIR-3011',
        notes: 'Cliffside private balcony overlooking the Mediterranean Sea',
      ),
    ];
    _stays[trip2.id] = itStays;

    final itFlights = [
      Flight(
        id: 'flt_it_01',
        tripId: trip2.id,
        airline: 'Delta Air Lines',
        flightNumber: 'DL148',
        departureAirport: 'JFK (New York)',
        arrivalAirport: 'FCO (Rome)',
        departureTime: DateTime(itDay1.year, itDay1.month, itDay1.day - 1, 18, 30),
        arrivalTime: DateTime(itDay1.year, itDay1.month, itDay1.day, 08, 45),
        isOvernight: true,
        isMainArrival: true,
        terminal: '4',
        gate: 'B22',
        seat: '14B',
        bookingRef: 'DL-ITA882',
        notes: 'Transatlantic non-stop flight to Rome',
      ),
      Flight(
        id: 'flt_it_02',
        tripId: trip2.id,
        airline: 'Air France',
        flightNumber: 'AF432',
        departureAirport: 'NAP (Naples)',
        arrivalAirport: 'JFK (New York)',
        departureTime: DateTime(itDay6.year, itDay6.month, itDay6.day, 12, 15),
        arrivalTime: DateTime(itDay6.year, itDay6.month, itDay6.day, 19, 40),
        isOvernight: false,
        isMainDeparture: true,
        terminal: '1',
        gate: 'C12',
        seat: '18A',
        bookingRef: 'AF-99104',
        notes: 'Return flight via Paris Charles de Gaulle',
      ),
    ];
    _flights[trip2.id] = itFlights;

    final itActivities = [
      Activity(
        id: 'act_it_101',
        tripId: trip2.id,
        date: itDay1,
        startTime: '10:00',
        endTime: '12:30',
        title: 'Arrival & Private Transfer to Hotel Artemide',
        category: ActivityCategory.transport,
        location: 'FCO Airport to Rome City Center',
        bookingStatus: BookingStatus.ticketed,
        confirmationRef: 'LIMO-ROM-11',
      ),
      Activity(
        id: 'act_it_102',
        tripId: trip2.id,
        date: itDay1,
        startTime: '16:00',
        endTime: '19:00',
        title: 'Colosseum & Roman Forum Gladiator Arena Tour',
        category: ActivityCategory.attraction,
        location: 'Piazza del Colosseo, 1',
        bookingStatus: BookingStatus.ticketed,
        confirmationRef: 'ROMA-GLAD-01',
      ),
      Activity(
        id: 'act_it_103',
        tripId: trip2.id,
        date: itDay1,
        startTime: '20:00',
        endTime: '22:30',
        title: 'Trastevere Sunset Food & Wine Tasting Walk',
        category: ActivityCategory.dining,
        location: 'Piazza Santa Maria in Trastevere',
        bookingStatus: BookingStatus.booked,
      ),
      Activity(
        id: 'act_it_201',
        tripId: trip2.id,
        date: itDay2,
        startTime: '09:00',
        endTime: '12:30',
        title: 'Vatican Museums & Sistine Chapel Private Early Entry',
        category: ActivityCategory.attraction,
        location: 'Vatican City',
        bookingStatus: BookingStatus.ticketed,
        confirmationRef: 'VAT-8842',
      ),
      Activity(
        id: 'act_it_202',
        tripId: trip2.id,
        date: itDay2,
        startTime: '15:00',
        endTime: '17:30',
        title: 'Pantheon & Piazza Navona Gelato Crawl',
        category: ActivityCategory.dining,
        location: 'Piazza della Rotonda',
        bookingStatus: BookingStatus.planned,
      ),
      Activity(
        id: 'act_it_301',
        tripId: trip2.id,
        date: itDay3,
        startTime: '10:30',
        endTime: '12:10',
        title: 'Frecciarossa 1000 High-Speed Train to Florence',
        category: ActivityCategory.transport,
        location: 'Roma Termini -> Firenze S.M. Novella',
        bookingStatus: BookingStatus.ticketed,
        confirmationRef: 'TREN-9102',
        notes: 'Executive Class, Car 1, Seats 3 & 4',
      ),
      Activity(
        id: 'act_it_302',
        tripId: trip2.id,
        date: itDay3,
        startTime: '15:00',
        endTime: '17:30',
        title: 'Uffizi Gallery Renaissance Masterpieces Tour',
        category: ActivityCategory.attraction,
        location: 'Piazzale degli Uffizi, 6',
        bookingStatus: BookingStatus.ticketed,
        confirmationRef: 'UFFIZI-4421',
      ),
      Activity(
        id: 'act_it_401',
        tripId: trip2.id,
        date: itDay4,
        startTime: '09:30',
        endTime: '12:00',
        title: 'Florence Duomo Brunelleschi Dome Climb',
        category: ActivityCategory.attraction,
        location: 'Piazza del Duomo, Firenze',
        bookingStatus: BookingStatus.ticketed,
        confirmationRef: 'DUOMO-199',
      ),
      Activity(
        id: 'act_it_402',
        tripId: trip2.id,
        date: itDay4,
        startTime: '18:30',
        endTime: '21:00',
        title: 'Tuscan Sunset & Chianti Wine at Piazzale Michelangelo',
        category: ActivityCategory.dining,
        location: 'Piazzale Michelangelo, Firenze',
        bookingStatus: BookingStatus.planned,
      ),
      Activity(
        id: 'act_it_501',
        tripId: trip2.id,
        date: itDay5,
        startTime: '09:00',
        endTime: '13:00',
        title: 'Scenic Coastal Drive to Amalfi Coast',
        category: ActivityCategory.transport,
        location: 'Florence to Positano',
        bookingStatus: BookingStatus.booked,
        confirmationRef: 'VAN-AMALFI-2',
      ),
      Activity(
        id: 'act_it_502',
        tripId: trip2.id,
        date: itDay5,
        startTime: '19:30',
        endTime: '22:00',
        title: 'Sunset Cliffside Dinner at La Sponda',
        category: ActivityCategory.dining,
        location: 'Positano, Amalfi Coast',
        bookingStatus: BookingStatus.booked,
        notes: 'Table by the candle-lit cliff window',
      ),
    ];
    _activities[trip2.id] = itActivities;
  }

  StreamController<List<Stay>> _getStaysController(String tripId) {
    return _staysControllers.putIfAbsent(
      tripId,
      () => StreamController<List<Stay>>.broadcast(),
    );
  }

  StreamController<List<Activity>> _getActivitiesController(String tripId) {
    return _activitiesControllers.putIfAbsent(
      tripId,
      () => StreamController<List<Activity>>.broadcast(),
    );
  }

  StreamController<List<Flight>> _getFlightsController(String tripId) {
    return _flightsControllers.putIfAbsent(
      tripId,
      () => StreamController<List<Flight>>.broadcast(),
    );
  }

  @override
  Stream<List<Trip>> watchTripsForUser(String userId) {
    // Return stream seeded with current trips
    Future.microtask(() => _tripsController.add(List.unmodifiable(_trips)));
    return _tripsController.stream;
  }

  @override
  Future<List<Trip>> getTripsForUser(String userId) async {
    return List.unmodifiable(_trips);
  }

  @override
  Future<Trip?> getTripById(String tripId) async {
    try {
      return _trips.firstWhere((t) => t.id == tripId);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Trip?> getTripByInviteCode(String inviteCode) async {
    final cleanCode = inviteCode.trim().toUpperCase();
    try {
      return _trips.firstWhere((t) => t.inviteCode.toUpperCase() == cleanCode);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Trip> createTrip(Trip trip) async {
    final stamped = trip.copyWith(
      lastModifiedAt: trip.lastModifiedAt ?? DateTime.now(),
      lastModifiedSource: trip.lastModifiedSource ?? 'ui',
    );
    final idx = _trips.indexWhere((t) => t.id == stamped.id);
    if (idx != -1) {
      _trips[idx] = stamped;
    } else {
      _trips.insert(0, stamped);
    }
    _tripsController.add(List.unmodifiable(_trips));
    return stamped;
  }

  @override
  Future<void> updateTrip(Trip trip) async {
    final saved = _trips.where((t) => t.id == trip.id).firstOrNull;
    if (saved == null) return;
    // An old copy of the trip changes nobody's access, as in Firestore
    _saveTrip(trip
        .copyWith(
          ownerId: saved.ownerId,
          members: saved.members,
          inviteCode: saved.inviteCode,
          groupMemberUserIds: saved.groupMemberUserIds,
          clearGroup: !saved.isInGroup,
        )
        .copyWith(
          groupId: saved.groupId,
          groupPartyName: saved.groupPartyName,
          groupPartyColor: saved.groupPartyColor,
          groupDefaultVisibility: saved.groupDefaultVisibility,
          isCoordinated: saved.isCoordinated,
          coordinatorIds: saved.coordinatorIds,
          travelers: saved.travelers,
          travelerUserIds: saved.travelerUserIds,
          journeyNotNeeded: saved.journeyNotNeeded,
        ));
  }

  void _saveTrip(Trip trip) {
    final stamped = trip.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: trip.lastModifiedSource ?? 'ui',
    );
    final idx = _trips.indexWhere((t) => t.id == stamped.id);
    if (idx != -1) {
      _trips[idx] = stamped;
      _tripsController.add(List.unmodifiable(_trips));
      if (stamped.isInGroup) _syncTripToGroup(stamped);
    }
  }

  void _syncTripToGroup(Trip trip) {
    final groupId = trip.groupId;
    if (groupId == null) return;
    final group = _groups[groupId];
    if (group == null || group.isDissolved) return;
    final existingParty = group.partyTrips[trip.id];
    if (existingParty == null) return;
    final updatedParty = existingParty.describing(trip);
    final updatedParties = Map<String, GroupPartySummary>.from(group.partyTrips)
      ..[trip.id] = updatedParty;
    _storeGroup(
      group.withParties(updatedParties).copyWith(updatedAt: DateTime.now()),
    );
  }

  void _storeGroup(TripGroup group) {
    _groups[group.id] = group;
    final code = group.inviteCode.toUpperCase();
    if (group.isDissolved) {
      _groupInvites.remove(code);
    } else {
      _groupInvites[code] = group.toInvitePreview();
    }
    _getGroupController(group.id).add(group);
    _groupsChanged.add(null);
  }

  void _deleteGroup(TripGroup group) {
    _groups.remove(group.id);
    _groupInvites.remove(group.inviteCode.toUpperCase());
    _getGroupController(group.id).add(null);
    _groupsChanged.add(null);
  }

  /// Drops the party entry and the trip's group fields together.
  void _unlinkParty(String groupId, String tripId) {
    final now = DateTime.now();
    final group = _groups[groupId];
    if (group != null && group.partyTrips.containsKey(tripId)) {
      _storeGroup(group
          .withParties({...group.partyTrips}..remove(tripId))
          .copyWith(updatedAt: now));
    }
    final idx = _trips.indexWhere((t) => t.id == tripId);
    if (idx != -1 && _trips[idx].groupId == groupId) {
      _trips[idx] = _trips[idx].withoutGroup().copyWith(updatedAt: now);
      _tripsController.add(List.unmodifiable(_trips));
    }
  }

  @override
  Future<void> deleteTrip(String tripId) async {
    _trips.removeWhere((t) => t.id == tripId);
    _tripsController.add(List.unmodifiable(_trips));
    _stays.remove(tripId);
    _activities.remove(tripId);
    _flights.remove(tripId);
    _photoAlbums.removeWhere(
      (_, a) => a.groupId == null && a.ownerTripId == tripId,
    );
  }

  @override
  Future<void> leaveTrip(String tripId, String userId) async {
    final trip = await getTripById(tripId);
    if (trip == null || trip.getRole(userId) == null) return;
    _saveTrip(tripLeftBy(
      trip,
      userId,
      groupOwnerId: _groups[trip.groupId]?.effectiveOwnerUserId,
    ));
  }

  @override
  Future<void> removeFromTrip(String tripId, String userId) =>
      leaveTrip(tripId, userId);

  Stream<List<PhotoAlbum>> _watchPhotoAlbums(
    bool Function(PhotoAlbum) test,
  ) {
    List<PhotoAlbum> current() =>
        List.unmodifiable(_photoAlbums.values.where(test));
    return Stream.multi((out) {
      out.add(current());
      final sub = _photoAlbumsChanged.stream.listen((_) => out.add(current()));
      out.onCancel = sub.cancel;
    });
  }

  @override
  Stream<List<PhotoAlbum>> watchTripPhotoAlbums(String tripId) =>
      _watchPhotoAlbums((a) => a.groupId == null && a.ownerTripId == tripId);

  @override
  Stream<List<PhotoAlbum>> watchGroupPhotoAlbums(String groupId) =>
      _watchPhotoAlbums((a) => a.groupId == groupId);

  @override
  Future<void> savePhotoAlbum(PhotoAlbum album, {PhotoAlbum? previous}) async {
    _photoAlbums[album.id] = album;
    _photoAlbumsChanged.add(null);
  }

  @override
  Future<void> deletePhotoAlbum(PhotoAlbum album) async {
    _photoAlbums.remove(album.id);
    _photoAlbumsChanged.add(null);
  }

  @override
  Future<void> setPrimaryPhotoAlbum(
    PhotoAlbum album, {
    required List<PhotoAlbum> siblings,
  }) async {
    for (final other in siblings) {
      if (other.groupId != album.groupId) continue;
      _photoAlbums[other.id] = other.copyWith(isPrimary: other.id == album.id);
    }
    _photoAlbumsChanged.add(null);
  }

  void _takeBackPhotoAlbums(String groupId, String tripId) {
    for (final album in [..._photoAlbums.values]) {
      if (album.groupId != groupId || album.ownerTripId != tripId) continue;
      _photoAlbums[album.id] =
          album.copyWith(clearGroup: true, isPrimary: false);
    }
    _photoAlbumsChanged.add(null);
  }

  @override
  Future<void> publishTripInvite(Trip trip) async {}

  @override
  Future<Trip> resetTripInviteCode(Trip trip, String newCode) async {
    final updated = trip.copyWith(inviteCode: newCode.trim().toUpperCase());
    _saveTrip(updated);
    return updated;
  }

  @override
  Future<TripGroup> resetGroupInviteCode(
    TripGroup group,
    String newCode,
  ) async {
    _groupInvites.remove(group.inviteCode.toUpperCase());
    final updated = _groups[group.id]!
        .copyWith(inviteCode: newCode.trim().toUpperCase());
    _storeGroup(updated);
    return updated;
  }

  @override
  Future<bool> joinTripWithCode(String inviteCode, String userId) async {
    final trip = await getTripByInviteCode(inviteCode);
    if (trip == null || trip.isCoordinated) return false;
    if (trip.members.containsKey(userId)) return true;

    final updatedMembers = Map<String, MemberRole>.from(trip.members);
    updatedMembers[userId] = trip.defaultInviteRole;

    final updatedTrip = trip.copyWith(members: updatedMembers, updatedAt: DateTime.now());
    _saveTrip(updatedTrip);
    return true;
  }

  @override
  Future<void> updateDayCountries(
    String tripId,
    Map<DateTime, List<String>> countries, {
    Map<DateTime, List<String>> places = const {},
  }) async {
    final trip = _trips.where((t) => t.id == tripId).firstOrNull;
    if (trip == null) return;
    Map<String, List<String>> changed(
            Map<String, List<String>> of, Map<DateTime, List<String>> by) =>
        {
          ...of,
          for (final e in by.entries) Trip.dateToKey(e.key): e.value,
        }..removeWhere((_, list) => list.isEmpty);
    _saveTrip(trip.copyWith(
      dayCountries: changed(trip.dayCountries, countries),
      dayLocations: changed(trip.dayLocations, places),
      updatedAt: DateTime.now(),
    ));
  }

  @override
  Future<void> updateDayLocations(String tripId, DateTime date, List<String> locations) async {
    final idx = _trips.indexWhere((t) => t.id == tripId);
    if (idx != -1) {
      final trip = _trips[idx];
      final newDayLocations = Map<String, List<String>>.from(trip.dayLocations);
      final key = Trip.dateToKey(date);
      if (locations.isEmpty) {
        newDayLocations.remove(key);
      } else {
        newDayLocations[key] = List<String>.from(locations);
      }
      final updated = trip.copyWith(
        dayLocations: newDayLocations,
        updatedAt: DateTime.now(),
      );
      _trips[idx] = updated;
      _tripsController.add(List.unmodifiable(_trips));
    }
  }

  // Stays
  @override
  Stream<List<Stay>> watchStays(String tripId) {
    final ctrl = _getStaysController(tripId);
    Future.microtask(() => ctrl.add(List.unmodifiable(_stays[tripId] ?? [])));
    return ctrl.stream;
  }

  @override
  Future<List<Stay>> getStays(String tripId) async {
    return List.unmodifiable(_stays[tripId] ?? []);
  }

  @override
  Future<void> addStay(Stay stay) async {
    final stamped = stay.copyWith(
      lastModifiedAt: stay.lastModifiedAt ?? DateTime.now(),
      lastModifiedSource: stay.lastModifiedSource ?? 'ui',
    );
    final list = _stays.putIfAbsent(stamped.tripId, () => []);
    final idx = list.indexWhere((s) => s.id == stamped.id);
    if (idx != -1) {
      list[idx] = stamped;
    } else {
      list.add(stamped);
    }
    _getStaysController(stamped.tripId).add(List.unmodifiable(list));
  }

  @override
  Future<void> updateStay(Stay stay) async {
    final stamped = stay.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: stay.lastModifiedSource ?? 'ui',
    );
    final list = _stays[stamped.tripId];
    if (list != null) {
      final idx = list.indexWhere((s) => s.id == stamped.id);
      if (idx != -1) {
        list[idx] = stamped;
        _getStaysController(stamped.tripId).add(List.unmodifiable(list));
      }
    }
  }

  @override
  Future<void> deleteStay(String tripId, String stayId) async {
    Stay? removedStay;
    final list = _stays[tripId];
    if (list != null) {
      final idx = list.indexWhere((s) => s.id == stayId);
      if (idx != -1) {
        removedStay = list.removeAt(idx);
        _getStaysController(tripId).add(List.unmodifiable(list));
      }
    }

    // Also handle synthesized flight stays or flight-backed stays
    final flightsList = _flights[tripId];
    if (flightsList != null) {
      bool flightUpdated = false;
      String? targetFlightId;
      if (stayId.startsWith('stay_flight_')) {
        targetFlightId = stayId.substring('stay_flight_'.length);
      } else if (stayId.startsWith('flight_stay_')) {
        targetFlightId = stayId.substring('flight_stay_'.length);
      } else if (removedStay?.overnightFlight != null) {
        targetFlightId = removedStay!.overnightFlight!.id;
      }

      for (int i = 0; i < flightsList.length; i++) {
        final f = flightsList[i];
        if (f.id == targetFlightId ||
            (removedStay != null &&
                removedStay.overnightFlight != null &&
                f.airline == removedStay.overnightFlight?.airline &&
                f.flightNumber == removedStay.overnightFlight?.flightNumber)) {
          flightsList[i] = f.copyWith(isNightStay: false);
          flightUpdated = true;
        }
      }

      if (flightUpdated) {
        _getFlightsController(tripId).add(List.unmodifiable(flightsList));
      }
    }

    // Deleting the stay should remove the linked activities
    final actList = _activities[tripId];
    if (actList != null) {
      final linkedIds = removedStay?.linkedActivityIds ?? const [];
      final beforeCount = actList.length;
      actList.removeWhere((a) => a.stayId == stayId || linkedIds.contains(a.id));
      if (actList.length != beforeCount) {
        _getActivitiesController(tripId).add(List.unmodifiable(actList));
      }
    }
  }

  // Activities
  @override
  Stream<List<Activity>> watchActivities(String tripId) {
    final ctrl = _getActivitiesController(tripId);
    Future.microtask(() => ctrl.add(List.unmodifiable(_activities[tripId] ?? [])));
    return ctrl.stream;
  }

  @override
  Future<List<Activity>> getActivities(String tripId) async {
    return List.unmodifiable(_activities[tripId] ?? []);
  }

  @override
  Future<void> addActivity(Activity activity) async {
    final stamped = activity.copyWith(
      lastModifiedAt: activity.lastModifiedAt ?? DateTime.now(),
      lastModifiedSource: activity.lastModifiedSource ?? 'ui',
    );
    final list = _activities.putIfAbsent(stamped.tripId, () => []);
    final idx = list.indexWhere((a) => a.id == stamped.id);
    if (idx != -1) {
      list[idx] = stamped;
    } else {
      list.add(stamped);
    }
    _getActivitiesController(stamped.tripId).add(List.unmodifiable(list));
  }

  @override
  Future<void> updateActivity(Activity activity) async {
    final stamped = activity.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: activity.lastModifiedSource ?? 'ui',
    );
    final list = _activities[stamped.tripId];
    if (list != null) {
      final idx = list.indexWhere((a) => a.id == stamped.id);
      if (idx != -1) {
        list[idx] = stamped;
        _getActivitiesController(stamped.tripId).add(List.unmodifiable(list));
      }
    }
  }

  @override
  Future<void> deleteActivity(String tripId, String activityId) async {
    final list = _activities[tripId];
    Activity? removedActivity;
    if (list != null) {
      final idx = list.indexWhere((a) => a.id == activityId);
      if (idx != -1) {
        removedActivity = list.removeAt(idx);
        _getActivitiesController(tripId).add(List.unmodifiable(list));
      }
    }

    // If activity was linked to a flight, unlink it
    final flightList = _flights[tripId];
    if (flightList != null && removedActivity != null) {
      final targetFlightId = removedActivity.flightId;
      bool flightChanged = false;
      for (int i = 0; i < flightList.length; i++) {
        final f = flightList[i];
        if (f.id == targetFlightId || f.linkedActivityIds.contains(activityId)) {
          final updatedLinks = List<String>.from(f.linkedActivityIds)..remove(activityId);
          flightList[i] = f.copyWith(linkedActivityIds: updatedLinks);
          flightChanged = true;
        }
      }
      if (flightChanged) {
        _getFlightsController(tripId).add(List.unmodifiable(flightList));
      }
    }

    // If activity was linked to a stay, unlink it
    final stayList = _stays[tripId];
    if (stayList != null && removedActivity != null) {
      final targetStayId = removedActivity.stayId;
      bool stayChanged = false;
      for (int i = 0; i < stayList.length; i++) {
        final s = stayList[i];
        if (s.id == targetStayId || s.linkedActivityIds.contains(activityId)) {
          final updatedLinks = List<String>.from(s.linkedActivityIds)..remove(activityId);
          stayList[i] = s.copyWith(linkedActivityIds: updatedLinks);
          stayChanged = true;
        }
      }
      if (stayChanged) {
        _getStaysController(tripId).add(List.unmodifiable(stayList));
      }
    }
  }

  // Flights
  @override
  Stream<List<Flight>> watchFlights(String tripId) {
    final ctrl = _getFlightsController(tripId);
    Future.microtask(() => ctrl.add(List.unmodifiable(_flights[tripId] ?? [])));
    return ctrl.stream;
  }

  @override
  Future<List<Flight>> getFlights(String tripId) async {
    return List.unmodifiable(_flights[tripId] ?? []);
  }

  @override
  Future<void> addFlight(Flight flight) async {
    final stamped = flight.copyWith(
      lastModifiedAt: flight.lastModifiedAt ?? DateTime.now(),
      lastModifiedSource: flight.lastModifiedSource ?? 'ui',
    );
    final list = _flights.putIfAbsent(stamped.tripId, () => []);
    final idx = list.indexWhere((f) => f.id == stamped.id);
    if (idx != -1) {
      list[idx] = stamped;
    } else {
      list.add(stamped);
    }
    _getFlightsController(stamped.tripId).add(List.unmodifiable(list));
  }

  @override
  Future<void> updateFlight(Flight flight) async {
    final stamped = flight.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: flight.lastModifiedSource ?? 'ui',
    );
    final list = _flights[stamped.tripId];
    if (list != null) {
      final idx = list.indexWhere((f) => f.id == stamped.id);
      if (idx != -1) {
        list[idx] = stamped;
        _getFlightsController(stamped.tripId).add(List.unmodifiable(list));
      }
    }
  }

  @override
  Future<void> deleteFlight(String tripId, String flightId) async {
    Flight? removedFlight;
    final list = _flights[tripId];
    if (list != null) {
      final idx = list.indexWhere((f) => f.id == flightId);
      if (idx != -1) {
        removedFlight = list.removeAt(idx);
        _getFlightsController(tripId).add(List.unmodifiable(list));
      }
    }

    // Deleting the flight should remove the linked activities
    final actList = _activities[tripId];
    if (actList != null) {
      final linkedIds = removedFlight?.linkedActivityIds ?? const [];
      final beforeCount = actList.length;
      actList.removeWhere((a) => a.flightId == flightId || linkedIds.contains(a.id));
      if (actList.length != beforeCount) {
        _getActivitiesController(tripId).add(List.unmodifiable(actList));
      }
    }
  }

  // --- Group Trips Implementation ---

  StreamController<TripGroup?> _getGroupController(String groupId) {
    return _groupControllers.putIfAbsent(
      groupId,
      () => StreamController<TripGroup?>.broadcast(),
    );
  }

  StreamController<List<Activity>> _getGroupActivitiesController(String groupId) {
    return _groupActivitiesControllers.putIfAbsent(
      groupId,
      () => StreamController<List<Activity>>.broadcast(),
    );
  }

  StreamController<List<Stay>> _getGroupStaysController(String groupId) {
    return _groupStaysControllers.putIfAbsent(
      groupId,
      () => StreamController<List<Stay>>.broadcast(),
    );
  }

  StreamController<List<Flight>> _getGroupFlightsController(String groupId) {
    return _groupFlightsControllers.putIfAbsent(
      groupId,
      () => StreamController<List<Flight>>.broadcast(),
    );
  }

  String _detailsKey(String groupId, GroupItemType itemType, String itemId) =>
      '$groupId|${itemType.collectionName}|$itemId';

  StreamController<List<GroupPartyDetails>> _getPartyDetailsController(
    String key,
  ) {
    return _groupPartyDetailsControllers.putIfAbsent(
      key,
      () => StreamController<List<GroupPartyDetails>>.broadcast(),
    );
  }

  @override
  Stream<List<TripGroup>> watchGroupsForUser(String userId) {
    Future.microtask(() => _groupsChanged.add(null));
    return _groupsChanged.stream.map(
      (_) => sortGroupTrips(
        _groups.values.where((g) => g.memberUserIds.contains(userId)),
      ),
    );
  }

  @override
  Stream<TripGroup?> watchTripGroup(String groupId) {
    final ctrl = _getGroupController(groupId);
    Future.microtask(() => ctrl.add(_groups[groupId]));
    return ctrl.stream;
  }

  @override
  Future<TripGroup?> getTripGroup(String groupId) async => _groups[groupId];

  @override
  Future<GroupInvitePreview?> getGroupInviteByCode(String inviteCode) async {
    final clean = inviteCode.trim().toUpperCase();
    if (clean.isEmpty) return null;
    return _groupInvites[clean];
  }

  @override
  Future<TripGroup> createTripGroup({
    required TripGroup group,
    Trip? initialPartyTrip,
    String? partyDisplayName,
    String? partyColorHex,
    GroupVisibilityDefault defaultVisibility = GroupVisibilityDefault.shared,
  }) async {
    ensureValidGroupDates(group.startDate, group.endDate);
    final now = DateTime.now();
    final emptyGroup = group
        .copyWith(
          inviteCode: group.inviteCode.trim().toUpperCase(),
          ownerUserId: group.effectiveOwnerUserId,
          updatedAt: now,
        )
        .withParties(const {});
    if (initialPartyTrip == null) {
      _storeGroup(emptyGroup);
      return emptyGroup;
    }
    final link = TripGroupLink.build(
      group: emptyGroup,
      trip: initialPartyTrip,
      partyDisplayName: partyDisplayName,
      partyColorHex: partyColorHex,
      defaultVisibility: defaultVisibility,
      now: now,
      fallbackPartyName: 'Host',
    );
    _storeGroup(link.group);
    await createTrip(link.trip);
    return link.group;
  }

  @override
  Future<TripGroup?> joinTripGroup({
    required String inviteCode,
    required Trip partyTrip,
    required String partyDisplayName,
    required String partyColorHex,
    GroupVisibilityDefault defaultVisibility = GroupVisibilityDefault.shared,
  }) async {
    final clean = inviteCode.trim().toUpperCase();
    final preview = _groupInvites[clean];
    TripGroup? existing = preview != null ? _groups[preview.groupId] : null;
    existing ??= _groups.values.cast<TripGroup?>().firstWhere(
          (g) => g != null && g.inviteCode.toUpperCase() == clean,
          orElse: () => null,
        );
    if (existing == null) return null;

    return linkTripToGroup(
      groupId: existing.id,
      trip: partyTrip,
      partyDisplayName: partyDisplayName,
      partyColorHex: partyColorHex,
      defaultVisibility: defaultVisibility,
    );
  }

  @override
  Future<TripGroup> linkTripToGroup({
    required String groupId,
    required Trip trip,
    required String partyDisplayName,
    required String partyColorHex,
    GroupVisibilityDefault defaultVisibility = GroupVisibilityDefault.shared,
  }) async {
    final group = _groups[groupId];
    ensureGroupIsActive(group);
    final link = TripGroupLink.build(
      group: group!,
      trip: await getTripById(trip.id) ?? trip,
      partyDisplayName: partyDisplayName,
      partyColorHex: partyColorHex,
      defaultVisibility: defaultVisibility,
      now: DateTime.now(),
    );
    _storeGroup(link.group);
    await createTrip(link.trip);

    // Sync groupMemberUserIds across linked trips
    for (int i = 0; i < _trips.length; i++) {
      if (_trips[i].groupId == groupId) {
        _trips[i] =
            _trips[i].copyWith(groupMemberUserIds: link.group.memberUserIds);
      }
    }
    _tripsController.add(List.unmodifiable(_trips));
    return link.group;
  }

  @override
  Future<void> updateTripGroupDetails(
    String groupId, {
    required String title,
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    ensureValidGroupDates(startDate, endDate);
    final group = _groups[groupId];
    ensureGroupIsActive(group);
    _storeGroup(group!.copyWith(
      title: title.trim(),
      destination: destination.trim(),
      startDate: startDate,
      endDate: endDate,
      updatedAt: DateTime.now(),
    ));
  }

  @override
  Future<void> transferGroupOwnership(
    String groupId,
    String newOwnerUserId, {
    bool staysCoordinator = true,
  }) async {
    final group = _groups[groupId];
    ensureGroupIsActive(group);
    ensureCanTransferGroup(group!, newOwnerUserId);
    final old = group.effectiveOwnerUserId;
    for (final party in group.partyTrips.values.where((p) => p.isCoordinated)) {
      if (!staysCoordinator) _cancelInvites(party.tripId);
      final trip = await getTripById(party.tripId);
      final after = trip == null
          ? null
          : transferredTrip(trip, old, newOwnerUserId,
              staysCoordinator: staysCoordinator);
      if (after != null) _saveTrip(after);
    }
    _storeGroup(transferredGroup(
      _groups[groupId]!,
      newOwnerUserId,
      staysCoordinator: staysCoordinator,
      now: DateTime.now(),
    ));
  }

  // --- Coordination ---

  final Map<String, Map<String, Map<String, String>>> _emails = {};
  final Map<String, Map<String, OpenInvite>> _openInvites = {};
  final Map<String, PersonalInvite> _personalInvites = {};
  final _coordinationChanged = StreamController<void>.broadcast();

  Stream<T> _watchCoordination<T>(T Function() current) =>
      Stream.multi((out) {
        out.add(current());
        final sub =
            _coordinationChanged.stream.listen((_) => out.add(current()));
        out.onCancel = sub.cancel;
      });

  void _cancelInvites(String tripId) {
    for (final open in (_openInvites.remove(tripId) ?? const {}).values) {
      _personalInvites.remove(open.code);
    }
    _coordinationChanged.add(null);
  }

  void _endInvitations(String groupId, String tripId) {
    _emails[groupId]?.remove(tripId);
    _cancelInvites(tripId);
  }

  Future<Trip> _tripInGroup(String tripId) async =>
      await getTripById(tripId) ??
      (throw StateError('This trip no longer exists.'));

  @override
  Future<Trip> addCoordinatedTrip({
    required String groupId,
    required Trip trip,
    required String partyName,
    required String partyColorHex,
    Map<String, String> emails = const {},
  }) async {
    final group = _groups[groupId];
    ensureGroupIsActive(group);
    final saved = await getTripById(trip.id);
    if (saved != null) return saved;
    final link = buildCoordinatedTrip(
      group: group!,
      trip: trip,
      partyName: partyName,
      partyColorHex: partyColorHex,
      now: DateTime.now(),
    );
    _storeGroup(link.group);
    if (emails.isNotEmpty) (_emails[groupId] ??= {})[trip.id] = {...emails};
    _coordinationChanged.add(null);
    return createTrip(link.trip);
  }

  @override
  Future<void> updateTravelers(
    Trip trip,
    List<Traveler> travelers, {
    Map<String, String>? emails,
  }) async {
    final kept = {for (final t in travelers) t.id};
    for (final MapEntry(key: userId, value: id)
        in trip.travelerUserIds.entries) {
      if (!kept.contains(id)) await removeFromTrip(trip.id, userId);
    }
    for (final gone in trip.travelers.where((t) => !kept.contains(t.id))) {
      await cancelTravelerInvite(trip.id, gone.id);
    }
    _saveTrip((await _tripInGroup(trip.id)).copyWith(travelers: travelers));
    if (emails != null && trip.isInGroup) {
      (_emails[trip.groupId!] ??= {})[trip.id] = {
        for (final MapEntry(:key, :value) in emails.entries)
          if (kept.contains(key) && value.trim().isNotEmpty) key: value.trim(),
      };
      _coordinationChanged.add(null);
    }
  }

  @override
  Stream<Map<String, Map<String, String>>> watchTravelerEmails(
    String groupId,
  ) =>
      _watchCoordination(() => {...?_emails[groupId]});

  @override
  Future<void> allowCoordination(String tripId) async {
    final trip = await _tripInGroup(tripId);
    final group = _groups[trip.groupId];
    ensureGroupIsActive(group);
    _saveTrip(trip.coordinatedBy(group!));
  }

  @override
  Future<void> endCoordination(String tripId) async {
    _cancelInvites(tripId);
    _saveTrip((await _tripInGroup(tripId)).withoutCoordination());
  }

  @override
  Future<void> makeTravelerOwner(String tripId, String userId) async {
    final trip = await _tripInGroup(tripId);
    ensureHasJoined(trip, userId);
    _saveTrip(trip.ownedBy(userId));
  }

  @override
  Future<void> setJourneyNotNeeded(String tripId, List<String> ways) async =>
      _saveTrip((await _tripInGroup(tripId)).copyWith(journeyNotNeeded: ways));

  @override
  Stream<bool> watchPlansLoaded(String id, {bool ofGroup = false}) =>
      Stream.value(true);

  @override
  Stream<Map<String, OpenInvite>> watchOpenInvites(String tripId) =>
      _watchCoordination(() => {...?_openInvites[tripId]});

  @override
  Future<void> inviteTraveler(PersonalInvite invite) async {
    await cancelTravelerInvite(invite.tripId!, invite.travelerId!);
    _personalInvites[invite.code] = invite;
    (_openInvites[invite.tripId!] ??= {})[invite.travelerId!] =
        OpenInvite(code: invite.code, createdAt: invite.createdAt);
    _coordinationChanged.add(null);
  }

  @override
  Future<void> cancelTravelerInvite(String tripId, String travelerId) async {
    final open = _openInvites[tripId]?.remove(travelerId);
    _personalInvites.remove(open?.code);
    _coordinationChanged.add(null);
  }

  @override
  Future<PersonalInvite?> getPersonalInvite(String code) async =>
      _personalInvites[code.trim().toUpperCase()];

  void _markUsed(PersonalInvite invite, String userId) =>
      _personalInvites[invite.code] = PersonalInvite.fromMap(invite.code, {
        ...invite.toMap(),
        'createdAt': invite.createdAt.toIso8601String(),
        'usedBy': userId,
      });

  @override
  Future<bool> acceptTravelerInvite(String code, String userId) async {
    final invite = await getPersonalInvite(code);
    final trip = await getTripById(invite?.tripId ?? '');
    if (invite == null || trip == null) return false;
    if (trip.getRole(userId) != null && !trip.coordinatorIds.contains(userId)) {
      return true;
    }
    final mayInvite = invite.createdBy == trip.ownerId ||
        (_groups[trip.groupId]?.isCoordinator(invite.createdBy) ?? false);
    if (!trip.isCoordinated ||
        !mayInvite ||
        userId == trip.ownerId ||
        !invite.isUsable(DateTime.now())) {
      return false;
    }
    _markUsed(invite, userId);
    _openInvites[trip.id]?.remove(invite.travelerId);
    _coordinationChanged.add(null);
    _saveTrip(trip.copyWith(
      members: {...trip.members, userId: invite.role},
      coordinatorIds: [
        for (final id in trip.coordinatorIds)
          if (id != userId) id,
      ],
      travelerUserIds: {...trip.travelerUserIds, userId: invite.travelerId!},
    ));
    return true;
  }

  @override
  Future<void> inviteCoordinator(PersonalInvite invite) async {
    final group = _groups[invite.groupId];
    ensureGroupIsActive(group);
    final owner = group!.effectiveOwnerUserId;
    if (!group.coordinators.containsKey(owner)) {
      _storeGroup(group.copyWith(coordinators: {
        ...group.coordinators,
        owner: GroupCoordinator(
          name: invite.coordinatorNames.firstOrNull ?? 'Owner',
          joinedAt: DateTime.now(),
        ),
      }));
    }
    _personalInvites[invite.code] = invite;
    _coordinationChanged.add(null);
  }

  @override
  Stream<List<PersonalInvite>> watchCoordinatorInvites(
          String groupId, String userId) =>
      _watchCoordination(() => [
            for (final invite in _personalInvites.values)
              if (invite.isForCoordinator &&
                  invite.groupId == groupId &&
                  invite.createdBy == userId &&
                  invite.usedBy == null)
                invite,
          ]);

  @override
  Future<void> cancelCoordinatorInvite(String code) async {
    _personalInvites.remove(code);
    _coordinationChanged.add(null);
  }

  @override
  Future<bool> acceptCoordinatorInvite(
    String code,
    String userId, {
    required String name,
  }) async {
    final invite = await getPersonalInvite(code);
    final group = _groups[invite?.groupId];
    if (invite == null || !invite.isForCoordinator || group == null) {
      return false;
    }
    if (!group.isCoordinator(userId)) {
      if (!invite.isUsable(DateTime.now()) ||
          invite.createdBy != group.effectiveOwnerUserId) {
        return false;
      }
      _markUsed(invite, userId);
      _storeGroup(group
          .copyWith(coordinators: {
            ...group.coordinators,
            userId: GroupCoordinator(name: name, joinedAt: DateTime.now()),
          })
          .withParties(group.partyTrips));
    }
    await syncCoordinators(group.id, userId);
    return true;
  }

  @override
  Future<void> syncCoordinators(String groupId, String userId) async {
    final group = _groups[groupId];
    if (group == null || group.isDissolved || !group.isCoordinator(userId)) {
      return;
    }
    for (final id in group.partyTrips.keys) {
      final trip = await getTripById(id);
      if (trip == null || !trip.isCoordinated) continue;
      if (trip.getRole(userId) == null) {
        _saveTrip(trip.copyWith(
          members: {...trip.members, userId: MemberRole.editor},
          coordinatorIds: [...trip.coordinatorIds, userId],
        ));
      }
    }
  }

  @override
  Future<void> removeCoordinator(
    String groupId,
    String userId, {
    String? newGroupCode,
  }) async {
    final group = _groups[groupId];
    ensureGroupIsActive(group);
    if (group!.isOwnedBy(userId)) {
      throw StateError('Hand over the group first.');
    }
    _storeGroup(group
        .copyWith(coordinators: {...group.coordinators}..remove(userId))
        .withParties(group.partyTrips));
    for (final id in group.partyTrips.keys) {
      final trip = await getTripById(id);
      if (trip == null || !trip.isCoordinated) continue;
      if (newGroupCode != null) _cancelInvites(id);
      if (trip.coordinatorIds.contains(userId)) {
        await removeFromTrip(id, userId);
      }
    }
    if (newGroupCode != null) await resetGroupInviteCode(group, newGroupCode);
  }

  bool _hasGroupItems(String groupId) =>
      (_groupActivities[groupId]?.isNotEmpty ?? false) ||
      (_groupStays[groupId]?.isNotEmpty ?? false) ||
      (_groupFlights[groupId]?.isNotEmpty ?? false);

  @override
  Future<void> deleteOrDissolveTripGroup(String groupId) async {
    final group = _groups[groupId];
    if (group == null) return;
    if (!group.isDissolved) {
      if (group.partyTrips.isEmpty && !_hasGroupItems(groupId)) {
        _deleteGroup(group);
        return;
      }
      _storeGroup(group.copyWith(
        status: TripGroupStatus.dissolved,
        updatedAt: DateTime.now(),
      ));
    }

    for (final tripId in group.partyTrips.keys) {
      final trip = await getTripById(tripId);
      if (trip == null) {
        _unlinkParty(groupId, tripId);
      } else if (trip.getRole(group.effectiveOwnerUserId)?.canEdit ?? false) {
        await cleanupDissolvedGroupForTrip(groupId: groupId, tripId: tripId);
      }
    }
    final latest = _groups[groupId];
    if (latest != null && latest.partyTrips.isEmpty) _deleteGroup(latest);
  }

  @override
  Future<bool> cleanupDissolvedGroupForTrip({
    required String groupId,
    required String tripId,
  }) async {
    final group = _groups[groupId];
    if (group != null && !group.isDissolved) return false;
    if (group != null) {
      for (final a in [...?_groupActivities[groupId]]) {
        if (a.ownedByCoordinators && a.appliesToParty(tripId)) {
          (_activities[tripId] ??= [])
            ..removeWhere((p) => p.id == a.id)
            ..add(a.copyWith(tripId: tripId, clearGroupItemFields: true));
        }
        if (a.ownerTripId != tripId) continue;
        _activities[tripId]?.removeWhere((p) => p.id == a.id);
        await downgradeGroupActivity(
          groupId: groupId,
          groupActivity: a,
          targetTripId: tripId,
        );
      }
      for (final s in [...?_groupStays[groupId]]) {
        if (s.ownedByCoordinators && s.appliesToParty(tripId)) {
          (_stays[tripId] ??= [])
            ..removeWhere((p) => p.id == s.id)
            ..add(s.copyWith(tripId: tripId, clearGroupItemFields: true));
        }
        if (s.ownerTripId != tripId) continue;
        _stays[tripId]?.removeWhere((p) => p.id == s.id);
        await downgradeGroupStay(
          groupId: groupId,
          groupStay: s,
          targetTripId: tripId,
        );
      }
      for (final f in [...?_groupFlights[groupId]]) {
        if (f.ownedByCoordinators && f.appliesToParty(tripId)) {
          (_flights[tripId] ??= [])
            ..removeWhere((p) => p.id == f.id)
            ..add(f.copyWith(tripId: tripId, clearGroupItemFields: true));
        }
        if (f.ownerTripId != tripId) continue;
        _flights[tripId]?.removeWhere((p) => p.id == f.id);
        await downgradeGroupFlight(
          groupId: groupId,
          groupFlight: f,
          targetTripId: tripId,
        );
      }
      for (final entry in _groupPartyDetails.entries) {
        if (entry.key.startsWith('$groupId|')) entry.value.remove(tripId);
      }
    }
    _takeBackPhotoAlbums(groupId, tripId);
    _endInvitations(groupId, tripId);
    _unlinkParty(groupId, tripId);
    return true;
  }

  @override
  Future<void> updatePartyGroupSettings({
    required String groupId,
    required String tripId,
    String? displayName,
    String? colorHex,
    GroupVisibilityDefault? defaultVisibility,
  }) async {
    final group = _groups[groupId];
    if (group == null || group.isDissolved) return;
    final party = group.partyTrips[tripId];
    if (party == null) return;

    final now = DateTime.now();
    final updatedParty = party.copyWith(
      displayName: displayName ?? party.displayName,
      colorHex: colorHex ?? party.colorHex,
      defaultVisibility: defaultVisibility ?? party.defaultVisibility,
    );
    final updatedParties = Map<String, GroupPartySummary>.from(group.partyTrips)
      ..[tripId] = updatedParty;
    final updatedGroup = group.copyWith(
      partyTrips: updatedParties,
      updatedAt: now,
    );
    _storeGroup(updatedGroup);

    final idx = _trips.indexWhere((t) => t.id == tripId);
    if (idx != -1) {
      _trips[idx] = _trips[idx].copyWith(
        groupPartyName: updatedParty.displayName,
        groupPartyColor: updatedParty.colorHex,
        groupDefaultVisibility: updatedParty.defaultVisibility,
        updatedAt: now,
      );
      _tripsController.add(List.unmodifiable(_trips));
    }
  }

  @override
  Future<List<OwnedGroupItemRef>> getOwnedGroupItems(
    String groupId,
    String partyTripId,
  ) async {
    final refs = <OwnedGroupItemRef>[];
    for (final a in _groupActivities[groupId] ?? const <Activity>[]) {
      if (a.ownerTripId == partyTripId) {
        refs.add(OwnedGroupItemRef(
          itemType: GroupItemType.activity,
          itemId: a.id,
          title: a.title,
        ));
      }
    }
    for (final s in _groupStays[groupId] ?? const <Stay>[]) {
      if (s.ownerTripId == partyTripId) {
        refs.add(OwnedGroupItemRef(
          itemType: GroupItemType.stay,
          itemId: s.id,
          title: s.name,
        ));
      }
    }
    for (final f in _groupFlights[groupId] ?? const <Flight>[]) {
      if (f.ownerTripId == partyTripId) {
        refs.add(OwnedGroupItemRef(
          itemType: GroupItemType.flight,
          itemId: f.id,
          title: '${f.airline} ${f.flightNumber}'.trim(),
        ));
      }
    }
    return refs;
  }

  @override
  Future<void> leaveTripGroup({
    required String groupId,
    required String tripId,
  }) async {
    final group = _groups[groupId];
    if (group == null || group.isDissolved) {
      await cleanupDissolvedGroupForTrip(groupId: groupId, tripId: tripId);
      return;
    }
    final owned = await getOwnedGroupItems(groupId, tripId);
    if (owned.isNotEmpty) {
      throw StateError(
        'Cannot leave group while owning ${owned.length} Group Item(s). Transfer or downgrade them first.',
      );
    }
    _takeBackPhotoAlbums(groupId, tripId);
    _endInvitations(groupId, tripId);
    _unlinkParty(groupId, tripId);
  }

  @override
  Stream<List<Activity>> watchPeerVisibleActivities(String tripId) =>
      watchActivities(tripId)
          .map((items) => items.where((a) => a.isVisibleToGroup).toList());

  @override
  Stream<List<Stay>> watchPeerVisibleStays(String tripId) =>
      watchStays(tripId)
          .map((items) => items.where((s) => s.isVisibleToGroup).toList());

  @override
  Stream<List<Flight>> watchPeerVisibleFlights(String tripId) =>
      watchFlights(tripId)
          .map((items) => items.where((f) => f.isVisibleToGroup).toList());

  @override
  Future<List<Activity>> getPeerVisibleActivities(String tripId) async =>
      (await getActivities(tripId)).where((a) => a.isVisibleToGroup).toList();

  @override
  Future<List<Stay>> getPeerVisibleStays(String tripId) async =>
      (await getStays(tripId)).where((s) => s.isVisibleToGroup).toList();

  @override
  Future<List<Flight>> getPeerVisibleFlights(String tripId) async =>
      (await getFlights(tripId)).where((f) => f.isVisibleToGroup).toList();

  @override
  Stream<List<Activity>> watchGroupActivities(String groupId) {
    final ctrl = _getGroupActivitiesController(groupId);
    Future.microtask(
      () => ctrl.add(List.unmodifiable(_groupActivities[groupId] ?? const [])),
    );
    return ctrl.stream;
  }

  @override
  Future<List<Activity>> getGroupActivities(String groupId) async =>
      List.unmodifiable(_groupActivities[groupId] ?? const []);

  @override
  Stream<List<Stay>> watchGroupStays(String groupId) {
    final ctrl = _getGroupStaysController(groupId);
    Future.microtask(
      () => ctrl.add(List.unmodifiable(_groupStays[groupId] ?? const [])),
    );
    return ctrl.stream;
  }

  @override
  Future<List<Stay>> getGroupStays(String groupId) async =>
      List.unmodifiable(_groupStays[groupId] ?? const []);

  @override
  Stream<List<Flight>> watchGroupFlights(String groupId) {
    final ctrl = _getGroupFlightsController(groupId);
    Future.microtask(
      () => ctrl.add(List.unmodifiable(_groupFlights[groupId] ?? const [])),
    );
    return ctrl.stream;
  }

  @override
  Future<List<Flight>> getGroupFlights(String groupId) async =>
      List.unmodifiable(_groupFlights[groupId] ?? const []);

  @override
  Future<Activity> upgradeActivityToGroup({
    required String groupId,
    required Activity activity,
    required String ownerPartyName,
    List<String>? participantTripIds,
    bool ownedByCoordinators = false,
  }) async {
    final now = DateTime.now();
    final promoted = activity.copyWith(
      tripId: ownedByCoordinators ? groupId : null,
      isVisibleToGroup: true,
      groupId: groupId,
      ownerTripId: ownedByCoordinators ? null : activity.tripId,
      ownedByCoordinators: ownedByCoordinators,
      ownerPartyName: ownerPartyName,
      participantTripIds: participantTripIds,
      excludedTripIds: const [],
      promotedAt: now,
      lastModifiedAt: now,
      lastModifiedSource: 'ui',
    );
    // Remove personal copy without unlinking stay/flight
    final personal = _activities[activity.tripId];
    if (personal != null) {
      personal.removeWhere((a) => a.id == activity.id);
      _getActivitiesController(activity.tripId).add(List.unmodifiable(personal));
    }
    final groupList = _groupActivities.putIfAbsent(groupId, () => []);
    groupList.removeWhere((a) => a.id == promoted.id);
    groupList.add(promoted);
    _getGroupActivitiesController(groupId).add(List.unmodifiable(groupList));
    return promoted;
  }

  @override
  Future<Stay> upgradeStayToGroup({
    required String groupId,
    required Stay stay,
    required String ownerPartyName,
    List<String>? participantTripIds,
    bool ownedByCoordinators = false,
  }) async {
    final now = DateTime.now();
    // Linked check-in/out activities stay personal by design!
    final promoted = stay.copyWith(
      tripId: ownedByCoordinators ? groupId : null,
      isVisibleToGroup: true,
      groupId: groupId,
      ownerTripId: ownedByCoordinators ? null : stay.tripId,
      ownedByCoordinators: ownedByCoordinators,
      ownerPartyName: ownerPartyName,
      participantTripIds: participantTripIds,
      excludedTripIds: const [],
      promotedAt: now,
      lastModifiedAt: now,
      lastModifiedSource: 'ui',
    );
    final personal = _stays[stay.tripId];
    if (personal != null) {
      personal.removeWhere((s) => s.id == stay.id);
      _getStaysController(stay.tripId).add(List.unmodifiable(personal));
    }
    final groupList = _groupStays.putIfAbsent(groupId, () => []);
    groupList.removeWhere((s) => s.id == promoted.id);
    groupList.add(promoted);
    _getGroupStaysController(groupId).add(List.unmodifiable(groupList));
    return promoted;
  }

  @override
  Future<Flight> upgradeFlightToGroup({
    required String groupId,
    required Flight flight,
    required String ownerPartyName,
    List<String>? participantTripIds,
    bool ownedByCoordinators = false,
  }) async {
    final now = DateTime.now();
    // Linked airport transfers stay personal by design!
    final promoted = flight.copyWith(
      tripId: ownedByCoordinators ? groupId : null,
      isVisibleToGroup: true,
      groupId: groupId,
      ownerTripId: ownedByCoordinators ? null : flight.tripId,
      ownedByCoordinators: ownedByCoordinators,
      ownerPartyName: ownerPartyName,
      participantTripIds: participantTripIds,
      excludedTripIds: const [],
      promotedAt: now,
      lastModifiedAt: now,
      lastModifiedSource: 'ui',
    );
    final personal = _flights[flight.tripId];
    if (personal != null) {
      personal.removeWhere((f) => f.id == flight.id);
      _getFlightsController(flight.tripId).add(List.unmodifiable(personal));
    }
    final groupList = _groupFlights.putIfAbsent(groupId, () => []);
    groupList.removeWhere((f) => f.id == promoted.id);
    groupList.add(promoted);
    _getGroupFlightsController(groupId).add(List.unmodifiable(groupList));
    return promoted;
  }

  @override
  Future<void> updateGroupActivity(Activity activity) async {
    final groupId = activity.groupId;
    if (groupId == null) return;
    final list = _groupActivities.putIfAbsent(groupId, () => []);
    final stamped = activity.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: activity.lastModifiedSource ?? 'ui',
    );
    final idx = list.indexWhere((a) => a.id == stamped.id);
    if (idx != -1) {
      list[idx] = stamped;
    } else {
      list.add(stamped);
    }
    _getGroupActivitiesController(groupId).add(List.unmodifiable(list));
  }

  @override
  Future<void> deleteGroupActivity(String groupId, String activityId) async {
    final list = _groupActivities[groupId];
    if (list != null) {
      list.removeWhere((a) => a.id == activityId);
      _getGroupActivitiesController(groupId).add(List.unmodifiable(list));
    }
    _groupPartyDetails.remove(_detailsKey(groupId, GroupItemType.activity, activityId));
  }

  @override
  Future<void> updateGroupStay(Stay stay) async {
    final groupId = stay.groupId;
    if (groupId == null) return;
    final list = _groupStays.putIfAbsent(groupId, () => []);
    final stamped = stay.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: stay.lastModifiedSource ?? 'ui',
    );
    final idx = list.indexWhere((s) => s.id == stamped.id);
    if (idx != -1) {
      list[idx] = stamped;
    } else {
      list.add(stamped);
    }
    _getGroupStaysController(groupId).add(List.unmodifiable(list));
  }

  @override
  Future<void> deleteGroupStay(String groupId, String stayId) async {
    final list = _groupStays[groupId];
    if (list != null) {
      list.removeWhere((s) => s.id == stayId);
      _getGroupStaysController(groupId).add(List.unmodifiable(list));
    }
    _groupPartyDetails.remove(_detailsKey(groupId, GroupItemType.stay, stayId));
  }

  @override
  Future<void> updateGroupFlight(Flight flight) async {
    final groupId = flight.groupId;
    if (groupId == null) return;
    final list = _groupFlights.putIfAbsent(groupId, () => []);
    final stamped = flight.copyWith(
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: flight.lastModifiedSource ?? 'ui',
    );
    final idx = list.indexWhere((f) => f.id == stamped.id);
    if (idx != -1) {
      list[idx] = stamped;
    } else {
      list.add(stamped);
    }
    _getGroupFlightsController(groupId).add(List.unmodifiable(list));
  }

  @override
  Future<void> deleteGroupFlight(String groupId, String flightId) async {
    final list = _groupFlights[groupId];
    if (list != null) {
      list.removeWhere((f) => f.id == flightId);
      _getGroupFlightsController(groupId).add(List.unmodifiable(list));
    }
    _groupPartyDetails.remove(_detailsKey(groupId, GroupItemType.flight, flightId));
  }

  @override
  Future<Activity> downgradeGroupActivity({
    required String groupId,
    required Activity groupActivity,
    required String targetTripId,
  }) async {
    final demoted = groupActivity.copyWith(
      tripId: targetTripId,
      isVisibleToGroup: true,
      clearGroupItemFields: true,
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'ui',
    );
    await deleteGroupActivity(groupId, groupActivity.id);
    await addActivity(demoted);
    return demoted;
  }

  @override
  Future<Stay> downgradeGroupStay({
    required String groupId,
    required Stay groupStay,
    required String targetTripId,
  }) async {
    final demoted = groupStay.copyWith(
      tripId: targetTripId,
      isVisibleToGroup: true,
      clearGroupItemFields: true,
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'ui',
    );
    await deleteGroupStay(groupId, groupStay.id);
    await addStay(demoted);
    // Safely unlink external parties' personal activities referencing this stay
    for (final entry in _activities.entries) {
      if (entry.key == targetTripId) continue;
      bool changed = false;
      for (int i = 0; i < entry.value.length; i++) {
        final a = entry.value[i];
        if (a.stayId == groupStay.id) {
          entry.value[i] = a.copyWith(
            clearStayId: true,
            location: a.location ?? groupStay.address ?? groupStay.name,
          );
          changed = true;
        }
      }
      if (changed) {
        _getActivitiesController(entry.key).add(List.unmodifiable(entry.value));
      }
    }
    return demoted;
  }

  @override
  Future<Flight> downgradeGroupFlight({
    required String groupId,
    required Flight groupFlight,
    required String targetTripId,
  }) async {
    final demoted = groupFlight.copyWith(
      tripId: targetTripId,
      isVisibleToGroup: true,
      clearGroupItemFields: true,
      lastModifiedAt: DateTime.now(),
      lastModifiedSource: 'ui',
    );
    await deleteGroupFlight(groupId, groupFlight.id);
    await addFlight(demoted);
    // Safely unlink external parties' personal transfers referencing this flight
    for (final entry in _activities.entries) {
      if (entry.key == targetTripId) continue;
      bool changed = false;
      for (int i = 0; i < entry.value.length; i++) {
        final a = entry.value[i];
        if (a.flightId == groupFlight.id) {
          entry.value[i] = a.copyWith(clearFlightId: true);
          changed = true;
        }
      }
      if (changed) {
        _getActivitiesController(entry.key).add(List.unmodifiable(entry.value));
      }
    }
    return demoted;
  }

  @override
  Future<void> transferGroupItemOwnership({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String newOwnerTripId,
    required String newOwnerPartyName,
  }) async {
    switch (itemType) {
      case GroupItemType.activity:
        final list = _groupActivities[groupId];
        if (list == null) return;
        final idx = list.indexWhere((a) => a.id == itemId);
        if (idx != -1) {
          list[idx] = list[idx].copyWith(
            tripId: newOwnerTripId,
            ownerTripId: newOwnerTripId,
            ownerPartyName: newOwnerPartyName,
            lastModifiedAt: DateTime.now(),
          );
          _getGroupActivitiesController(groupId).add(List.unmodifiable(list));
        }
      case GroupItemType.stay:
        final list = _groupStays[groupId];
        if (list == null) return;
        final idx = list.indexWhere((s) => s.id == itemId);
        if (idx != -1) {
          list[idx] = list[idx].copyWith(
            tripId: newOwnerTripId,
            ownerTripId: newOwnerTripId,
            ownerPartyName: newOwnerPartyName,
            lastModifiedAt: DateTime.now(),
          );
          _getGroupStaysController(groupId).add(List.unmodifiable(list));
        }
      case GroupItemType.flight:
        final list = _groupFlights[groupId];
        if (list == null) return;
        final idx = list.indexWhere((f) => f.id == itemId);
        if (idx != -1) {
          list[idx] = list[idx].copyWith(
            tripId: newOwnerTripId,
            ownerTripId: newOwnerTripId,
            ownerPartyName: newOwnerPartyName,
            lastModifiedAt: DateTime.now(),
          );
          _getGroupFlightsController(groupId).add(List.unmodifiable(list));
        }
    }
  }

  @override
  Future<void> setGroupItemParticipation({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String partyTripId,
    required bool isParticipating,
  }) async {
    switch (itemType) {
      case GroupItemType.activity:
        final list = _groupActivities[groupId];
        if (list == null) return;
        final idx = list.indexWhere((a) => a.id == itemId);
        if (idx != -1) {
          final excluded = List<String>.from(list[idx].excludedTripIds);
          if (isParticipating) {
            excluded.remove(partyTripId);
          } else if (!excluded.contains(partyTripId)) {
            excluded.add(partyTripId);
          }
          list[idx] = list[idx].copyWith(
            excludedTripIds: excluded,
            lastModifiedAt: DateTime.now(),
          );
          _getGroupActivitiesController(groupId).add(List.unmodifiable(list));
        }
      case GroupItemType.stay:
        final list = _groupStays[groupId];
        if (list == null) return;
        final idx = list.indexWhere((s) => s.id == itemId);
        if (idx != -1) {
          final excluded = List<String>.from(list[idx].excludedTripIds);
          if (isParticipating) {
            excluded.remove(partyTripId);
          } else if (!excluded.contains(partyTripId)) {
            excluded.add(partyTripId);
          }
          list[idx] = list[idx].copyWith(
            excludedTripIds: excluded,
            lastModifiedAt: DateTime.now(),
          );
          _getGroupStaysController(groupId).add(List.unmodifiable(list));
        }
      case GroupItemType.flight:
        final list = _groupFlights[groupId];
        if (list == null) return;
        final idx = list.indexWhere((f) => f.id == itemId);
        if (idx != -1) {
          final excluded = List<String>.from(list[idx].excludedTripIds);
          if (isParticipating) {
            excluded.remove(partyTripId);
          } else if (!excluded.contains(partyTripId)) {
            excluded.add(partyTripId);
          }
          list[idx] = list[idx].copyWith(
            excludedTripIds: excluded,
            lastModifiedAt: DateTime.now(),
          );
          _getGroupFlightsController(groupId).add(List.unmodifiable(list));
        }
    }
  }

  @override
  Stream<GroupPartyDetails?> watchMyGroupPartyDetails({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String partyTripId,
  }) {
    final key = _detailsKey(groupId, itemType, itemId);
    final ctrl = _getPartyDetailsController(key);
    Future.microtask(
      () => ctrl.add(List.unmodifiable(_groupPartyDetails[key]?.values ?? const [])),
    );
    return ctrl.stream.map((all) {
      for (final d in all) {
        if (d.partyTripId == partyTripId) return d;
      }
      return null;
    });
  }

  @override
  Stream<List<GroupPartyDetails>> watchSharedGroupPartyDetails({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
  }) {
    final key = _detailsKey(groupId, itemType, itemId);
    final ctrl = _getPartyDetailsController(key);
    Future.microtask(
      () => ctrl.add(List.unmodifiable(_groupPartyDetails[key]?.values ?? const [])),
    );
    return ctrl.stream
        .map((all) => all.where((d) => d.isSharedWithGroup).toList());
  }

  @override
  Future<List<GroupPartyDetails>> getAccessibleGroupPartyDetails({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String myPartyTripId,
  }) async {
    final key = _detailsKey(groupId, itemType, itemId);
    final map = _groupPartyDetails[key];
    if (map == null) return const [];
    return map.values
        .where((d) => d.partyTripId == myPartyTripId || d.isSharedWithGroup)
        .toList();
  }

  @override
  Future<void> saveGroupPartyDetails(GroupPartyDetails details) async {
    final key = _detailsKey(details.groupId, details.itemType, details.itemId);
    final map = _groupPartyDetails.putIfAbsent(key, () => {});
    map[details.partyTripId] = details.copyWith(updatedAt: DateTime.now());
    _getPartyDetailsController(key).add(List.unmodifiable(map.values));
  }

  @override
  Future<void> deleteGroupPartyDetails({
    required String groupId,
    required GroupItemType itemType,
    required String itemId,
    required String partyTripId,
  }) async {
    final key = _detailsKey(groupId, itemType, itemId);
    final map = _groupPartyDetails[key];
    if (map != null) {
      map.remove(partyTripId);
      _getPartyDetailsController(key).add(List.unmodifiable(map.values));
    }
  }
}
