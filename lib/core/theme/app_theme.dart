import 'package:flutter/material.dart';
import 'tide.dart';

abstract final class AppTheme {
  static final ThemeData light = _theme(TideColors.light, Brightness.light);
  static final ThemeData dark = _theme(TideColors.dark, Brightness.dark);

  static ThemeData _theme(TideColors c, Brightness brightness) {
    OutlineInputBorder field(Color color, [double width = 1]) =>
        _FieldBorder(
          borderRadius: BorderRadius.circular(TideRadius.control),
          borderSide: BorderSide(color: color, width: width),
        );
    final control = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(TideRadius.control));
    const buttonSize = Size(TideSpace.touch, TideSpace.touch);
    const buttonPadding = EdgeInsets.symmetric(horizontal: 20, vertical: 8);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      extensions: [c],
      fontFamily: 'Figtree',
      fontFamilyFallback: const ['Roboto', 'Noto Sans', 'sans-serif'],
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: c.primary,
        onPrimary: c.onPrimary,
        primaryContainer: c.primaryTint,
        onPrimaryContainer: c.onPrimaryTint,
        secondary: c.primary,
        onSecondary: c.onPrimary,
        secondaryContainer: c.primaryTint,
        onSecondaryContainer: c.onPrimaryTint,
        tertiary: c.onTransport,
        onTertiary: c.onPrimary,
        error: c.danger,
        onError: c.onDanger,
        errorContainer: c.dangerTint,
        onErrorContainer: c.onDangerTint,
        surface: c.surface,
        onSurface: c.ink,
        onSurfaceVariant: c.inkMuted,
        surfaceContainerLowest: c.surface,
        surfaceContainerLow: c.surfaceRaised,
        surfaceContainer: c.surfaceRaised,
        surfaceContainerHigh: c.surfaceRaised,
        surfaceContainerHighest: c.background,
        outline: c.lineStrong,
        outlineVariant: c.line,
        inverseSurface: c.message,
        onInverseSurface: c.onMessage,
        inversePrimary: c.messageAction,
        scrim: c.scrim,
        surfaceTint: Colors.transparent,
      ),
      scaffoldBackgroundColor: c.background,
      canvasColor: c.surface,
      dividerColor: c.line,
      dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
      textTheme: const TextTheme(
        displaySmall: TideText.display,
        headlineSmall: TideText.title,
        titleLarge: TideText.title,
        titleMedium: TideText.subhead,
        titleSmall: TideText.bodyStrong,
        // What is typed in a field
        bodyLarge: TideText.subhead,
        bodyMedium: TideText.body,
        bodySmall: TideText.detail,
        labelLarge: TideText.bodyStrong,
        labelMedium: TideText.label,
        labelSmall: TideText.caption,
      ).apply(bodyColor: c.ink, displayColor: c.ink),
      iconTheme: IconThemeData(color: c.ink),
      appBarTheme: AppBarTheme(
        backgroundColor: c.header,
        foregroundColor: c.onHeader,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: c.onHeader),
        actionsIconTheme: IconThemeData(color: c.onHeader),
        titleTextStyle: TideText.heading
            .copyWith(color: c.onHeader, fontFamily: 'Figtree'),
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(TideRadius.card),
          side: BorderSide(color: c.line),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          disabledBackgroundColor: c.line,
          disabledForegroundColor: c.inkMuted,
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: control,
          textStyle: TideText.bodyStrong.copyWith(fontFamily: 'Figtree'),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primary,
          foregroundColor: c.onPrimary,
          disabledBackgroundColor: c.line,
          disabledForegroundColor: c.inkMuted,
          elevation: 0,
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: control,
          textStyle: TideText.bodyStrong.copyWith(fontFamily: 'Figtree'),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: c.primaryTint,
          foregroundColor: c.onPrimaryTint,
          disabledForegroundColor: c.inkMuted,
          side: BorderSide.none,
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: control,
          textStyle: TideText.bodyStrong.copyWith(fontFamily: 'Figtree'),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.primary,
          minimumSize: buttonSize,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          shape: control,
          textStyle: TideText.bodyStrong.copyWith(fontFamily: 'Figtree'),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((s) =>
              s.contains(WidgetState.selected) ? c.primary : c.primaryTint),
          foregroundColor: WidgetStateProperty.resolveWith((s) =>
              s.contains(WidgetState.selected)
                  ? c.onPrimary
                  : c.onPrimaryTint),
          side: const WidgetStatePropertyAll(BorderSide.none),
          textStyle: WidgetStatePropertyAll(
              TideText.label.copyWith(fontFamily: 'Figtree')),
          shape: WidgetStatePropertyAll(control),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.primary,
        foregroundColor: c.onPrimary,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TideRadius.card)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        // The label is always there, small, above the value
        floatingLabelBehavior: FloatingLabelBehavior.always,
        labelStyle: TextStyle(color: c.inkMuted),
        floatingLabelStyle: WidgetStateTextStyle.resolveWith((s) => TextStyle(
            // Shown at three quarters of its size
            fontSize: TideSize.label / .75,
            fontWeight: FontWeight.w500,
            color: s.contains(WidgetState.error)
                ? c.danger
                : s.contains(WidgetState.focused)
                    ? c.primary
                    : c.inkMuted)),
        hintStyle: TideText.body.copyWith(color: c.inkMuted),
        helperStyle: TideText.detail.copyWith(color: c.inkMuted),
        errorStyle: TideText.label.copyWith(color: c.danger),
        prefixIconColor: c.ink,
        suffixIconColor: c.ink,
        border: field(c.line),
        enabledBorder: field(c.line),
        disabledBorder: field(c.line),
        focusedBorder: field(c.primary, 2),
        errorBorder: field(c.danger, 2),
        focusedErrorBorder: field(c.danger, 2),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surface,
        selectedColor: c.primary,
        disabledColor: c.line,
        checkmarkColor: c.onPrimary,
        deleteIconColor: c.inkMuted,
        side: BorderSide(color: c.lineStrong),
        shape: const StadiumBorder(),
        labelStyle: WidgetStateTextStyle.resolveWith((s) => TideText.label
            .copyWith(
                fontFamily: 'Figtree',
                color: s.contains(WidgetState.selected)
                    ? c.onPrimary
                    : c.ink)),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: c.primary,
        unselectedLabelColor: c.inkMuted,
        indicatorColor: c.primary,
        dividerColor: c.line,
        indicatorSize: TabBarIndicatorSize.tab,
        labelStyle: TideText.bodyStrong.copyWith(fontFamily: 'Figtree'),
        unselectedLabelStyle:
            TideText.bodyStrong.copyWith(fontFamily: 'Figtree'),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? c.onPrimary : c.surface),
        trackColor: WidgetStateProperty.resolveWith((s) =>
            s.contains(WidgetState.selected) ? c.primary : c.lineStrong),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surfaceRaised,
        textStyle:
            TideText.body.copyWith(color: c.ink, fontFamily: 'Figtree'),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TideRadius.card)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surfaceRaised,
        barrierColor: c.scrim,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(TideRadius.sheet)),
        titleTextStyle:
            TideText.heading.copyWith(color: c.ink, fontFamily: 'Figtree'),
        contentTextStyle:
            TideText.body.copyWith(color: c.ink, fontFamily: 'Figtree'),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.background,
        modalBackgroundColor: c.background,
        modalBarrierColor: c.scrim,
        dragHandleColor: c.lineStrong,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
                top: Radius.circular(TideRadius.sheet))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.message,
        actionTextColor: c.messageAction,
        contentTextStyle:
            TideText.body.copyWith(color: c.onMessage, fontFamily: 'Figtree'),
        shape: control,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
            color: c.message,
            borderRadius: BorderRadius.circular(TideRadius.small)),
        textStyle: TideText.label
            .copyWith(color: c.onMessage, fontFamily: 'Figtree'),
      ),
      badgeTheme:
          BadgeThemeData(backgroundColor: c.primary, textColor: c.onPrimary),
      progressIndicatorTheme: ProgressIndicatorThemeData(
          color: c.primary, linearTrackColor: c.line),
      listTileTheme: ListTileThemeData(
        iconColor: c.inkMuted,
        titleTextStyle:
            TideText.subhead.copyWith(color: c.ink, fontFamily: 'Figtree'),
        subtitleTextStyle:
            TideText.detail.copyWith(color: c.inkMuted, fontFamily: 'Figtree'),
      ),
    );
  }
}

/// An outline that keeps the label inside instead of cutting into the line.
class _FieldBorder extends OutlineInputBorder {
  const _FieldBorder({super.borderSide, super.borderRadius});

  @override
  bool get isOutline => false;

  @override
  _FieldBorder copyWith(
          {BorderSide? borderSide,
          BorderRadius? borderRadius,
          double? gapPadding}) =>
      _FieldBorder(
          borderSide: borderSide ?? this.borderSide,
          borderRadius: borderRadius ?? this.borderRadius);

  @override
  _FieldBorder scale(double t) => _FieldBorder(
      borderSide: borderSide.scale(t), borderRadius: borderRadius * t);

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is _FieldBorder
      ? _FieldBorder(
          borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
          borderRadius: BorderRadius.lerp(a.borderRadius, borderRadius, t)!)
      : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b is _FieldBorder
      ? _FieldBorder(
          borderSide: BorderSide.lerp(borderSide, b.borderSide, t),
          borderRadius: BorderRadius.lerp(borderRadius, b.borderRadius, t)!)
      : super.lerpTo(b, t);

  /// Never with a gap for the label
  @override
  void paint(Canvas canvas, Rect rect,
          {double? gapStart,
          double gapExtent = 0.0,
          double gapPercentage = 0.0,
          TextDirection? textDirection}) =>
      super.paint(canvas, rect, textDirection: textDirection);
}
