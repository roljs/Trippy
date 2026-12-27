import '../../models/models.dart';
import 'date_formatters.dart';

/// The name of a flight, such as "TAP 202"
String flightName(Flight flight) {
  final number = flight.flightNumber.trim();
  final airline = flight.airline.trim();
  if (number.isEmpty) return airline.isEmpty ? 'Flight' : airline;
  return RegExp(r'^\d+$').hasMatch(number) ? '$airline $number'.trim() : number;
}

String nightsText(int nights) => nights == 1 ? '1 night' : '$nights nights';

String activityTime(Activity activity) =>
    DateFormatters.timeRange(activity.startTime, activity.endTime);
