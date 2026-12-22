import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../ui/ui.dart';
import 'add_activity_sheet.dart';
import 'add_flight_sheet.dart';
import 'add_stay_sheet.dart';
import 'item_tabs.dart';

/// Opens an activity, or a new one that starts with what is given.
Future<void> openActivityEditor(
  BuildContext context, {
  Activity? activity,
  DateTime? date,
  String? title,
  ActivityCategory? category,
  TimeOfDay? start,
  TimeOfDay? end,
  String? mealType,
  ItemTab tab = ItemTab.details,
}) =>
    showEditor(
      context,
      (_) => AddActivitySheet(
        activityToEdit: activity,
        initialDate: date,
        initialTitle: title,
        initialCategory: category,
        initialStartTime: start,
        initialEndTime: end,
        initialMealType: mealType,
        initialTab: tab,
      ),
    );

Future<void> openStayEditor(BuildContext context,
        {Stay? stay,
        DateTime? checkIn,
        DateTime? checkOut,
        ItemTab tab = ItemTab.details}) =>
    showEditor(
      context,
      (_) => AddStaySheet(
        stayToEdit: stay,
        initialCheckInDate: checkIn,
        initialCheckOutDate: checkOut,
        initialTab: tab,
      ),
    );

Future<void> openFlightEditor(BuildContext context, {Flight? flight, ItemTab tab = ItemTab.details}) =>
    showEditor(
        context, (_) => AddFlightSheet(flightToEdit: flight, initialTab: tab));
