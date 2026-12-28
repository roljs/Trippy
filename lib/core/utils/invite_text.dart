import '../../models/models.dart';
import 'date_formatters.dart';

// Without Flutter, as the MCP server prepares the same invitations.

/// Where invite links lead. Must match the host in AndroidManifest.xml.
const appWebOrigin = 'https://trippy-prod-4524f.web.app';

String groupInviteLink(String inviteCode) =>
    '$appWebOrigin/join/${Uri.encodeComponent(inviteCode.toUpperCase())}';

/// Opens the confirmation of a change that an assistant prepared
String accessRequestLink(String token) => '$appWebOrigin/confirm/$token';

/// What a traveler gets, the link first
String travelerInviteText({
  required String traveler,
  required String coordinator,
  required Trip trip,
  required String code,
  String message = '',
}) =>
    [
      'Hi $traveler,',
      if (message.trim().isNotEmpty) message.trim(),
      '$coordinator planned a trip for you in Trippy: ${trip.title}, '
          '${DateFormatters.formatTripDateRange(trip.startDate, trip.endDate)}.',
      'See your trip: ${groupInviteLink(code)}',
      'Or open Trippy, choose Join with a code, and enter $code. It works '
          'once, for 30 days. Not expecting this? You can ignore it.',
    ].join('\n\n');

String coManagerInviteText(
        {required String coordinator,
        required String groupTitle,
        required String code}) =>
    '$coordinator asks you to help coordinate "$groupTitle" in Trippy: '
    '${groupInviteLink(code)}\n\n'
    'Or open Trippy, choose Join with a code, and enter $code. It works once, '
    'for 14 days.';
