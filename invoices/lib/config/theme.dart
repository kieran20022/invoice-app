import 'package:flutter/material.dart';

class AppTheme {
  // Light colours
  static const Color primary = Color(0xFF2563EB);
  static const Color primaryDark = Color(0xFF1D4ED8);
  static const Color secondary = Color(0xFF10B981);

  /// A touch cooler and darker than the cards, so white rows stand off the
  /// page without needing a shadow.
  static const Color background = Color(0xFFF3F5F9);
  static const Color surface = Colors.white;
  static const Color textPrimary = Color(0xFF111827);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color border = Color(0xFFE2E8F0);
  static const Color error = Color(0xFFDC2626);

  /// The quiet grey of fields and inactive pills on a white surface.
  static const Color fill = Color(0xFFF1F5F9);

  /// The payment methods keep one colour each wherever a state is shown: the
  /// swipe panel, the card badge, the preview badge and the stats screen.
  static const Color cash = Color(0xFF10B981);

  /// Violet rather than the app's blue: on the stats chart the pin line runs
  /// alongside the "Totaal" line, and two blues cannot be told apart.
  static const Color card = Color(0xFF8B5CF6);

  // Dark colours
  static const Color darkBackground = Color(0xFF0B1120);
  static const Color darkSurface = Color(0xFF172033);
  static const Color darkTextPrimary = Color(0xFFF1F5F9);
  static const Color darkTextSecondary = Color(0xFF94A3B8);
  static const Color darkBorder = Color(0xFF2A3650);
  static const Color darkFill = Color(0xFF1F2A40);

  /// How every popup menu (⋮ menus, the status pill, sort, ...) animates:
  /// quick to open, gone at once when closed. [PopupMenuThemeData] has no
  /// animation setting, so each `PopupMenuButton` and `showMenu` passes this
  /// as `popUpAnimationStyle` — a new menu must too.
  static const menuAnimation = AnimationStyle(
    duration: Duration(milliseconds: 120),
    reverseDuration: Duration.zero,
  );

  /// Corner radii, so screens agree with the theme.
  static const double radiusSm = 8;
  static const double radius = 12;
  static const double radiusLg = 16;

  // Context-aware helpers
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color bg(BuildContext context) =>
      isDark(context) ? darkBackground : background;

  static Color surf(BuildContext context) =>
      isDark(context) ? darkSurface : surface;

  static Color onSurface(BuildContext context) =>
      isDark(context) ? darkTextPrimary : textPrimary;

  static Color onSurfaceVariant(BuildContext context) =>
      isDark(context) ? darkTextSecondary : textSecondary;

  static Color borderOf(BuildContext context) =>
      isDark(context) ? darkBorder : border;

  /// Fields, inactive pills and the search box.
  static Color fillOf(BuildContext context) =>
      isDark(context) ? darkFill : fill;

  /// The soft tinted background behind a status or icon in [color].
  static Color tint(BuildContext context, Color color) =>
      color.withAlpha(isDark(context) ? 46 : 26);

  static ThemeData get lightTheme => _build(Brightness.light);

  static ThemeData get darkTheme => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final bgC = dark ? darkBackground : background;
    final surfC = dark ? darkSurface : surface;
    final text = dark ? darkTextPrimary : textPrimary;
    final textMuted = dark ? darkTextSecondary : textSecondary;
    final line = dark ? darkBorder : border;
    final fillC = dark ? darkFill : fill;

    final scheme =
        ColorScheme.fromSeed(
          seedColor: primary,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: Colors.white,
          surface: surfC,
          onSurface: text,
          onSurfaceVariant: textMuted,
          outline: line,
          outlineVariant: line,
          error: error,
          surfaceContainerLowest: surfC,
          surfaceContainerLow: surfC,
          surfaceContainer: surfC,
          surfaceContainerHigh: surfC,
          surfaceContainerHighest: fillC,
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
    );

    final textTheme = base.textTheme
        .apply(bodyColor: text, displayColor: text)
        .copyWith(
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: text,
            letterSpacing: -0.2,
          ),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: text,
          ),
          bodySmall: base.textTheme.bodySmall?.copyWith(color: textMuted),
          labelMedium: base.textTheme.labelMedium?.copyWith(color: textMuted),
          labelSmall: base.textTheme.labelSmall?.copyWith(color: textMuted),
        );

    final rounded = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    OutlineInputBorder outline(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: BorderSide(color: c, width: w),
    );

    return base.copyWith(
      scaffoldBackgroundColor: bgC,
      textTheme: textTheme,
      dividerColor: line,
      appBarTheme: AppBarTheme(
        backgroundColor: surfC,
        foregroundColor: text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleSpacing: 16,
        shape: Border(bottom: BorderSide(color: line)),
        titleTextStyle: TextStyle(
          color: text,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        color: surfC,
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 8),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg - 2),
          side: BorderSide(color: line),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        minVerticalPadding: 10,
        iconColor: textMuted,
        shape: rounded,
        titleTextStyle: TextStyle(
          color: text,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        subtitleTextStyle: TextStyle(color: textMuted, fontSize: 13),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfC,
        border: outline(line),
        enabledBorder: outline(line),
        focusedBorder: outline(primary, 2),
        errorBorder: outline(error),
        focusedErrorBorder: outline(error, 2),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        labelStyle: TextStyle(color: textMuted),
        hintStyle: TextStyle(color: textMuted),
        prefixIconColor: textMuted,
        suffixIconColor: textMuted,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(double.infinity, 52),
          shape: rounded,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 48),
          shape: rounded,
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(double.infinity, 52),
          side: BorderSide(color: line),
          shape: rounded,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(48, 44),
          shape: rounded,
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: text,
          minimumSize: const Size(44, 44),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        elevation: 3,
        highlightElevation: 4,
        extendedTextStyle: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: surfC,
          foregroundColor: textMuted,
          selectedBackgroundColor: primary.withAlpha(dark ? 60 : 30),
          selectedForegroundColor: dark ? Colors.white : primary,
          side: BorderSide(color: line),
          minimumSize: const Size(0, 44),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
          shape: rounded,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfC,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 68,
        indicatorColor: primary.withAlpha(dark ? 60 : 28),
        indicatorShape: const StadiumBorder(),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            size: 24,
            color: s.contains(WidgetState.selected)
                ? (dark ? Colors.white : primary)
                : textMuted,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: s.contains(WidgetState.selected)
                ? (dark ? Colors.white : primary)
                : textMuted,
          ),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surfC,
        selectedItemColor: primary,
        unselectedItemColor: textMuted,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: primary,
        unselectedLabelColor: textMuted,
        indicatorColor: primary,
        dividerColor: line,
        labelStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
      dividerTheme: DividerThemeData(color: line, space: 1, thickness: 1),
      chipTheme: ChipThemeData(
        backgroundColor: surfC,
        selectedColor: primary.withAlpha(dark ? 60 : 26),
        side: BorderSide(color: line),
        labelStyle: TextStyle(fontSize: 14, color: text),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        shape: const StadiumBorder(),
        showCheckmark: false,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surfC,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: line,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surfC,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        titleTextStyle: TextStyle(
          color: text,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surfC,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: line),
        ),
        textStyle: TextStyle(color: text, fontSize: 15),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: rounded,
        backgroundColor: dark ? const Color(0xFF26324A) : textPrimary,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        actionTextColor: const Color(0xFF93C5FD),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: textMuted,
        collapsedIconColor: textMuted,
        textColor: text,
        collapsedTextColor: text,
      ),
    );
  }
}
