import 'package:flutter/material.dart';

/// The colors of the Tide design for one brightness, read with
/// `context.tide`. The values are those of
/// `docs/design/ux-overhaul/tokens.css`, under the same names.
@immutable
class TideColors extends ThemeExtension<TideColors> {
  const TideColors({
    required this.background,
    required this.surface,
    required this.surfaceRaised,
    required this.ink,
    required this.inkMuted,
    required this.line,
    required this.lineStrong,
    required this.primary,
    required this.primaryPressed,
    required this.onPrimary,
    required this.primaryTint,
    required this.onPrimaryTint,
    required this.header,
    required this.onHeader,
    required this.onHeaderMuted,
    required this.headerWell,
    required this.headerSelected,
    required this.onHeaderSelected,
    required this.danger,
    required this.dangerPressed,
    required this.onDanger,
    required this.dangerTint,
    required this.onDangerTint,
    required this.successTint,
    required this.onSuccessTint,
    required this.warningTint,
    required this.onWarningTint,
    required this.now,
    required this.onNow,
    required this.message,
    required this.onMessage,
    required this.messageAction,
    required this.scrim,
    required this.flight,
    required this.onFlight,
    required this.stay,
    required this.onStay,
    required this.transport,
    required this.onTransport,
    required this.dining,
    required this.onDining,
    required this.attraction,
    required this.onAttraction,
    required this.entertainment,
    required this.onEntertainment,
    required this.other,
    required this.onOther,
    required this.onCity,
    required this.sceneSky,
    required this.sceneSun,
    required this.sceneFar,
    required this.sceneMid,
    required this.sceneNear,
    required this.sceneGround,
    required this.sceneWall,
    required this.sceneRoof,
    required this.sceneWindow,
    required this.sceneWarm,
    required this.cities,
  });

  final Color background;
  final Color surface;
  final Color surfaceRaised;
  final Color ink;
  final Color inkMuted;
  final Color line;
  final Color lineStrong;
  final Color primary;
  final Color primaryPressed;
  final Color onPrimary;
  final Color primaryTint;
  final Color onPrimaryTint;
  final Color header;
  final Color onHeader;
  final Color onHeaderMuted;
  final Color headerWell;
  final Color headerSelected;
  final Color onHeaderSelected;
  final Color danger;
  final Color dangerPressed;
  final Color onDanger;
  final Color dangerTint;
  final Color onDangerTint;
  final Color successTint;
  final Color onSuccessTint;
  final Color warningTint;
  final Color onWarningTint;
  final Color now;
  final Color onNow;
  final Color message;
  final Color onMessage;
  final Color messageAction;
  final Color scrim;
  final Color flight;
  final Color onFlight;
  final Color stay;
  final Color onStay;
  final Color transport;
  final Color onTransport;
  final Color dining;
  final Color onDining;
  final Color attraction;
  final Color onAttraction;
  final Color entertainment;
  final Color onEntertainment;
  final Color other;
  final Color onOther;
  final Color onCity;
  final Color sceneSky;
  final Color sceneSun;
  final Color sceneFar;
  final Color sceneMid;
  final Color sceneNear;
  final Color sceneGround;
  final Color sceneWall;
  final Color sceneRoof;
  final Color sceneWindow;
  final Color sceneWarm;

  /// Tones for cities, in the order in which a trip visits them.
  final List<CityTone> cities;

  static const light = TideColors(
    background: Color(0xFFF3F6F5),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFFFFFFF),
    ink: Color(0xFF0D2D38),
    inkMuted: Color(0xFF4B636B),
    line: Color(0xFFD6E0DF),
    lineStrong: Color(0xFF738A91),
    primary: Color(0xFF1B6074),
    primaryPressed: Color(0xFF134A5A),
    onPrimary: Color(0xFFFFFFFF),
    primaryTint: Color(0xFFD8E8EA),
    onPrimaryTint: Color(0xFF0D2D38),
    header: Color(0xFF0D2D38),
    onHeader: Color(0xFFFFFFFF),
    onHeaderMuted: Color(0xFFA9C6CC),
    headerWell: Color(0xFF27434D),
    headerSelected: Color(0xFFFFFFFF),
    onHeaderSelected: Color(0xFF0D2D38),
    danger: Color(0xFF8F4640),
    dangerPressed: Color(0xFF743631),
    onDanger: Color(0xFFFFFFFF),
    dangerTint: Color(0xFFF4E6E3),
    onDangerTint: Color(0xFF743631),
    successTint: Color(0xFFDCEFE2),
    onSuccessTint: Color(0xFF1C5C36),
    warningTint: Color(0xFFFBEDCB),
    onWarningTint: Color(0xFF6B4300),
    now: Color(0xFFB0531F),
    onNow: Color(0xFFFFFFFF),
    message: Color(0xFF0D2D38),
    onMessage: Color(0xFFFFFFFF),
    messageAction: Color(0xFF9AD3DC),
    scrim: Color(0x800D2D38),
    flight: Color(0xFFD9E6F1),
    onFlight: Color(0xFF23435C),
    stay: Color(0xFFE7E1F0),
    onStay: Color(0xFF473858),
    transport: Color(0xFFD5E9E6),
    onTransport: Color(0xFF0F4945),
    dining: Color(0xFFEFE1D6),
    onDining: Color(0xFF56381D),
    attraction: Color(0xFFDFE7D9),
    onAttraction: Color(0xFF344625),
    entertainment: Color(0xFFF1DFE1),
    onEntertainment: Color(0xFF5A3239),
    other: Color(0xFFE0E5E7),
    onOther: Color(0xFF374246),
    onCity: Color(0xFFFFFFFF),
    sceneSky: Color(0xFFA9D3D6),
    sceneSun: Color(0xFFFFF1C9),
    sceneFar: Color(0xFF7FB4BA),
    sceneMid: Color(0xFF4D8D98),
    sceneNear: Color(0xFF1B6074),
    sceneGround: Color(0xFF0D2D38),
    sceneWall: Color(0xFFFDF4E6),
    sceneRoof: Color(0xFFD9653B),
    sceneWindow: Color(0xFF1B6074),
    sceneWarm: Color(0xFFEFB366),
    cities: [
      CityTone(Color(0xFF6A496C), Color(0xFFEEE4EE)),
      CityTone(Color(0xFF396E58), Color(0xFFDEECE5)),
      CityTone(Color(0xFF9B5947), Color(0xFFF7E3DD)),
      CityTone(Color(0xFF1C596C), Color(0xFFDCEBF0)),
      CityTone(Color(0xFF886B3B), Color(0xFFEFE7DA)),
      CityTone(Color(0xFF536089), Color(0xFFE3E8F4)),
      CityTone(Color(0xFF6E3944), Color(0xFFF4E3E5)),
      CityTone(Color(0xFF596134), Color(0xFFE6EADD)),
    ],
  );

  static const dark = TideColors(
    background: Color(0xFF0A1B21),
    surface: Color(0xFF132B33),
    surfaceRaised: Color(0xFF1A3740),
    ink: Color(0xFFE6F0EF),
    inkMuted: Color(0xFFA0B8BC),
    line: Color(0xFF27454E),
    lineStrong: Color(0xFF6F8D95),
    primary: Color(0xFF7CC3CE),
    primaryPressed: Color(0xFFA5DAE2),
    onPrimary: Color(0xFF06222A),
    primaryTint: Color(0xFF1D414B),
    onPrimaryTint: Color(0xFFE6F0EF),
    header: Color(0xFF0F2F3A),
    onHeader: Color(0xFFFFFFFF),
    onHeaderMuted: Color(0xFFA9C6CC),
    headerWell: Color(0xFF23444F),
    headerSelected: Color(0xFF7CC3CE),
    onHeaderSelected: Color(0xFF06222A),
    danger: Color(0xFFDFAAA2),
    dangerPressed: Color(0xFFECC6C0),
    onDanger: Color(0xFF3A1714),
    dangerTint: Color(0xFF3B2725),
    onDangerTint: Color(0xFFECC6C0),
    successTint: Color(0xFF173D28),
    onSuccessTint: Color(0xFFA8E0BD),
    warningTint: Color(0xFF433109),
    onWarningTint: Color(0xFFF7D588),
    now: Color(0xFFF0A677),
    onNow: Color(0xFF361604),
    message: Color(0xFFE6F0EF),
    onMessage: Color(0xFF0D2D38),
    messageAction: Color(0xFF1B6074),
    scrim: Color(0x99000000),
    flight: Color(0xFF2C4356),
    onFlight: Color(0xFFD1E8FC),
    stay: Color(0xFF463A53),
    onStay: Color(0xFFEADFF8),
    transport: Color(0xFF224845),
    onTransport: Color(0xFFCBEDE9),
    dining: Color(0xFF513B28),
    onDining: Color(0xFFF7E0CD),
    attraction: Color(0xFF38452D),
    onAttraction: Color(0xFFDCEAD2),
    entertainment: Color(0xFF55363B),
    onEntertainment: Color(0xFFFBDBDF),
    other: Color(0xFF3A4245),
    onOther: Color(0xFFDEE6EA),
    onCity: Color(0xFFFFFFFF),
    sceneSky: Color(0xFF16404C),
    sceneSun: Color(0xFFF4E3B2),
    sceneFar: Color(0xFF215564),
    sceneMid: Color(0xFF1A4653),
    sceneNear: Color(0xFF123541),
    sceneGround: Color(0xFF07161B),
    sceneWall: Color(0xFFC9B8A0),
    sceneRoof: Color(0xFFA84A2A),
    sceneWindow: Color(0xFFFFD98A),
    sceneWarm: Color(0xFF8A6334),
    cities: [
      CityTone(Color(0xFF6C4D6E), Color(0xFF403140)),
      CityTone(Color(0xFF3C6D58), Color(0xFF253C32)),
      CityTone(Color(0xFF945746), Color(0xFF4B2E26)),
      CityTone(Color(0xFF275E6F), Color(0xFF223B43)),
      CityTone(Color(0xFF82663A), Color(0xFF413420)),
      CityTone(Color(0xFF536086), Color(0xFF303649)),
      CityTone(Color(0xFF73414A), Color(0xFF482F33)),
      CityTone(Color(0xFF5A6338), Color(0xFF353925)),
    ],
  );

  /// Themes are swapped, never changed in part.
  @override
  TideColors copyWith() => this;

  @override
  TideColors lerp(TideColors? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// A strong tone that carries [TideColors.onCity], and a light one that
/// carries [TideColors.ink].
@immutable
class CityTone {
  const CityTone(this.strong, this.tint);

  final Color strong;
  final Color tint;
}

/// The color of a place, resolved for a theme only when it is drawn.
enum PlacePalette {
  city1,
  city2,
  city3,
  city4,
  city5,
  city6,
  city7,
  city8,
  flight,
  neutral;

  static PlacePalette city(int index) => values[index % 8];

  /// Carries [TideColors.onCity], except [flight] in the dark theme, which
  /// carries [on].
  Color strong(TideColors c) => switch (this) {
        flight => c.onFlight,
        neutral => c.inkMuted,
        _ => c.cities[index].strong,
      };

  /// Text and icons on [strong].
  Color on(TideColors c) => switch (this) {
        flight || neutral => c.surface,
        _ => c.onCity,
      };

  /// Carries [TideColors.ink].
  Color tint(TideColors c) => switch (this) {
        flight => c.flight,
        neutral => c.surface,
        _ => c.cities[index].tint,
      };
}

extension TideContext on BuildContext {
  TideColors get tide {
    final theme = Theme.of(this);
    return theme.extension<TideColors>() ??
        (theme.brightness == Brightness.dark
            ? TideColors.dark
            : TideColors.light);
  }
}

/// Colors that stay the same in both themes.
abstract final class TideFixed {
  /// Photos are seen best on black.
  static const Color viewer = Color(0xFF000000);
  static const Color onViewer = Color(0xFFFFFFFF);

  /// Routes and directions that come from Google Maps, in its own blue
  static const Color route = Color(0xFF4285F4);
  static const Color onMapRoute = Color(0xFF1A73E8);
}

/// Text sizes. Nothing is smaller than [caption].
abstract final class TideSize {
  static const double display = 28;
  static const double title = 22;
  static const double heading = 18;
  static const double reading = 17;
  static const double subhead = 16;
  static const double body = 15;
  static const double label = 13;
  static const double caption = 12;
}

/// Text styles without a color, which comes from where they are used.
abstract final class TideText {
  static const display = TextStyle(
      fontSize: TideSize.display, height: 1.15, fontWeight: FontWeight.w700);
  static const title = TextStyle(
      fontSize: TideSize.title, height: 1.25, fontWeight: FontWeight.w700);
  static const heading = TextStyle(
      fontSize: TideSize.heading, height: 1.3, fontWeight: FontWeight.w700);
  static const subhead = TextStyle(
      fontSize: TideSize.subhead, height: 1.35, fontWeight: FontWeight.w600);
  static const body = TextStyle(
      fontSize: TideSize.body, height: 1.45, fontWeight: FontWeight.w400);
  static const bodyStrong = TextStyle(
      fontSize: TideSize.body, height: 1.45, fontWeight: FontWeight.w600);
  static const reading = TextStyle(
      fontSize: TideSize.reading, height: 1.6, fontWeight: FontWeight.w400);
  static const label = TextStyle(
      fontSize: TideSize.label, height: 1.35, fontWeight: FontWeight.w600);
  static const detail = TextStyle(
      fontSize: TideSize.label, height: 1.35, fontWeight: FontWeight.w400);
  static const caption = TextStyle(
      fontSize: TideSize.caption, height: 1.35, fontWeight: FontWeight.w500);
}

abstract final class TideRadius {
  static const double small = 8;
  static const double control = 12;
  static const double card = 16;
  static const double sheet = 24;
  static const double full = 999;
}

abstract final class TideSpace {
  static const double s1 = 4;
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s6 = 24;
  static const double s8 = 32;

  /// The least size of anything that can be tapped.
  static const double touch = 48;
}

abstract final class TideMotion {
  static const quick = Duration(milliseconds: 120);
  static const calm = Duration(milliseconds: 220);
  static const ease = Cubic(.2, 0, 0, 1);
}

/// Sign in with Apple must be black on light screens and white on dark ones,
/// whatever the theme, as Apple's guidelines ask.
({Color background, Color foreground}) appleButtonColors(Brightness b) =>
    b == Brightness.dark
        ? (background: const Color(0xFFFFFFFF), foreground: const Color(0xFF000000))
        : (background: const Color(0xFF000000), foreground: const Color(0xFFFFFFFF));
