import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config/org_color.dart';

/// The app's own colors, beside the [ColorScheme]: neutral surfaces and
/// text in three strengths, with the brand color kept for what matters.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.text,
    required this.textSecondary,
    required this.textTertiary,
    required this.divider,
    required this.fill,
    required this.groupedBackground,
    required this.card,
    required this.chatBackground,
    required this.bubbleMine,
    required this.onBubbleMine,
    required this.bubbleOther,
    required this.onBubbleOther,
    required this.badge,
    required this.mention,
    required this.codeBackground,
    required this.nav,
    required this.onNav,
  });

  final Color text;
  final Color textSecondary;
  final Color textTertiary;
  final Color divider;

  /// Search fields, chips, placeholders.
  final Color fill;

  /// Behind grouped cards (the More tab).
  final Color groupedBackground;
  final Color card;

  final Color chatBackground;
  final Color bubbleMine;
  final Color onBubbleMine;
  final Color bubbleOther;
  final Color onBubbleOther;

  /// Unread counts.
  final Color badge;

  /// @-mentions in messages.
  final Color mention;
  final Color codeBackground;

  /// The main navigation (the tab bar, the rail): the organization's
  /// colour ([OrgColor]), so that organizations are easy to tell apart.
  final Color nav;
  final Color onNav;

  static AppColors of(BuildContext context) => Theme.of(context).extension<AppColors>()!;

  /// From the navigation in the organization's colour, through the lists
  /// in a light tint of it, to the conversation nearly white.
  static AppColors light(Color brand) => AppColors(
        text: const Color(0xFF191F28),
        textSecondary: const Color(0xFF6B7684),
        textTertiary: const Color(0xFF9EA6B1),
        divider: _tint(const Color(0xFFE8EAEE), brand, 0.06),
        fill: _tint(const Color(0xFFF1F3F5), brand, 0.05),
        groupedBackground: _tint(const Color(0xFFF4F5F7), brand, 0.05),
        card: Colors.white,
        chatBackground: _tint(const Color(0xFFFDFDFE), brand, 0.012),
        bubbleMine: brand,
        onBubbleMine: OrgColor.on(brand),
        bubbleOther: _tint(const Color(0xFFF0F2F5), brand, 0.05),
        onBubbleOther: const Color(0xFF191F28),
        badge: const Color(0xFFF04452),
        mention: brand,
        codeBackground: const Color(0xFFF2F4F6),
        nav: brand,
        onNav: OrgColor.on(brand),
      );

  /// From the navigation in a deep shade of the organization's colour,
  /// through the lists in a dark tint of it, to the conversation in a
  /// deeper charcoal (never black).
  static AppColors dark(Color brand) {
    final nav = _darken(brand, 0.22);
    return AppColors(
      text: const Color(0xFFECEEF1),
      textSecondary: const Color(0xFFA0A8B3),
      textTertiary: const Color(0xFF6F7883),
      divider: _tint(const Color(0xFF30343B), brand, 0.06),
      fill: _tint(const Color(0xFF2A2E34), brand, 0.06),
      groupedBackground: _tint(const Color(0xFF17191D), brand, 0.05),
      card: _tint(const Color(0xFF23272D), brand, 0.05),
      chatBackground: _tint(const Color(0xFF181A1E), brand, 0.03),
      bubbleMine: brand,
      onBubbleMine: OrgColor.on(brand),
      bubbleOther: const Color(0xFF2A2E35),
      onBubbleOther: const Color(0xFFECEEF1),
      badge: const Color(0xFFF25563),
      mention: _lighten(brand, 0.22),
      codeBackground: const Color(0xFF23272E),
      nav: nav,
      onNav: OrgColor.on(nav),
    );
  }

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      text: l(text, other.text),
      textSecondary: l(textSecondary, other.textSecondary),
      textTertiary: l(textTertiary, other.textTertiary),
      divider: l(divider, other.divider),
      fill: l(fill, other.fill),
      groupedBackground: l(groupedBackground, other.groupedBackground),
      card: l(card, other.card),
      chatBackground: l(chatBackground, other.chatBackground),
      bubbleMine: l(bubbleMine, other.bubbleMine),
      onBubbleMine: l(onBubbleMine, other.onBubbleMine),
      bubbleOther: l(bubbleOther, other.bubbleOther),
      onBubbleOther: l(onBubbleOther, other.onBubbleOther),
      badge: l(badge, other.badge),
      mention: l(mention, other.mention),
      codeBackground: l(codeBackground, other.codeBackground),
      nav: l(nav, other.nav),
      onNav: l(onNav, other.onNav),
    );
  }
}

Color _tint(Color base, Color brand, double amount) => Color.lerp(base, brand, amount)!;

Color _darken(Color color, double amount) => Color.lerp(color, Colors.black, amount)!;

Color _lighten(Color color, double amount) {
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
}

const fontFamily = 'Pretendard';

/// The color emoji font the Linux app brings (main.dart loads it).
const emojiFontFamily = 'Level4 Noto Color Emoji';

/// Where Pretendard has no glyph.  Windows' emoji font has no national
/// flags (a flag shows as two letters there): ahead of it, a font with only
/// the flags, Twemoji's.  On Linux the system's own choice is often a font
/// with black and white emoji, or one with only some of them (DejaVu
/// Sans): the app's color emoji font first.
final List<String>? fontFamilyFallback = switch (defaultTargetPlatform) {
  TargetPlatform.windows => const ['Twemoji Country Flags'],
  TargetPlatform.linux => const [emojiFontFamily],
  _ => null,
};

ThemeData buildTheme(Color brand, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors = dark ? AppColors.dark(brand) : AppColors.light(brand);
  final primary = dark ? _lighten(brand, 0.12) : brand;
  // The lists: between the navigation and the conversation.
  final background = dark
      ? _tint(const Color(0xFF202328), brand, 0.08)
      : _tint(Colors.white, brand, 0.035);
  final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: brightness).copyWith(
    primary: primary,
    onPrimary: OrgColor.on(primary),
    surface: background,
    onSurface: colors.text,
    onSurfaceVariant: colors.textSecondary,
    surfaceContainerLowest: background,
    surfaceContainerLow: colors.fill,
    surfaceContainer: colors.fill,
    surfaceContainerHigh: colors.fill,
    surfaceContainerHighest: colors.fill,
    outline: colors.textTertiary,
    outlineVariant: colors.divider,
    error: colors.badge,
  );

  TextStyle t(double size, FontWeight weight, {double height = 1.4, double spacing = -0.2}) =>
      TextStyle(
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
        fontSize: size,
        fontWeight: weight,
        height: height,
        letterSpacing: spacing,
        color: colors.text,
      );

  final overlay = (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
  );

  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    canvasColor: background,
    fontFamily: fontFamily,
    fontFamilyFallback: fontFamilyFallback,
    splashFactory: InkSparkle.splashFactory,
    extensions: [colors],
    textTheme: TextTheme(
      headlineSmall: t(24, FontWeight.w700, height: 1.3, spacing: -0.5),
      titleLarge: t(20, FontWeight.w700, height: 1.3, spacing: -0.4),
      titleMedium: t(16, FontWeight.w600),
      titleSmall: t(14, FontWeight.w600),
      bodyLarge: t(16, FontWeight.w400),
      bodyMedium: t(15, FontWeight.w400),
      bodySmall: t(13, FontWeight.w400).copyWith(color: colors.textSecondary),
      labelLarge: t(15, FontWeight.w600),
      labelMedium: t(13, FontWeight.w500),
      labelSmall: t(11, FontWeight.w500, spacing: 0),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: colors.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: overlay,
      titleSpacing: 20,
      titleTextStyle: t(18, FontWeight.w700, spacing: -0.4),
    ),
    dividerTheme: DividerThemeData(color: colors.divider, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      titleTextStyle: t(16, FontWeight.w500),
      subtitleTextStyle: t(13, FontWeight.w400).copyWith(color: colors.textSecondary),
      iconColor: colors.textSecondary,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        textStyle: t(15, FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        textStyle: t(15, FontWeight.w600),
        side: BorderSide(color: colors.divider),
        foregroundColor: colors.text,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: t(15, FontWeight.w600)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.fill,
      hintStyle: t(15, FontWeight.w400).copyWith(color: colors.textTertiary),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: primary, width: 1.5),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: t(18, FontWeight.w700),
      contentTextStyle: t(15, FontWeight.w400).copyWith(color: colors.textSecondary),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.card,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: colors.divider,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF2C3038) : const Color(0xFF2B2F36),
      contentTextStyle: t(14, FontWeight.w500).copyWith(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: primary, strokeWidth: 2.5),
  );
}
