import 'package:material_ui/material_ui.dart';

/// Colours from the approved Zulhaco colour system (website app/tokens.css, Group world). Nothing outside it.
class Z {
  static const page = Color(0xFFFAFAFA);
  static const card = Color(0xFFFFFFFF);
  static const panel = Color(0xFFEFEFEF);
  static const fg = Color(0xFF1C1C1C);
  static const muted = Color(0xFF4F4F4F);
  static const line = Color(0xFFD9D9D9);
  static const primary = Color(0xFF1C1C1C);
  static const primaryHover = Color(0xFF383838);
  static const soft = Color(0xFFD9D9D9);
  static const tint = Color(0xFFF3F3F3);
  static const successFg = Color(0xFF0F6B3F);
  static const successBg = Color(0xFFE3F5EA);
  static const warningFg = Color(0xFF7A4A00);
  static const warningBg = Color(0xFFFFF3D6);
  static const warningSolid = Color(0xFFF2B84B);
  static const warningOn = Color(0xFF2B1A00);
  static const errorFg = Color(0xFF9B1C2B);
  static const errorBg = Color(0xFFFDE7EA);
  static const errorSolid = Color(0xFFC62F3E);
  static const infoFg = Color(0xFF0B5C85);
  static const infoBg = Color(0xFFE1F1F9);

  /// The Group blue: links, icons, figures and small highlights. Buttons stay charcoal ([primary]).
  static const mark = Color(0xFF3A6C8E);

  // Dark roles
  static const dPage = Color(0xFF141414);
  static const dCard = Color(0xFF1C1C1C);
  static const dPanel = Color(0xFF282828);
  static const dFg = Color(0xFFFAFAFA);
  static const dMuted = Color(0xFFB4B4B4);
  static const dLine = Color(0xFF3A3A3A);
  static const dPrimary = Color(0xFFFAFAFA);
  static const dMark = Color(0xFF7BA6C2);
}

/// Badge colours for a tone ("success", "warning", "danger", "info", or neutral).
(Color bg, Color fg) toneColors(String? tone, Brightness b) {
  final dark = b == Brightness.dark;
  switch (tone) {
    case 'success':
      return dark ? (const Color(0xFF0E2F21), const Color(0xFF6EE0A2)) : (Z.successBg, Z.successFg);
    case 'warning':
      return dark ? (const Color(0xFF3A2A07), const Color(0xFFF5C35C)) : (Z.warningBg, Z.warningFg);
    case 'danger':
      return dark ? (const Color(0xFF3B1218), const Color(0xFFFF8A96)) : (Z.errorBg, Z.errorFg);
    case 'primary':
      return dark ? (Z.dPanel, Z.dMark) : (Z.tint, Z.mark);
    case 'info':
      return dark ? (const Color(0xFF0B2B3D), const Color(0xFF6CC3EA)) : (Z.infoBg, Z.infoFg);
    default:
      return dark ? (Z.dPanel, Z.dMuted) : (Z.panel, Z.muted);
  }
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme(
    brightness: b,
    primary: dark ? Z.dPrimary : Z.primary,
    onPrimary: dark ? Z.fg : Z.page,
    secondary: dark ? Z.dMark : Z.mark,
    onSecondary: dark ? Z.fg : Colors.white,
    error: Z.errorSolid,
    onError: Colors.white,
    surface: dark ? Z.dCard : Z.card,
    onSurface: dark ? Z.dFg : Z.fg,
    onSurfaceVariant: dark ? Z.dMuted : Z.muted,
    outline: dark ? Z.dLine : Z.line,
    outlineVariant: dark ? Z.dLine : Z.line,
    surfaceContainerHighest: dark ? Z.dPanel : Z.panel,
    surfaceContainerLow: dark ? Z.dCard : Z.tint,
    surfaceContainer: dark ? Z.dPanel : Z.tint,
    secondaryContainer: dark ? Z.dPanel : Z.soft,
    onSecondaryContainer: dark ? Z.dFg : Z.fg,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: 'Inter');
  // Type scale chosen for the website (14px body, 12.5 secondary, 20 page titles, weights 400/500/600).
  final t = base.textTheme;
  return base.copyWith(
    scaffoldBackgroundColor: dark ? Z.dPage : Z.page,
    textTheme: t.copyWith(
      headlineSmall: t.headlineSmall?.copyWith(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4),
      titleLarge: t.titleLarge?.copyWith(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4),
      titleMedium: t.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
      titleSmall: t.titleSmall?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
      bodyLarge: t.bodyLarge?.copyWith(fontSize: 15),
      bodyMedium: t.bodyMedium?.copyWith(fontSize: 14),
      bodySmall: t.bodySmall?.copyWith(fontSize: 12.5),
      labelSmall: t.labelSmall?.copyWith(fontSize: 11.5, fontWeight: FontWeight.w500),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? Z.dPage : Z.page,
      foregroundColor: dark ? Z.dFg : Z.fg,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
          fontFamily: 'Inter', fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.4, color: dark ? Z.dFg : Z.fg),
    ),
    cardTheme: CardThemeData(
      color: dark ? Z.dCard : Z.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16), side: BorderSide(color: dark ? Z.dLine : Z.line)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? Z.dCard : Z.card,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: dark ? Z.dLine : Z.line)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? Z.dCard : Z.card,
      indicatorColor: dark ? Z.dPanel : Z.soft,
      labelTextStyle: WidgetStatePropertyAll(
          TextStyle(fontFamily: 'Inter', fontSize: 11.5, fontWeight: FontWeight.w500, color: dark ? Z.dFg : Z.fg)),
    ),
    dividerTheme: DividerThemeData(color: dark ? Z.dLine : Z.line, space: 1),
  );
}
