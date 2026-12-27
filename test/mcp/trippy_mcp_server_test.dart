import 'package:flutter_test/flutter_test.dart';
import 'package:trippy/mcp/trippy_mcp_models.dart';
import 'package:trippy/mcp/trippy_mcp_server.dart';
import 'package:trippy/mcp/trippy_mcp_service.dart';
import 'package:trippy/models/models.dart';

void main() {
  group('Trippy MCP Protocol & Service Tests', () {
    late TrippyMcpService service;
    late TrippyMcpServer server;

    setUp(() {
      // By default, server starts in unauthenticated sample mode (sample_user and sample_trip.json)
      service = TrippyMcpService(
        projectId: 'trippy-prod-4524f',
      );
      server = TrippyMcpServer(service: service);
    });

    test('initialize returns protocol version and serverInfo', () async {
      final req = JsonRpcRequest(
        id: 1,
        method: 'initialize',
        params: {
          'protocolVersion': '2024-11-05',
          'clientInfo': {'name': 'test-client', 'version': '1.0.0'},
        },
      );

      final resp = await server.handleRequest(req);
      expect(resp, isNotNull);
      expect(resp!.id, 1);
      expect(resp.error, isNull);

      final result = resp.result as Map<String, dynamic>;
      expect(result['protocolVersion'], '2024-11-05');
      expect(result['serverInfo']['name'], 'trippy-mcp-server');
    });

    test('tools/list returns all registered tools with valid schema', () async {
      final req = JsonRpcRequest(id: 2, method: 'tools/list');
      final resp = await server.handleRequest(req);

      expect(resp, isNotNull);
      final result = resp!.result as Map<String, dynamic>;
      final tools = result['tools'] as List<dynamic>;

      expect(tools.length, 36);
      final toolNames = tools.map((t) => t['name'] as String).toList();
      expect(toolNames, contains('trippy_list_trips'));
      expect(toolNames, contains('trippy_get_trip_details'));
      expect(toolNames, contains('trippy_create_activity'));
      expect(toolNames, contains('trippy_update_activity'));
      expect(toolNames, contains('trippy_delete_activity'));
      expect(toolNames, contains('trippy_create_stay'));
      expect(toolNames, contains('trippy_create_flight'));
      expect(toolNames, contains('trippy_apply_suggested_itinerary'));
      expect(toolNames, contains('trippy_add_link'));
      expect(toolNames, contains('trippy_upload_attachment'));
      expect(toolNames, contains('trippy_create_upload_link'));
    });

    test('trippy_list_trips defaults to unauthenticated sample trip', () async {
      final req = JsonRpcRequest(
        id: 3,
        method: 'tools/call',
        params: {
          'name': 'trippy_list_trips',
          'arguments': <String, dynamic>{},
        },
      );

      final resp = await server.handleRequest(req);
      expect(resp, isNotNull);
      final result = resp!.result as Map<String, dynamic>;
      expect(result['data']['authenticated'], isFalse);
      expect(result['data']['currentUserId'], 'sample_user');
      expect(result['data']['count'], 1);

      final trips = result['data']['trips'] as List<dynamic>;
      expect(trips.first['id'], 'trip_sample_pnw');
      expect(trips.first['destination'], contains('Seattle'));
    });

    test('trippy_get_trip_details returns sample trip with activities, stays, and flights', () async {
      final req = JsonRpcRequest(
        id: 4,
        method: 'tools/call',
        params: {
          'name': 'trippy_get_trip_details',
          'arguments': {'tripId': 'trip_sample_pnw'},
        },
      );

      final resp = await server.handleRequest(req);
      expect(resp, isNotNull);
      final result = resp!.result as Map<String, dynamic>;
      expect(result['data']['trip']['id'], 'trip_sample_pnw');
      expect(result['data']['trip']['ownerId'], 'sample_user');
      expect(result['data']['activities'], isA<List>());
      expect((result['data']['activities'] as List).length, 9);
      expect((result['data']['stays'] as List).length, 2);
      expect((result['data']['flights'] as List).length, 2);
    });

    test('trippy_create_activity stamps lastModifiedSource as mcp in-memory', () async {
      final req = JsonRpcRequest(
        id: 5,
        method: 'tools/call',
        params: {
          'name': 'trippy_create_activity',
          'arguments': {
            'tripId': 'trip_sample_pnw',
            'date': '2026-07-11',
            'startTime': '11:00',
            'endTime': '12:30',
            'title': 'Chihuly Garden and Glass',
            'category': 'attraction',
            'location': 'Seattle Center',
            'notes': 'Booked via MCP',
          },
        },
      );

      final resp = await server.handleRequest(req);
      expect(resp, isNotNull);
      final result = resp!.result as Map<String, dynamic>;
      final act = result['data']['activity'] as Map<String, dynamic>;

      expect(act['title'], 'Chihuly Garden and Glass');
      expect(act['lastModifiedSource'], 'mcp');
      expect(act['lastModifiedAt'], isNotNull);

      // Verify that message mentions in-memory only mode
      final msg = result['data']['message'] as String;
      expect(msg, contains('in-memory only'));
    });

    test('trippy_apply_suggested_itinerary translates daily itinerary into sample trip', () async {
      final req = JsonRpcRequest(
        id: 6,
        method: 'tools/call',
        params: {
          'name': 'trippy_apply_suggested_itinerary',
          'arguments': {
            'tripId': 'trip_sample_pnw',
            'date': '2026-07-12',
            'locations': ['Seattle', 'Capitol Hill'],
            'clearExistingActivities': false,
            'activities': [
              {
                'title': 'Volunteer Park Conservatory',
                'startTime': '14:00',
                'endTime': '15:30',
                'category': 'attraction',
                'location': 'Volunteer Park, Seattle',
                'notes': 'Historic Victorian greenhouse',
              },
              {
                'title': 'Dinner at Spinasse',
                'startTime': '18:30',
                'endTime': '20:30',
                'category': 'dining',
                'mealType': 'dinner',
                'cost': 120,
              },
            ],
          },
        },
      );

      final resp = await server.handleRequest(req);
      expect(resp, isNotNull);

      final result = resp!.result as Map<String, dynamic>;
      final data = result['data'] as Map<String, dynamic>;
      expect(data['activitiesCount'], 2);

      final content = result['content'] as List<dynamic>;
      final textContent = content.first['text'] as String;
      expect(textContent, contains('Proposed daily itinerary successfully applied'));
      expect(textContent, contains('Volunteer Park Conservatory'));
      expect(textContent, contains('unauthenticated mode'));

      // Check created activities details
      final createdActs = data['activities'] as List<dynamic>;
      for (final a in createdActs) {
        expect(a['lastModifiedSource'], 'mcp');
        expect(a['lastModifiedAt'], isNotNull);
      }
    });

    test('tools without tripId automatically resolve to sample trip for unauthenticated user', () async {
      final req = JsonRpcRequest(
        id: 7,
        method: 'tools/call',
        params: {
          'name': 'trippy_get_trip_details',
          'arguments': <String, dynamic>{},
        },
      );

      final resp = await server.handleRequest(req);
      expect(resp, isNotNull);
      final result = resp!.result as Map<String, dynamic>;
      final trip = result['data']['trip'] as Map<String, dynamic>;
      expect(trip['id'], 'trip_sample_pnw');
      expect(trip['ownerId'], 'sample_user');
    });

    test('unauthenticated in-memory changes do not persist and reset when initialize is received', () async {
      // 1. Add an activity as unauthenticated sample user
      final addReq = JsonRpcRequest(
        id: 8,
        method: 'tools/call',
        params: {
          'name': 'trippy_create_activity',
          'arguments': {
            'tripId': 'trip_sample_pnw',
            'date': '2026-07-11',
            'startTime': '15:00',
            'title': 'Temporary In-Memory Activity',
            'category': 'attraction',
          },
        },
      );
      await server.handleRequest(addReq);

      // Verify the activity is present in memory (now 10 activities)
      final detailsBefore = await service.executeTool('trippy_get_trip_details', {});
      final countBefore = (detailsBefore['data']['activities'] as List).length;
      expect(countBefore, 10);

      // 2. Another client connects (or current client reinitializes)
      final initReq = JsonRpcRequest(
        id: 9,
        method: 'initialize',
        params: {
          'protocolVersion': '2024-11-05',
          'clientInfo': {'name': 'other-device-client', 'version': '1.0.0'},
        },
      );
      await server.handleRequest(initReq);

      // 3. Verify sample data was cleanly reset to pristine bundle (back to 9 activities)
      final detailsAfter = await service.executeTool('trippy_get_trip_details', {});
      final countAfter = (detailsAfter['data']['activities'] as List).length;
      expect(countAfter, 9);
      final acts = detailsAfter['data']['activities'] as List<dynamic>;
      expect(acts.any((a) => a['title'] == 'Temporary In-Memory Activity'), isFalse);
    });

    test('a local server signs in the user it is told about', () async {
      expect(
        await service.authenticate(
            userId: 'google_user_999', email: 'traveler@gmail.com'),
        isNull,
      );
      expect(service.isAuthenticated, isTrue);
      expect(service.currentUserId, 'google_user_999');
      expect(service.currentUserEmail, 'traveler@gmail.com');
    });

    test('an invalid or forged Firebase ID token is refused', () async {
      expect(
        await service.authenticate(
            email: 'traveler@gmail.com', idToken: 'forged_or_invalid_jwt_token'),
        contains('not valid'),
      );
      expect(service.isAuthenticated, isFalse);
    });

    test('a passcode is needed when serverApiKey is configured', () async {
      final secureService = TrippyMcpService(
        projectId: 'trippy-prod-4524f',
        serverApiKey: 'super-secret-passcode-123',
      );
      expect(await secureService.authenticate(email: 'ann@example.com'),
          isNotNull);
      expect(secureService.isAuthenticated, isFalse);

      expect(
        await secureService.authenticate(
            userId: 'uid_ann', email: 'ann@example.com', key: 'super-secret-passcode-123'),
        isNull,
      );
      expect(secureService.isAuthenticated, isTrue);
      expect(secureService.currentUserEmail, 'ann@example.com');
      expect(secureService.currentUserId, 'uid_ann');
    });

    test('over HTTP, an email address or user ID alone is refused', () async {
      final httpService = TrippyMcpService(
        projectId: 'trippy-prod-4524f',
        isHttpMode: true,
      );
      expect(await httpService.authenticate(email: 'ann@example.com'),
          isNotNull);
      expect(await httpService.authenticate(userId: 'someone'), isNotNull);
      expect(httpService.isAuthenticated, isFalse);
    });

    test('a Personal Access Token signs in its owner', () async {
      final patService = TrippyMcpService(
        projectId: 'trippy-prod-4524f',
        isHttpMode: true,
        preconfiguredPats: {
          'trippy_pat_test_ann_123': {
            'userId': 'uid_ann',
            'userEmail': 'ann@example.com',
            'name': 'Grok Bot PAT',
          },
        },
      );
      for (final email in [null, 'ann@example.com']) {
        final caller = patService.forCaller();
        expect(
          await caller.authenticate(
              key: 'trippy_pat_test_ann_123', email: email),
          isNull,
        );
        expect(caller.isAuthenticated, isTrue);
        expect(caller.currentUserEmail, 'ann@example.com');
        expect(caller.currentUserId, 'uid_ann');
      }
      expect(patService.isAuthenticated, isFalse);
    });

    test('a Personal Access Token cannot be used for another email', () async {
      final patService = TrippyMcpService(
        projectId: 'trippy-prod-4524f',
        isHttpMode: true,
        preconfiguredPats: {
          'trippy_pat_test_ann_123': {
            'userId': 'uid_ann',
            'userEmail': 'ann@example.com',
            'name': 'Grok Bot PAT',
          },
        },
      );
      expect(
        await patService.authenticate(
            key: 'trippy_pat_test_ann_123', email: 'ben@example.com'),
        contains('another account'),
      );
      expect(patService.isAuthenticated, isFalse);
    });

    test('an editor sees the trips of others that they are on', () async {
      expect(await service.authenticate(
          userId: 'uid_ben', email: 'ben@example.com'), isNull);
      expect(service.isAuthenticated, isTrue);
      expect(service.currentUserEmail, 'ben@example.com');
      expect(service.currentUserId, 'uid_ben');

      // Create a trip owned by Ann where Ben is an editor
      final now = DateTime.now();
      final coEditedTrip = Trip(
        id: 'trip_shared_2026',
        title: 'Portugal together',
        destination: 'Lisbon & Porto',
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 15),
        ownerId: 'uid_ann',
        inviteCode: 'PORTO26',
        defaultInviteRole: MemberRole.editor,
        members: {
          'uid_ann': MemberRole.owner,
          'uid_ben': MemberRole.editor,
        },
        createdAt: now,
        updatedAt: now,
        lastModifiedAt: now,
        lastModifiedSource: 'ui',
      );

      // Import into server service memory
      service.importBundle(TripBundle(
        version: 1,
        trip: coEditedTrip,
        stays: const [],
        activities: const [],
        flights: const [],
      ));

      // Call trippy_list_trips as Ben
      final listResp = await server.handleRequest(JsonRpcRequest(
        id: 113,
        method: 'tools/call',
        params: {'name': 'trippy_list_trips', 'arguments': {}},
      ));

      expect(listResp, isNotNull);
      final listData = (listResp!.result as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect(listData['currentUserId'], 'uid_ben');
      expect(listData['count'], 1);
      final trips = listData['trips'] as List<dynamic>;
      expect(trips.first['id'], 'trip_shared_2026');
      expect(trips.first['userRole'], 'editor');
      expect(trips.first['isCurrentUser'], isTrue);
    });

    test('attachments accept a category and a pin, and keep them', () async {
      const url = 'https://example.com/voucher.pdf';
      Future<Map<String, AttachmentMeta>> call(
        String tool,
        Map<String, dynamic> args,
      ) async {
        final result = await service.executeTool(tool, {
          'tripId': 'trip_sample_pnw',
          ...args,
        });
        expect(result['isError'], isNot(true));
        final details = await service.executeTool(
            'trippy_get_trip_details', {'tripId': 'trip_sample_pnw'});
        final stays = details['data']['stays'] as List<dynamic>;
        final stay = stays.firstWhere((s) => s['id'] == 'stay_sample_01');
        return AttachmentMeta.mapFrom((stay as Map)['attachmentMeta']);
      }

      var meta = await call('trippy_update_stay', {
        'stayId': 'stay_sample_01',
        'attachments': [
          {'label': 'Voucher', 'url': url, 'category': 'insurance', 'isPinned': true},
          'Plain|https://example.com/plain.pdf',
        ],
      });
      expect(meta.length, 1);
      expect(meta.of(url).category, AttachmentCategory.insurance);
      expect(meta.of(url).isPinned, isTrue);

      // An update that does not mention it, then one with an unknown category.
      meta = await call(
          'trippy_update_stay', {'stayId': 'stay_sample_01', 'notes': 'x'});
      expect(meta.of(url).isPinned, isTrue);
      meta = await call('trippy_update_stay', {
        'stayId': 'stay_sample_01',
        'addAttachments': [
          {'url': url, 'category': 'nonsense', 'isPinned': false},
        ],
      });
      expect(meta.of(url).category, AttachmentCategory.insurance);
      expect(meta.of(url).isPinned, isFalse);

      meta = await call('trippy_add_link', {
        'targetType': 'stay',
        'targetId': 'stay_sample_01',
        'url': 'https://example.com/visa.pdf',
        'label': 'Visa',
        'isAttachment': true,
        'category': 'visa',
      });
      expect(meta.of('https://example.com/visa.pdf').category,
          AttachmentCategory.visa);
    });

    test('trippy_update_stay supports links, addLinks, attachments, and addAttachments with flexible formats', () async {
      // 1. Update stay with links as objects [{"label": "...", "url": "..."}] and plain URLs
      final updateReq = JsonRpcRequest(
        id: 13,
        method: 'tools/call',
        params: {
          'name': 'trippy_update_stay',
          'arguments': {
            'tripId': 'trip_sample_pnw',
            'stayId': 'stay_sample_01',
            'links': [
              {'label': 'Official Website', 'url': 'https://thestatehotel.com'},
              'https://booking.com/hotel/sea7721',
            ],
            'attachments': [
              {'title': 'Hotel Booking PDF', 'url': 'https://storage.googleapis.com/trippy/sea_stay.pdf'},
            ],
          },
        },
      );

      final resp1 = await server.handleRequest(updateReq);
      expect(resp1, isNotNull);
      final stay1 = (resp1!.result as Map<String, dynamic>)['data']['stay'] as Map<String, dynamic>;
      expect(stay1['links'], [
        'Official Website|https://thestatehotel.com',
        'https://booking.com/hotel/sea7721',
      ]);
      expect(stay1['attachments'], [
        'Hotel Booking PDF|https://storage.googleapis.com/trippy/sea_stay.pdf',
      ]);
      expect(stay1['lastModifiedSource'], 'mcp');

      // 2. Append additional links and attachments via addLinks and addAttachments
      final appendReq = JsonRpcRequest(
        id: 14,
        method: 'tools/call',
        params: {
          'name': 'trippy_update_stay',
          'arguments': {
            'tripId': 'trip_sample_pnw',
            'stayId': 'stay_sample_01',
            'addLinks': ['TripAdvisor Review|https://tripadvisor.com/state_hotel'],
            'addAttachments': ['Rooftop Guide|https://storage.googleapis.com/trippy/rooftop.png'],
          },
        },
      );

      final resp2 = await server.handleRequest(appendReq);
      expect(resp2, isNotNull);
      final stay2 = (resp2!.result as Map<String, dynamic>)['data']['stay'] as Map<String, dynamic>;
      expect(stay2['links'], [
        'Official Website|https://thestatehotel.com',
        'https://booking.com/hotel/sea7721',
        'TripAdvisor Review|https://tripadvisor.com/state_hotel',
      ]);
      expect(stay2['attachments'], [
        'Hotel Booking PDF|https://storage.googleapis.com/trippy/sea_stay.pdf',
        'Rooftop Guide|https://storage.googleapis.com/trippy/rooftop.png',
      ]);
    });

    test('trippy_update_activity supports ticketUrl, links, addLinks, attachments, and addAttachments', () async {
      // 1. Update activity with ticketUrl and links
      final updateReq = JsonRpcRequest(
        id: 15,
        method: 'tools/call',
        params: {
          'name': 'trippy_update_activity',
          'arguments': {
            'tripId': 'trip_sample_pnw',
            'activityId': 'act_sample_02',
            'ticketUrl': 'https://pikeplacemarket.org/tours',
            'links': [
              {'label': 'Pike Place Guide', 'url': 'https://pikeplacemarket.org'},
              'Vendor Map|https://pikeplacemarket.org/map',
            ],
            'attachments': [
              'Food Pass|https://storage.googleapis.com/trippy/pike_pass.pdf',
            ],
          },
        },
      );

      final resp1 = await server.handleRequest(updateReq);
      expect(resp1, isNotNull);
      final act1 = (resp1!.result as Map<String, dynamic>)['data']['activity'] as Map<String, dynamic>;
      expect(act1['ticketUrl'], 'https://pikeplacemarket.org/tours');
      expect(act1['links'], [
        'Pike Place Guide|https://pikeplacemarket.org',
        'Vendor Map|https://pikeplacemarket.org/map',
      ]);
      expect(act1['attachments'], [
        'Food Pass|https://storage.googleapis.com/trippy/pike_pass.pdf',
      ]);
      expect(act1['lastModifiedSource'], 'mcp');

      // 2. Add more links using addLinks
      final appendReq = JsonRpcRequest(
        id: 16,
        method: 'tools/call',
        params: {
          'name': 'trippy_update_activity',
          'arguments': {
            'tripId': 'trip_sample_pnw',
            'activityId': 'act_sample_02',
            'addLinks': ['Yelp Page|https://yelp.com/pikeplace'],
          },
        },
      );

      final resp2 = await server.handleRequest(appendReq);
      expect(resp2, isNotNull);
      final act2 = (resp2!.result as Map<String, dynamic>)['data']['activity'] as Map<String, dynamic>;
      expect(act2['ticketUrl'], 'https://pikeplacemarket.org/tours');
      expect(act2['links'], [
        'Pike Place Guide|https://pikeplacemarket.org',
        'Vendor Map|https://pikeplacemarket.org/map',
        'Yelp Page|https://yelp.com/pikeplace',
      ]);
    });

    test('trippy_update_flight supports links, addLinks, attachments, and addAttachments', () async {
      final updateReq = JsonRpcRequest(
        id: 17,
        method: 'tools/call',
        params: {
          'name': 'trippy_update_flight',
          'arguments': {
            'tripId': 'trip_sample_pnw',
            'flightId': 'flt_sample_01',
            'links': [
              {'label': 'Flight Status', 'url': 'https://flightaware.com/live/flight/DAL1420'},
            ],
            'attachments': [
              'Boarding Pass|https://storage.googleapis.com/trippy/delta_pass.pkpass',
            ],
          },
        },
      );

      final resp = await server.handleRequest(updateReq);
      expect(resp, isNotNull);
      final flight = (resp!.result as Map<String, dynamic>)['data']['flight'] as Map<String, dynamic>;
      expect(flight['links'], [
        'Flight Status|https://flightaware.com/live/flight/DAL1420',
      ]);
      expect(flight['attachments'], [
        'Boarding Pass|https://storage.googleapis.com/trippy/delta_pass.pkpass',
      ]);
      expect(flight['lastModifiedSource'], 'mcp');
    });

    test('trippy_create_activity and trippy_create_stay support links and attachments at creation time', () async {
      final createActReq = JsonRpcRequest(
        id: 18,
        method: 'tools/call',
        params: {
          'name': 'trippy_create_activity',
          'arguments': {
            'tripId': 'trip_sample_pnw',
            'date': '2026-07-13',
            'startTime': '14:00',
            'title': 'Capilano Suspension Bridge',
            'ticketUrl': 'https://capbridge.com/tickets',
            'links': [
              {'name': 'Official Portal', 'url': 'https://capbridge.com'},
            ],
            'attachments': [
              'E-Ticket Voucher|https://storage.googleapis.com/trippy/cap_ticket.pdf',
            ],
          },
        },
      );

      final actResp = await server.handleRequest(createActReq);
      expect(actResp, isNotNull);
      final act = (actResp!.result as Map<String, dynamic>)['data']['activity'] as Map<String, dynamic>;
      expect(act['ticketUrl'], 'https://capbridge.com/tickets');
      expect(act['links'], ['Official Portal|https://capbridge.com']);
      expect(act['attachments'], ['E-Ticket Voucher|https://capbridge.com/tickets' == '' ? '' : 'E-Ticket Voucher|https://storage.googleapis.com/trippy/cap_ticket.pdf']);

      final createStayReq = JsonRpcRequest(
        id: 19,
        method: 'tools/call',
        params: {
          'name': 'trippy_create_stay',
          'arguments': {
            'tripId': 'trip_sample_pnw',
            'type': 'hotel',
            'name': 'Pan Pacific Vancouver',
            'checkInDate': '2026-07-14',
            'checkOutDate': '2026-07-15',
            'links': ['https://panpacific.com'],
            'attachments': ['Confirmation Receipt|https://storage.googleapis.com/trippy/receipt.pdf'],
          },
        },
      );

      final stayResp = await server.handleRequest(createStayReq);
      expect(stayResp, isNotNull);
      final stay = (stayResp!.result as Map<String, dynamic>)['data']['stay'] as Map<String, dynamic>;
      expect(stay['links'], ['https://panpacific.com']);
      expect(stay['attachments'], ['Confirmation Receipt|https://storage.googleapis.com/trippy/receipt.pdf']);
    });

    test('trippy_add_link adds arbitrary session-protected URLs like Expedia to stay, activity, and flight', () async {
      final server = TrippyMcpServer();

      final addStayLinkReq = JsonRpcRequest(
        id: 20,
        method: 'tools/call',
        params: {
          'name': 'trippy_add_link',
          'arguments': {
            'targetType': 'stay',
            'targetName': 'Fairmont',
            'url': 'https://www.expedia.com/trips/73554038212063',
            'label': 'Expedia Reservation',
          },
        },
      );

      final stayResp = await server.handleRequest(addStayLinkReq);
      expect(stayResp, isNotNull);
      final stayData = (stayResp!.result as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect(stayData['linkAdded'], 'Expedia Reservation|https://www.expedia.com/trips/73554038212063');
      expect((stayData['links'] as List).contains('Expedia Reservation|https://www.expedia.com/trips/73554038212063'), isTrue);
    });

    test('trippy_apply_suggested_itinerary updates existing activities in-place instead of creating duplicates', () async {
      // Sample trip starts with 9 activities, including 'Pike Place Market Food Tour' (act_sample_02) on 2026-07-10.
      final tripDetailsBefore = await service.executeTool('trippy_get_trip_details', {'tripId': 'trip_sample_pnw'});
      final initialActivities = (tripDetailsBefore['data']['activities'] as List);
      expect(initialActivities.length, 9);
      final initialPikePlace = initialActivities.firstWhere((a) => a['id'] == 'act_sample_02');
      expect(initialPikePlace['title'], 'Pike Place Market Food Tour');
      expect(initialPikePlace['cost'], 35.0);

      // Apply suggested itinerary for 2026-07-10 containing:
      // 1. Pike Place Market Food Tour (existing -> should be updated in-place)
      // 2. Evening Space Needle Visit (new -> should be added)
      final applyReq = JsonRpcRequest(
        id: 21,
        method: 'tools/call',
        params: {
          'name': 'trippy_apply_suggested_itinerary',
          'arguments': {
            'tripId': 'trip_sample_pnw',
            'date': '2026-07-10',
            'clearExistingActivities': false,
            'activities': [
              {
                'title': 'Pike Place Market Food Tour',
                'notes': 'Updated tasting notes and booked tickets via MCP.',
                'cost': 45.0,
                'bookingStatus': 'confirmed',
                'ticketUrl': 'https://pikeplacemarket.org/tickets',
              },
              {
                'title': 'Evening Space Needle Visit',
                'startTime': '19:00',
                'endTime': '20:30',
                'category': 'attraction',
                'location': 'Space Needle, Seattle',
              },
            ],
          },
        },
      );

      final resp = await server.handleRequest(applyReq);
      expect(resp, isNotNull);
      final result = resp!.result as Map<String, dynamic>;
      final data = result['data'] as Map<String, dynamic>;
      expect(data['updatedActivitiesCount'], 1);
      expect(data['newActivitiesCount'], 1);

      // Verify overall activities count increased by only 1 (from 9 to 10), not 2!
      final tripDetailsAfter = await service.executeTool('trippy_get_trip_details', {'tripId': 'trip_sample_pnw'});
      final updatedActivities = (tripDetailsAfter['data']['activities'] as List);
      expect(updatedActivities.length, 10);

      // Verify that act_sample_02 was updated in-place (ID preserved, cost/notes/status updated)
      final matchingPikePlace = updatedActivities.where((a) => a['title'].toString().contains('Pike Place')).toList();
      expect(matchingPikePlace.length, 1, reason: 'Must not have duplicate activities for Pike Place');
      expect(matchingPikePlace.first['id'], 'act_sample_02');
      expect(matchingPikePlace.first['cost'], 45.0);
      expect(matchingPikePlace.first['bookingStatus'], 'booked');
      expect(matchingPikePlace.first['ticketUrl'], 'https://pikeplacemarket.org/tickets');
      expect(matchingPikePlace.first['notes'], contains('Updated tasting notes'));
    });

    test('Group Trip: trippy_get_trip_details surfaces opted-in Group Items with ownership annotations', () async {
      final now = DateTime(2026, 6, 1);
      final partyTrip = Trip(
        id: 'trip_party_alice',
        title: 'Alice Kyoto',
        destination: 'Kyoto',
        startDate: DateTime(2026, 8, 1),
        endDate: DateTime(2026, 8, 5),
        inviteCode: 'ALC-26',
        ownerId: 'sample_user',
        members: const {'sample_user': MemberRole.owner},
        groupId: 'grp_kyoto_2026',
        groupPartyName: 'Alice',
        groupPartyColor: '#3B82F6',
        createdAt: now,
        updatedAt: now,
      );

      service.importBundle(TripBundle(
        version: 1,
        trip: partyTrip,
        activities: [
          Activity(
            id: 'act_personal_1',
            tripId: 'trip_party_alice',
            date: DateTime(2026, 8, 2),
            startTime: '09:00',
            title: 'Personal Matcha Cafe',
          ),
        ],
        stays: const [],
        flights: const [],
      ));

      service.seedGroupItems(
        groupId: 'grp_kyoto_2026',
        activities: [
          Activity(
            id: 'act_grp_owned',
            tripId: 'trip_party_alice',
            date: DateTime(2026, 8, 2),
            startTime: '12:00',
            title: 'Group Kaiseki Lunch',
            groupId: 'grp_kyoto_2026',
            ownerTripId: 'trip_party_alice',
            ownerPartyName: 'Alice',
          ),
          Activity(
            id: 'act_grp_peer',
            tripId: 'trip_party_bob',
            date: DateTime(2026, 8, 2),
            startTime: '18:00',
            title: 'Bob Organized Gion Walk',
            groupId: 'grp_kyoto_2026',
            ownerTripId: 'trip_party_bob',
            ownerPartyName: 'Bob & Sam',
          ),
          Activity(
            id: 'act_grp_opted_out',
            tripId: 'trip_party_bob',
            date: DateTime(2026, 8, 3),
            startTime: '22:00',
            title: 'Late Karaoke (Opted Out)',
            groupId: 'grp_kyoto_2026',
            ownerTripId: 'trip_party_bob',
            ownerPartyName: 'Bob & Sam',
            excludedTripIds: const ['trip_party_alice'],
          ),
        ],
        stays: [
          Stay(
            id: 'stay_grp_villa',
            tripId: 'trip_party_bob',
            type: StayType.hotel,
            name: 'Shared Machiya House',
            checkInDate: DateTime(2026, 8, 1),
            checkOutDate: DateTime(2026, 8, 5),
            groupId: 'grp_kyoto_2026',
            ownerTripId: 'trip_party_bob',
            ownerPartyName: 'Bob & Sam',
          ),
        ],
        flights: [
          Flight(
            id: 'fl_grp_ana',
            tripId: 'trip_party_alice',
            airline: 'ANA',
            flightNumber: 'NH7',
            departureAirport: 'SFO',
            arrivalAirport: 'KIX',
            departureTime: DateTime(2026, 8, 1, 10, 0),
            arrivalTime: DateTime(2026, 8, 2, 14, 0),
            groupId: 'grp_kyoto_2026',
            ownerTripId: 'trip_party_alice',
            ownerPartyName: 'Alice',
          ),
        ],
      );

      final resp = await service.executeTool('trippy_get_trip_details', {
        'tripId': 'trip_party_alice',
      });
      final data = resp['data'] as Map<String, dynamic>;
      expect(data['trip']['isInGroup'], isTrue);
      expect(data['trip']['groupId'], 'grp_kyoto_2026');

      final acts = data['activities'] as List<dynamic>;
      expect(acts.length, 3); // personal + owned group + peer group (opted-out excluded)
      expect(acts.any((a) => a['id'] == 'act_grp_opted_out'), isFalse);

      final personal = acts.firstWhere((a) => a['id'] == 'act_personal_1');
      expect(personal['isGroupItem'], isFalse);
      expect(personal['canEdit'], isTrue);

      final ownedGroup = acts.firstWhere((a) => a['id'] == 'act_grp_owned');
      expect(ownedGroup['isGroupItem'], isTrue);
      expect(ownedGroup['ownerPartyName'], 'Alice');
      expect(ownedGroup['canEdit'], isTrue);

      final peerGroup = acts.firstWhere((a) => a['id'] == 'act_grp_peer');
      expect(peerGroup['isGroupItem'], isTrue);
      expect(peerGroup['ownerPartyName'], 'Bob & Sam');
      expect(peerGroup['canEdit'], isFalse);

      final stays = data['stays'] as List<dynamic>;
      expect(stays.length, 1);
      expect(stays.first['isGroupItem'], isTrue);
      expect(stays.first['ownerPartyName'], 'Bob & Sam');
      expect(stays.first['canEdit'], isFalse);

      final flights = data['flights'] as List<dynamic>;
      expect(flights.length, 1);
      expect(flights.first['isGroupItem'], isTrue);
      expect(flights.first['ownerPartyName'], 'Alice');
      expect(flights.first['canEdit'], isTrue);
    });

    test('Group Trip: MCP enforces party-level ownership on Group Item mutations', () async {
      final now = DateTime(2026, 6, 1);
      final partyTrip = Trip(
        id: 'trip_party_alice',
        title: 'Alice Kyoto',
        destination: 'Kyoto',
        startDate: DateTime(2026, 8, 1),
        endDate: DateTime(2026, 8, 5),
        inviteCode: 'ALC-26',
        ownerId: 'sample_user',
        members: const {'sample_user': MemberRole.owner},
        groupId: 'grp_kyoto_2026',
        groupPartyName: 'Alice',
        createdAt: now,
        updatedAt: now,
      );

      service.importBundle(TripBundle(
        version: 1,
        trip: partyTrip,
        activities: const [],
        stays: const [],
        flights: const [],
      ));

      service.seedGroupItems(
        groupId: 'grp_kyoto_2026',
        activities: [
          Activity(
            id: 'act_grp_owned',
            tripId: 'trip_party_alice',
            date: DateTime(2026, 8, 2),
            startTime: '12:00',
            title: 'Group Kaiseki Lunch',
            groupId: 'grp_kyoto_2026',
            ownerTripId: 'trip_party_alice',
            ownerPartyName: 'Alice',
          ),
          Activity(
            id: 'act_grp_peer',
            tripId: 'trip_party_bob',
            date: DateTime(2026, 8, 2),
            startTime: '18:00',
            title: 'Bob Organized Gion Walk',
            groupId: 'grp_kyoto_2026',
            ownerTripId: 'trip_party_bob',
            ownerPartyName: 'Bob & Sam',
          ),
        ],
        stays: [
          Stay(
            id: 'stay_grp_peer',
            tripId: 'trip_party_bob',
            type: StayType.hotel,
            name: 'Shared Machiya House',
            checkInDate: DateTime(2026, 8, 1),
            checkOutDate: DateTime(2026, 8, 5),
            groupId: 'grp_kyoto_2026',
            ownerTripId: 'trip_party_bob',
            ownerPartyName: 'Bob & Sam',
          ),
        ],
        flights: [
          Flight(
            id: 'fl_grp_peer',
            tripId: 'trip_party_bob',
            airline: 'JAL',
            flightNumber: 'JL1',
            departureAirport: 'SFO',
            arrivalAirport: 'HND',
            departureTime: DateTime(2026, 8, 1, 11, 0),
            arrivalTime: DateTime(2026, 8, 2, 15, 0),
            groupId: 'grp_kyoto_2026',
            ownerTripId: 'trip_party_bob',
            ownerPartyName: 'Bob & Sam',
          ),
        ],
      );

      // 1. Reject updating/deleting/linking peer-owned Group Items
      final updatePeerAct = await service.executeTool('trippy_update_activity', {
        'tripId': 'trip_party_alice',
        'activityId': 'act_grp_peer',
        'title': 'Hijacked Walk',
      });
      expect(updatePeerAct['isError'], isTrue);
      expect(updatePeerAct['content'].first['text'], contains('Permission denied'));
      expect(updatePeerAct['content'].first['text'], contains('Bob & Sam'));

      final deletePeerAct = await service.executeTool('trippy_delete_activity', {
        'tripId': 'trip_party_alice',
        'activityId': 'act_grp_peer',
      });
      expect(deletePeerAct['isError'], isTrue);
      expect(deletePeerAct['content'].first['text'], contains('Permission denied'));

      final updatePeerStay = await service.executeTool('trippy_update_stay', {
        'tripId': 'trip_party_alice',
        'stayId': 'stay_grp_peer',
        'name': 'Renamed Stay',
      });
      expect(updatePeerStay['isError'], isTrue);
      expect(updatePeerStay['content'].first['text'], contains('Permission denied'));

      final deletePeerFlight = await service.executeTool('trippy_delete_flight', {
        'tripId': 'trip_party_alice',
        'flightId': 'fl_grp_peer',
      });
      expect(deletePeerFlight['isError'], isTrue);
      expect(deletePeerFlight['content'].first['text'], contains('Permission denied'));

      final addLinkPeerStay = await service.executeTool('trippy_add_link', {
        'tripId': 'trip_party_alice',
        'targetType': 'stay',
        'targetId': 'stay_grp_peer',
        'url': 'https://example.com/airbnb',
      });
      expect(addLinkPeerStay['isError'], isTrue);
      expect(addLinkPeerStay['content'].first['text'], contains('Permission denied'));

      // 2. Allow updating owned Group Item and stamp lastModifiedSource='mcp'
      final updateOwnedAct = await service.executeTool('trippy_update_activity', {
        'tripId': 'trip_party_alice',
        'activityId': 'act_grp_owned',
        'notes': 'Confirmed table for 6',
      });
      expect(updateOwnedAct['isError'], isNull);
      final updatedAct = updateOwnedAct['data']['activity'] as Map<String, dynamic>;
      expect(updatedAct['notes'], 'Confirmed table for 6');
      expect(updatedAct['lastModifiedSource'], 'mcp');
      expect(updatedAct['isGroupItem'], isTrue);
      expect(updatedAct['canEdit'], isTrue);
    });

    test('Group Trip: a dissolved group is treated as not in a group', () async {
      final now = DateTime(2026, 6, 1);
      service.setAuth(userId: 'user_alice', email: 'alice@example.com');
      service.importBundle(TripBundle(
        version: 1,
        trip: Trip(
          id: 'trip_party_alice',
          title: 'Kyoto',
          destination: 'Kyoto',
          startDate: now,
          endDate: now,
          ownerId: service.currentUserId,
          inviteCode: 'KYO-1',
          members: {service.currentUserId: MemberRole.owner},
          groupId: 'grp_gone',
          groupPartyName: 'Alice',
          createdAt: now,
          updatedAt: now,
        ),
        stays: const [],
        activities: [
          Activity(
            id: 'act_personal',
            tripId: 'trip_party_alice',
            date: now,
            startTime: '09:00',
            title: 'Walk',
          ),
        ],
        flights: const [],
      ));
      service.seedGroupItems(
        groupId: 'grp_gone',
        status: TripGroupStatus.dissolved,
        activities: [
          Activity(
            id: 'act_stale',
            tripId: 'trip_party_bob',
            date: now,
            startTime: '12:00',
            title: 'Stale lunch',
            groupId: 'grp_gone',
            ownerTripId: 'trip_party_bob',
            ownerPartyName: 'Bob',
          ),
        ],
      );

      final details = await service.executeTool('trippy_get_trip_details', {
        'tripId': 'trip_party_alice',
      });
      final data = details['data'] as Map<String, dynamic>;
      expect(data['trip']['isInGroup'], isFalse);
      expect(data['trip'].containsKey('groupId'), isFalse);
      expect(data['activities'].map((a) => a['id']), ['act_personal']);

      final personal = await service.executeTool('trippy_update_activity', {
        'tripId': 'trip_party_alice',
        'activityId': 'act_personal',
        'title': 'Long walk',
      });
      expect(personal['isError'], isNot(true));

      // Not found, rather than refused as another party's item.
      final stale = await service.executeTool('trippy_update_activity', {
        'tripId': 'trip_party_alice',
        'activityId': 'act_stale',
        'title': 'Hijack',
      });
      expect(stale['isError'], isTrue);
      expect(stale['content'][0]['text'], isNot(contains('owned by')));
    });
  });
}
