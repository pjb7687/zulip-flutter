import 'package:material_ui/material_ui.dart';

/// The colour a user chooses for an organization: the app paints its
/// navigation with it, so organizations are easy to tell apart.
abstract final class OrgColor {
  /// Colours to start from, clear ones white text reads on.
  static const palette = [
    Color(0xFF2563EB), // blue
    Color(0xFF4F46E5), // indigo
    Color(0xFF7C3AED), // violet
    Color(0xFFDB2777), // pink
    Color(0xFFDC2626), // red
    Color(0xFFEA580C), // orange
    Color(0xFFB45309), // amber
    Color(0xFF15803D), // green
    Color(0xFF0F766E), // teal
    Color(0xFF0284C7), // sky
  ];

  /// A colour being picked, shown on the whole app until it is saved or
  /// the picker closes.
  static final preview = ValueNotifier<Color?>(null);

  static final _hex = RegExp(r'^#?([0-9a-fA-F]{6})$');

  /// `#rrggbb` as a colour; null for anything else.
  static Color? parse(Object? value) {
    if (value is! String) return null;
    final match = _hex.firstMatch(value.trim());
    if (match == null) return null;
    return Color(0xFF000000 | int.parse(match.group(1)!, radix: 16));
  }

  /// A colour as `#rrggbb`.
  static String hex(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  /// Text and icons on [color]: white unless the colour is light.
  static Color on(Color color) =>
      color.computeLuminance() > 0.45 ? const Color(0xFF191F28) : Colors.white;
}
