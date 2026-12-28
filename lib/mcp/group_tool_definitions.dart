import 'trippy_mcp_models.dart';

const _text = {'type': 'string'};
const _day = {'type': 'string', 'description': 'YYYY-MM-DD'};
const _groupId = {
  'type': 'string',
  'description': 'ID of the group, from trippy_list_groups.',
};
const _tripId = {
  'type': 'string',
  'description': 'ID of the trip, from trippy_get_group.',
};
const _requestId = {
  'type': 'string',
  'description': 'A text of your choice, new for each request of the user. '
      'Send the same again when you repeat a request that failed, so nothing '
      'is added twice.',
};
const _type = {
  'type': 'string',
  'enum': ['flight', 'stay', 'activity'],
};
const _tripIds = {'type': 'array', 'items': _text};
const _trips = {
  'type': 'array',
  'description': 'One entry for each trip. People who travel together share a '
      'trip, so ask if it is not clear who does.',
  'items': {
    'type': 'object',
    'properties': {
      'travelers': {
        'type': 'array',
        'items': {
          'type': 'object',
          'properties': {
            'name': _text,
            'email': {
              'type': 'string',
              'description': 'Optional, for the invitation later. Only the '
                  'coordinators see it.',
            },
          },
          'required': ['name'],
        },
      },
      'startDate': _day,
      'endDate': _day,
    },
    'required': ['travelers'],
  },
};

/// The tools for groups and for planning the trips of others
const groupTools = [
  McpTool(
    name: 'trippy_list_groups',
    description: 'List the group trips of the user: several trips to the same '
        'event or place. The user is the owner or a co-manager of a group '
        'they coordinate, or a member with their own trip.',
    inputSchema: {'type': 'object', 'properties': <String, Object>{}},
  ),
  McpTool(
    name: 'trippy_get_group',
    description: 'Get a group: its trips with who travels, who joined or was '
        'invited, its coordinators, and its shared plans. For the plans of '
        'one trip use trippy_get_trip_details, and for what is missing '
        'trippy_get_logistics.',
    inputSchema: {
      'type': 'object',
      'properties': {'groupId': _groupId},
      'required': ['groupId'],
    },
  ),
  McpTool(
    name: 'trippy_create_group',
    description: 'Create a group trip. With "coordinated", the user plans the '
        'trips for the travelers, which can be created right away from '
        '"trips". With "self", everybody plans their own trip and joins with '
        'a code. Ask whether the user travels too: if so, send "tripId" for '
        'a trip they have, or "newTripForUser". Don\'t list them in "trips". '
        'Nobody is contacted.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'title': _text,
        'destination': _text,
        'startDate': _day,
        'endDate': _day,
        'mode': {
          'type': 'string',
          'enum': ['coordinated', 'self'],
        },
        'trips': _trips,
        'tripId': {
          'type': 'string',
          'description': 'Optional: a trip of the user to put in the group.',
        },
        'newTripForUser': {
          'type': 'boolean',
          'description': 'True to put a new trip of the user in the group, '
              'with its destination and dates.',
        },
        'yourName': {
          'type': 'string',
          'description': 'How the travelers see the user. Only needed if '
              'Trippy asks for it.',
        },
        'requestId': _requestId,
      },
      'required': ['title', 'destination', 'startDate', 'endDate', 'mode'],
    },
  ),
  McpTool(
    name: 'trippy_update_group',
    description: 'Change the title, destination or dates of a group. The '
        'trips in it keep theirs.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'groupId': _groupId,
        'title': _text,
        'destination': _text,
        'startDate': _day,
        'endDate': _day,
      },
      'required': ['groupId'],
    },
  ),
  McpTool(
    name: 'trippy_add_travelers',
    description: 'Create trips for travelers in a group that the user '
        'coordinates, up to 50. With "tripId", add the people to that trip '
        'instead. Nobody is contacted.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'groupId': _groupId,
        'tripId': _tripId,
        'trips': _trips,
        'requestId': _requestId,
      },
      'required': ['trips'],
    },
  ),
  McpTool(
    name: 'trippy_update_traveler',
    description: 'Change the name or email of a traveler, or the color of '
        'their trip in the group. An empty email removes it.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'tripId': _tripId,
        'travelerId': _text,
        'name': _text,
        'email': _text,
        'color': {'type': 'string', 'description': 'Such as "#2563EB".'},
      },
      'required': ['tripId'],
    },
  ),
  McpTool(
    name: 'trippy_remove_from_group',
    description: 'Take a trip out of its group. The trip still exists. Its '
        'travelers lose the shared plans. Ask the user first.',
    inputSchema: {
      'type': 'object',
      'properties': {'tripId': _tripId},
      'required': ['tripId'],
    },
  ),
  McpTool(
    name: 'trippy_get_invitation',
    description: 'Prepare an invitation and return its text and link, for the '
        'user to send. With "tripId", it is for one traveler of a trip the '
        'user coordinates, who becomes an Editor of that trip only. With '
        '"groupId", it is for a group where everybody plans their own trip. '
        'Trippy sends nothing.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'groupId': _groupId,
        'tripId': _tripId,
        'travelerId': _text,
        'message': {
          'type': 'string',
          'description': 'Optional words of the user in the invitation.',
        },
      },
    },
  ),
  McpTool(
    name: 'trippy_add_to_trips',
    description: 'Add one flight, stay or activity to several trips that the '
        'user coordinates. "copies" gives each trip its own, which is right '
        'for bookings with their own code or seat. "shared" is one plan that '
        'is changed once for everybody, such as a dinner. Use "plan" for a '
        'new one, or "fromTripId" and "itemId" for one that is there. The '
        'answer names who has other plans at that time.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'groupId': _groupId,
        'type': _type,
        'as': {
          'type': 'string',
          'enum': ['copies', 'shared'],
        },
        'plan': {
          'type': 'object',
          'description': 'The fields of trippy_create_flight, '
              'trippy_create_stay or trippy_create_activity, without '
              '"tripId".',
        },
        'fromTripId': _text,
        'itemId': _text,
        'tripIds': {
          ..._tripIds,
          'description': 'Who gets it. Everybody if left out.',
        },
        'requestId': _requestId,
      },
      'required': ['groupId', 'type', 'as'],
    },
  ),
  McpTool(
    name: 'trippy_set_group_sharing',
    description: 'Change who in the group has a plan. "private" is only for '
        'its trip, "visible" can be seen by the group, "shared" is one plan '
        'for those who take part. For a shared plan of others, a trip can '
        'only be added or removed itself. Making a shared plan private takes '
        'it from everybody else.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'tripId': {
          'type': 'string',
          'description': 'The trip the plan is in, or, for a plan of the '
              'coordinators, the trip that keeps it if it becomes private.',
        },
        'type': _type,
        'itemId': _text,
        'sharing': {
          'type': 'string',
          'enum': ['private', 'visible', 'shared'],
        },
        'participantTripIds': {
          'description': 'Who takes part from now on: a list of trip IDs, or '
              '"all".',
          'anyOf': [
            _tripIds,
            {
              'type': 'string',
              'enum': ['all'],
            },
          ],
        },
        'addTripIds': _tripIds,
        'removeTripIds': _tripIds,
        'owner': {
          'type': 'string',
          'description': 'Who changes the shared plan: "coordinators" or the '
              'ID of a trip in the group.',
        },
      },
      'required': ['tripId', 'type', 'itemId'],
    },
  ),
  McpTool(
    name: 'trippy_get_logistics',
    description: 'See the plans of all trips in a group together, for its '
        'coordinators. "missing" lists what each trip still needs, the most '
        'urgent first. "travel", "stays" and "days" show who flies, sleeps '
        'and does what. "countries" shows which passport, visa or other '
        'document each traveler has or misses in each country, and '
        '"documents" the same by kind with the files of bookings. The lists are texts to share, without booking codes. '
        'Nothing is known about trips in "notLoaded" and '
        '"onlySharedPlansKnown", or about the documents of those in '
        '"documentsNotKnown", so say so.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'groupId': _groupId,
        'view': {
          'type': 'string',
          'enum': [
            'missing', 'travel', 'stays', 'days', 'countries', 'documents', //
            'arrivals_list', 'rooms_list', 'days_list',
          ],
        },
        'tripIds': {
          ..._tripIds,
          'description': 'Only these trips.',
        },
        'from': _day,
        'to': _day,
        'offset': {
          'type': 'integer',
          'description': 'The "nextOffset" of the answer before.',
        },
      },
      'required': ['groupId'],
    },
  ),
  McpTool(
    name: 'trippy_set_journey_part',
    description: 'Correct how Logistics sorts travel. With "itemId" and '
        '"part", a flight or ride counts as getting there, travel in between '
        'or going home. With "way" and "notNeeded", a trip needs no travel '
        'there or home, such as for somebody who lives there.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'tripId': _tripId,
        'itemId': _text,
        'part': {
          'type': 'string',
          'enum': ['there', 'between', 'back'],
        },
        'way': {
          'type': 'string',
          'enum': ['there', 'back'],
        },
        'notNeeded': {'type': 'boolean'},
      },
      'required': ['tripId'],
    },
  ),
  McpTool(
    name: 'trippy_manage_access',
    description: 'Change who may do what. "remove_co_manager" and '
        '"end_coordination" happen at once, so ask the user first. The others '
        'give somebody access or delete something: they only return a link, '
        'and happen when the user confirms them in Trippy.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'action': {
          'type': 'string',
          'enum': [
            'remove_co_manager', 'end_coordination', 'appoint_co_manager', //
            'allow_coordination', 'make_traveler_owner', 'hand_over_group',
            'delete_group', 'delete_trip',
          ],
        },
        'groupId': _groupId,
        'tripId': _tripId,
        'travelerId': _text,
        'userId': {
          'type': 'string',
          'description': 'The co-manager to remove, or who gets the group.',
        },
      },
      'required': ['action'],
    },
  ),
];
