import 'trippy_mcp_models.dart';

const _text = {'type': 'string'};
const _day = {'type': 'string', 'description': 'YYYY-MM-DD'};
const _tripId = {'type': 'string', 'description': 'ID of the trip.'};
const _travelerId = {
  'type': 'string',
  'description': 'Whom it is for, from trippy_list_travel_documents. Needed if the '
      'trip has several travelers.',
};
const _alsoInTrips = {
  'type': 'boolean',
  'description': 'For a passport in the account: also in the coming trips '
      'that use it.',
};

/// The tools for passports, visas and other travel documents
const documentTools = [
  McpTool(
    name: 'trippy_list_travel_documents',
    description: 'See which passports, visas and other travel documents are '
        'there, until when, and what is missing in each country of a trip. '
        'Without "tripId", the passports in the account of the user. Numbers, '
        'birth dates and files are never returned: the user opens those in '
        'Trippy, under Docs.',
    inputSchema: {
      'type': 'object',
      'properties': {'tripId': _tripId},
    },
  ),
  McpTool(
    name: 'trippy_save_travel_document',
    description: 'Add a passport, visa, entry form, insurance or other travel '
        'document to a trip, or change one with its "documentId". Without '
        '"tripId", a passport goes to the account of the user, who can use it '
        'in all trips. Only use details the user gave you or a document '
        'shows. Don\'t repeat numbers or birth dates in your answer.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'documentId': {
          'type': 'string',
          'description': 'The document to change. Leave it out for a new one.',
        },
        'tripId': _tripId,
        'travelerId': _travelerId,
        'kind': {
          'type': 'string',
          'enum': ['passport', 'visa', 'entry_form', 'insurance', 'other'],
          'description': '"entry_form" is also for entry letters and '
              'electronic authorizations such as an ETA.',
        },
        'title': {
          'type': 'string',
          'description': 'Its name, such as "ETA". Not needed for a passport '
              'or visa.',
        },
        'countries': {
          'type': 'array',
          'items': _text,
          'description': 'Where it is needed, as names or two-letter codes. '
              'Left out, it is for the whole trip. A visa needs it if the '
              'trip has several countries.',
        },
        'validUntil': _day,
        'nationality': {
          'type': 'string',
          'description': 'Passports only: the country.',
        },
        'issuingCountry': _text,
        'issuedOn': _day,
        'fullName': _text,
        'number': _text,
        'birthDate': _day,
        'personName': {
          'type': 'string',
          'description': 'For a passport in the account that is not of the '
              'user, such as of a child: whose it is.',
        },
        'alsoInTrips': _alsoInTrips,
        'requestId': {
          'type': 'string',
          'description': 'A text of your choice, new for each request of the '
              'user. Send the same again when you repeat a request that '
              'failed, so nothing is added twice.',
        },
      },
    },
  ),
  McpTool(
    name: 'trippy_delete_travel_document',
    description: 'Delete a travel document with its file. This can\'t be '
        'undone, so ask the user first.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'documentId': _text,
        'alsoInTrips': _alsoInTrips,
      },
      'required': ['documentId'],
    },
  ),
  McpTool(
    name: 'trippy_use_passport',
    description: 'Use a passport from the account of the user in a trip, for '
        'some countries or the whole trip, or say for which countries a '
        'passport is that the trip has already. If others can then open it, '
        'the answer names them and has a link: nothing changes until the user '
        'confirms it in Trippy. Passports in the accounts of others are not '
        'available.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'documentId': {
          'type': 'string',
          'description': 'The passport, from trippy_list_travel_documents.',
        },
        'tripId': _tripId,
        'travelerId': _travelerId,
        'countries': {
          'type': 'array',
          'items': _text,
          'description': 'Where it is used. The whole trip if left out.',
        },
      },
      'required': ['documentId', 'tripId'],
    },
  ),
  McpTool(
    name: 'trippy_set_entry_rules',
    description: 'Set what a country asks for, which Trippy uses to say what '
        'is missing. Use "groupId" for everybody in a group the user '
        'coordinates, or "tripId" for one trip. Look it up at an official '
        'source, never from memory, and give the source. Trippy marks it as '
        'set by an assistant until somebody confirms it. null removes a value.',
    inputSchema: {
      'type': 'object',
      'properties': {
        'groupId': _text,
        'tripId': _tripId,
        'country': {
          'type': 'string',
          'description': 'Name or two-letter code of the country visited.',
        },
        'visaNeeded': {
          'type': 'object',
          'description': 'Whether a visa is needed, by nationality of the '
              'passport, such as {"US": true, "PT": false}.',
          'additionalProperties': {
            'type': ['boolean', 'null'],
          },
        },
        'travelers': {
          'type': 'array',
          'description': 'Exceptions for travelers of the trip, such as '
              'somebody with a residence permit.',
          'items': {
            'type': 'object',
            'properties': {
              'travelerId': _text,
              'visaNeeded': {
                'type': ['boolean', 'null'],
              },
            },
            'required': ['travelerId', 'visaNeeded'],
          },
        },
        'passportValidMonths': {
          'type': ['integer', 'null'],
          'description': 'How many months a passport must still be valid '
              'after leaving the country.',
        },
        'otherDocuments': {
          'type': ['array', 'null'],
          'items': _text,
          'description': 'All other documents that are needed, such as '
              '["Entry form", "Insurance"].',
        },
        'source': {
          'type': 'string',
          'description': 'Where this is from: the address of the page, or '
              'that the user said it.',
        },
      },
      'required': ['country', 'source'],
    },
  ),
];
