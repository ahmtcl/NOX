import 'package:flutter/material.dart';

abstract final class NoxColors {
  static const ink = Color(0xFF090A12);
  static const surface = Color(0xFF141625);
  static const elevatedSurface = Color(0xFF20233A);
  static const textPrimary = Color(0xFFF7F6FC);
  static const textSecondary = Color(0xFFB7B5C8);
  static const violet = Color(0xFF8D6BFF);
  static const cyan = Color(0xFF65E8E0);
  static const lavender = Color(0xFFC1B1FF);
  static const success = Color(0xFF66D6A1);
  static const warning = Color(0xFFF1C46A);
  static const danger = Color(0xFFFF6F91);
}

abstract final class NoxEditorialColors {
  static const background = Color(0xFFF4F8FF);
  static const backgroundSecondary = Color(0xFFE7F0FF);
  static const stripeLight = Color(0xFFEDF5FF);
  static const stripeBlue = Color(0xFFD5E6FB);
  static const navy = Color(0xFF111D4A);
  static const navySoft = Color(0xFF24345F);
  static const primaryBlue = Color(0xFF397BFF);
  static const primaryBlueLight = Color(0xFF82B5FF);
  static const surface = Colors.white;
  static const textSecondary = Color(0xFF65749A);
  static const border = Color(0x99D5E6FB);
}

abstract final class NoxSpacing {
  static const page = 24.0;
  static const section = 20.0;
  static const field = 14.0;
}

abstract final class NoxRadius {
  static const field = BorderRadius.all(Radius.circular(20));
  static const surface = BorderRadius.all(Radius.circular(24));
  static const card = 26.0;
}

abstract final class NoxGradients {
  static const atmosphere = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [NoxColors.ink, Color(0xFF11142A), NoxColors.ink],
  );
  static const accent = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [NoxColors.violet, NoxColors.cyan],
  );
  static const glow = RadialGradient(
    colors: [Color(0x668D6BFF), Color(0x0065E8E0)],
  );
}

/// The one palette every screen uses: a night ground with loud slabs on it.
abstract final class NoxPalette {
  static const ground = Color(0xFF170B12);
  static const card = Color(0xFF2A1A23);
  static const raised = Color(0xFF3A2731);
  static const line = Color(0xFF543C49);
  static const text = Colors.white;
  static const muted = Color(0xFFC9B8C2);
  static const tomato = Color(0xFFFF5130);
  static const lilac = Color(0xFFCDB9FF);
  static const forest = Color(0xFF0F3D2E);
  static const lime = Color(0xFFD9F26B);
  static const cobalt = Color(0xFF2436FF);
  static const pink = Color(0xFFFFB3D1);
  static const danger = Color(0xFFFF8F78);
}

/// One colour set: a slab, the text on it and the colour of the last line.
class NoxTone {
  const NoxTone(this.slab, this.ink, this.punch);
  final Color slab, ink, punch;

  static const tomato =
      NoxTone(NoxPalette.tomato, NoxPalette.ground, Colors.white);
  static const lilac =
      NoxTone(NoxPalette.lilac, Color(0xFF24104F), Color(0xFF5A1EE6));
  static const forest =
      NoxTone(NoxPalette.forest, NoxPalette.lime, NoxPalette.pink);
  static const cobalt =
      NoxTone(NoxPalette.cobalt, Colors.white, NoxPalette.lime);
  static const pink =
      NoxTone(NoxPalette.pink, Color(0xFF4A0A2A), Color(0xFFC4123A));
  static const lime =
      NoxTone(NoxPalette.lime, NoxPalette.ground, NoxPalette.cobalt);
  static const all = [tomato, lilac, forest, cobalt, pink, lime];

  /// The member's own side of a chat; it must differ from the other person's.
  NoxTone get mine => this == lilac
      ? const NoxTone(Colors.white, NoxPalette.ground, NoxPalette.tomato)
      : lilac;
}

/// Archivo is one variable font: weight and width are chosen here.
abstract final class NoxType {
  static const family = 'Archivo';

  static TextStyle style(int weight,
          {double width = 100, double? size, double? height, Color? color}) =>
      TextStyle(
          fontFamily: family,
          fontWeight: FontWeight.values[weight ~/ 100 - 1],
          fontVariations: [
            FontVariation('wght', weight.toDouble()),
            FontVariation('wdth', width),
          ],
          fontSize: size,
          height: height,
          color: color,
          letterSpacing: weight == 900 && size != null ? size * -.02 : null);

  static TextStyle display(double size, {double width = 88, Color? color}) =>
      style(900, width: width, size: size, height: 1.02, color: color);
}

/// An outline whose label stays inside the filled field instead of cutting it.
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
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is _FieldBorder
      ? _FieldBorder(
          borderSide: BorderSide.lerp(a.borderSide, borderSide, t),
          borderRadius: BorderRadius.lerp(a.borderRadius, borderRadius, t)!)
      : super.lerpFrom(a, t);

  @override
  void paint(Canvas canvas, Rect rect,
          {double? gapStart,
          double gapExtent = 0,
          double gapPercentage = 0,
          TextDirection? textDirection}) =>
      super.paint(canvas, rect, textDirection: textDirection);
}

abstract final class NoxTheme {
  static final ThemeData dark = _build();

  static ThemeData _build() {
    const text = NoxPalette.text;
    final base = ThemeData(brightness: Brightness.dark, useMaterial3: true);
    final body = base.textTheme
        .apply(bodyColor: text, displayColor: text, fontFamily: NoxType.family);
    TextStyle? as(TextStyle? style, int weight, {double width = 100}) =>
        style?.merge(NoxType.style(weight, width: width));
    TextStyle? head(TextStyle? style, double size, {double width = 88}) =>
        style?.merge(NoxType.display(size, width: width));
    final button = NoxType.style(800, width: 112, size: 17, height: 1.2);
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NoxRadius.card));
    OutlineInputBorder border(Color color, [double width = 1.4]) =>
        _FieldBorder(
            borderRadius: NoxRadius.field,
            borderSide: BorderSide(color: color, width: width));
    return base.copyWith(
      scaffoldBackgroundColor: NoxPalette.ground,
      visualDensity: VisualDensity.standard,
      colorScheme: ColorScheme.fromSeed(
              seedColor: NoxPalette.tomato, brightness: Brightness.dark)
          .copyWith(
        primary: text,
        onPrimary: NoxPalette.ground,
        secondary: NoxPalette.lilac,
        onSecondary: NoxPalette.ground,
        secondaryContainer: NoxPalette.lilac,
        onSecondaryContainer: NoxPalette.ground,
        surface: NoxPalette.ground,
        onSurface: text,
        onSurfaceVariant: NoxPalette.muted,
        outline: NoxPalette.muted,
        outlineVariant: NoxPalette.line,
        surfaceContainerHighest: NoxPalette.raised,
        error: NoxPalette.danger,
        onError: NoxPalette.ground,
      ),
      textTheme: body.copyWith(
        headlineLarge: head(body.headlineLarge, 44),
        headlineMedium: head(body.headlineMedium, 36),
        headlineSmall: head(body.headlineSmall, 29),
        titleLarge: as(body.titleLarge, 800, width: 112)
            ?.copyWith(fontSize: 20, height: 1.2),
        titleMedium: as(body.titleMedium, 700)?.copyWith(fontSize: 17),
        titleSmall: as(body.titleSmall, 700)?.copyWith(fontSize: 15),
        bodyLarge: as(body.bodyLarge, 500),
        bodyMedium: as(body.bodyMedium, 500)?.copyWith(fontSize: 15),
        bodySmall: as(body.bodySmall, 500),
        labelLarge: as(body.labelLarge, 700),
        labelMedium: as(body.labelMedium, 600),
        labelSmall: as(body.labelSmall, 600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: NoxPalette.ground,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle:
            NoxType.style(800, width: 112, size: 21, height: 1.2, color: text),
      ),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
        backgroundColor: text,
        foregroundColor: NoxPalette.ground,
        disabledBackgroundColor: NoxPalette.raised,
        disabledForegroundColor: NoxPalette.muted,
        minimumSize: const Size(0, 58),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        textStyle: button,
      )),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
        foregroundColor: text,
        backgroundColor: NoxPalette.raised,
        disabledForegroundColor: NoxPalette.muted,
        minimumSize: const Size(0, 58),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        side: BorderSide.none,
        textStyle: NoxType.style(700, size: 16, height: 1.2),
      )),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              foregroundColor: text,
              disabledForegroundColor: NoxPalette.muted,
              textStyle: NoxType.style(700, size: 15, height: 1.2),
              minimumSize: const Size(48, 48))),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: NoxPalette.card,
        labelStyle: const TextStyle(color: NoxPalette.muted),
        hintStyle: const TextStyle(color: NoxPalette.muted),
        prefixIconColor: NoxPalette.muted,
        suffixIconColor: NoxPalette.muted,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        border: border(Colors.transparent),
        enabledBorder: border(Colors.transparent),
        disabledBorder: border(Colors.transparent),
        focusedBorder: border(NoxPalette.lilac, 2),
        errorBorder: border(NoxPalette.danger),
        focusedErrorBorder: border(NoxPalette.danger, 2),
      ),
      cardTheme: CardThemeData(
          color: NoxPalette.card,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: shape),
      chipTheme: ChipThemeData(
          backgroundColor: NoxPalette.raised,
          disabledColor: NoxPalette.raised,
          selectedColor: NoxPalette.lilac,
          checkmarkColor: NoxPalette.ground,
          deleteIconColor: text,
          labelStyle: NoxType.style(600, size: 15, color: text),
          secondaryLabelStyle:
              NoxType.style(600, size: 15, color: NoxPalette.ground),
          side: BorderSide.none,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          shape: const StadiumBorder()),
      dialogTheme: DialogThemeData(
          backgroundColor: NoxPalette.card,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: NoxType.display(26, color: text),
          shape: shape),
      bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: NoxPalette.card,
          surfaceTintColor: Colors.transparent,
          showDragHandle: false,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(34)))),
      iconTheme: const IconThemeData(color: text),
      listTileTheme: const ListTileThemeData(iconColor: text, textColor: text),
      dividerTheme: const DividerThemeData(
          color: NoxPalette.raised, space: 1, thickness: 1),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: NoxPalette.lime, linearTrackColor: NoxPalette.raised),
      snackBarTheme: SnackBarThemeData(
          backgroundColor: text,
          contentTextStyle:
              NoxType.style(600, size: 15, color: NoxPalette.ground),
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    );
  }

  /// The same theme on a coloured slab: text and buttons take the slab's ink.
  static ThemeData on(NoxTone tone) {
    final text =
        dark.textTheme.apply(bodyColor: tone.ink, displayColor: tone.ink);
    ButtonStyle? tint(ButtonStyle? style, Color back, Color front) =>
        style?.copyWith(
            backgroundColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.disabled)
                    ? back.withValues(alpha: back.a * .45)
                    : back),
            foregroundColor: WidgetStatePropertyAll(front));
    return dark.copyWith(
        colorScheme: dark.colorScheme.copyWith(
            primary: tone.ink,
            onPrimary: tone.slab,
            surface: tone.slab,
            onSurface: tone.ink,
            onSurfaceVariant: tone.ink),
        textTheme: text,
        iconTheme: IconThemeData(color: tone.ink),
        progressIndicatorTheme: ProgressIndicatorThemeData(
            color: tone.ink, linearTrackColor: tone.ink.withValues(alpha: .2)),
        iconButtonTheme: IconButtonThemeData(
            style: IconButton.styleFrom(foregroundColor: tone.ink)),
        filledButtonTheme: FilledButtonThemeData(
            style: tint(dark.filledButtonTheme.style, tone.ink, tone.slab)),
        textButtonTheme: TextButtonThemeData(
            style: tint(
                dark.textButtonTheme.style, Colors.transparent, tone.ink)));
  }
}
