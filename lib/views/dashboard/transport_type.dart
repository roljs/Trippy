import 'package:flutter/material.dart';

/// How a trip starts or finishes
enum TransportType {
  flight,
  train,
  car,
  bus,
  ferry,
  other;

  IconData get icon {
    switch (this) {
      case TransportType.flight:
        return Icons.flight_takeoff_rounded;
      case TransportType.train:
        return Icons.train_rounded;
      case TransportType.car:
        return Icons.directions_car_rounded;
      case TransportType.bus:
        return Icons.directions_bus_rounded;
      case TransportType.ferry:
        return Icons.directions_boat_rounded;
      case TransportType.other:
        return Icons.commute_rounded;
    }
  }

  String get displayName {
    switch (this) {
      case TransportType.flight:
        return 'Flight';
      case TransportType.train:
        return 'Train';
      case TransportType.car:
        return 'Car / Drive';
      case TransportType.bus:
        return 'Bus';
      case TransportType.ferry:
        return 'Ferry';
      case TransportType.other:
        return 'Transport';
    }
  }
}
