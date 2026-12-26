import 'package:flutter/material.dart';

import '../../../core/utils/date_formatters.dart';
import '../../../models/models.dart';
import '../../plans/plan_parts.dart';
import '../../ui/ui.dart';
import 'activity_card_widget.dart';

/// A flight in the column of the day it departs
class FlightDayCardWidget extends StatelessWidget {
  final Flight flight;
  final VoidCallback? onTap;

  const FlightDayCardWidget({super.key, required this.flight, this.onTap});

  @override
  Widget build(BuildContext context) => BoardCard(
        kind: PlanKind.flight,
        title: flightName(flight),
        detail: '${DateFormatters.time12.format(flight.departureTime)}, '
            '${flight.departureAirport} to ${flight.arrivalAirport}',
        documents: flight.documentCount,
        onTap: onTap,
      );
}
