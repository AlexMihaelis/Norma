import 'package:material_ui/material_ui.dart';

/// Цвета «Нормы», перенесенные из веб-темы.
class NormaColors {
  static const violet = Color(0xFF6C5CE7);
  static const violetDark = Color(0xFF5B4BD6);
  static const violetSoft = Color(0xFFEFECFF);
  static const leaf = Color(0xFF7CC39A);
  static const leafDark = Color(0xFF4F9D76);
  static const protein = Color(0xFF7CC39A);
  static const fat = Color(0xFFEF8A7E);
  static const carbs = Color(0xFFF2C14E);
  static const water = Color(0xFF2563EB);
}

ThemeData buildNormaLightTheme() => _buildTheme(Brightness.light);

ThemeData buildNormaDarkTheme() => _buildTheme(Brightness.dark);

ThemeData _buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final surface = dark ? const Color(0xFF1F1C2B) : Colors.white;
  final soft = dark ? const Color(0xFF242138) : const Color(0xFFFBFAFF);
  final text = dark ? const Color(0xFFF3F1FB) : const Color(0xFF1B1B33);
  final muted = dark ? const Color(0xFFA6A1BF) : const Color(0xFF6B6B85);
  final border = dark ? const Color(0xFF322E49) : const Color(0xFFEDE9F9);
  final fieldBorder = dark ? const Color(0xFF383350) : const Color(0xFFE8E4F5);
  final primary = dark ? const Color(0xFF8B7CF0) : NormaColors.violet;

  final scheme =
      ColorScheme.fromSeed(
        seedColor: NormaColors.violet,
        brightness: brightness,
      ).copyWith(
        primary: primary,
        onPrimary: Colors.white,
        secondary: NormaColors.leafDark,
        surface: surface,
        onSurface: text,
        error: dark ? const Color(0xFFFF8A8A) : const Color(0xFFC53030),
        surfaceContainerHighest: soft,
      );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark
        ? const Color(0xFF15131F)
        : const Color(0xFFF6F5FC),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF15131F) : const Color(0xFFF6F5FC),
      foregroundColor: text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: text,
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
      ),
      iconTheme: IconThemeData(color: text),
    ),
    dividerColor: border,
    dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      hintStyle: TextStyle(color: muted, fontWeight: FontWeight.w400),
      labelStyle: TextStyle(color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: fieldBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: fieldBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: primary, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.error),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: primary),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: dark ? const Color(0xFF2B2741) : const Color(0xFF2B2B4A),
      contentTextStyle: const TextStyle(color: Colors.white),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

/// Мягкая карточка в стиле макета.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin,
    this.color,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = color ?? (dark ? const Color(0xFF1F1C2B) : Colors.white);
    final border = dark ? const Color(0xFF322E49) : const Color(0xFFEDE9F9);

    final card = Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.22 : 0.05),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );

    if (onTap == null) return card;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: card,
      ),
    );
  }
}

TextStyle mutedStyle(
  BuildContext context, {
  double size = 13,
  FontWeight? weight,
}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return TextStyle(
    color: dark ? const Color(0xFFA6A1BF) : const Color(0xFF6B6B85),
    fontSize: size,
    fontWeight: weight,
  );
}

TextStyle titleStyle(BuildContext context, {double size = 17}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return TextStyle(
    color: dark ? const Color(0xFFF3F1FB) : const Color(0xFF1B1B33),
    fontSize: size,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.2,
  );
}
