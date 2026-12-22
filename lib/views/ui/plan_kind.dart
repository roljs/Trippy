import 'package:flutter/material.dart';

import '../../core/theme/tide.dart';
import '../../models/models.dart';

/// What a plan is, with the color and icon it has on every screen.
enum PlanKind {
  flight(Icons.flight_rounded),
  stay(Icons.bed_outlined),
  transport(Icons.tram_outlined),
  dining(Icons.restaurant_rounded),
  attraction(Icons.account_balance_outlined),
  entertainment(Icons.music_note_outlined),
  other(Icons.place_outlined);

  final IconData icon;
  const PlanKind(this.icon);

  factory PlanKind.of(ActivityCategory category) => switch (category) {
        ActivityCategory.attraction => attraction,
        ActivityCategory.dining => dining,
        ActivityCategory.transport => transport,
        ActivityCategory.entertainment => entertainment,
        ActivityCategory.stay => stay,
        ActivityCategory.custom => other,
      };

  Color tint(TideColors c) => switch (this) {
        flight => c.flight,
        stay => c.stay,
        transport => c.transport,
        dining => c.dining,
        attraction => c.attraction,
        entertainment => c.entertainment,
        other => c.other,
      };

  /// Text and icons on [tint]
  Color on(TideColors c) => switch (this) {
        flight => c.onFlight,
        stay => c.onStay,
        transport => c.onTransport,
        dining => c.onDining,
        attraction => c.onAttraction,
        entertainment => c.onEntertainment,
        other => c.onOther,
      };
}

/// The icon of a plan on its color
class KindIcon extends StatelessWidget {
  final PlanKind kind;
  final IconData? icon;
  final double size;

  const KindIcon(this.kind, {super.key, this.icon, this.size = 42});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: kind.tint(context.tide),
          borderRadius: BorderRadius.circular(TideRadius.control),
        ),
        child: Icon(icon ?? kind.icon,
            size: size * .52, color: kind.on(context.tide)),
      );
}
