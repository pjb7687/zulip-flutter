import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config/org_color.dart';
import '../store/session.dart';
import '../ui/theme.dart';
import 'widgets.dart';

/// The organization's colour, picked on a colour square and a hue bar,
/// from the starting colours, or typed. The whole app wears the colour
/// while it is being picked; cancelling puts the old one back.
///
/// It is the user's own, kept on this device with the account.
Future<void> pickOrgColor(BuildContext context, Session session, {required Color current}) async {
  try {
    final picked = await showDialog<Color>(
      context: context,
      builder: (context) => _OrgColorDialog(initial: current),
    );
    if (picked == null || picked == current || !context.mounted) return;
    await session.setColor(picked);
  } finally {
    OrgColor.preview.value = null;
  }
}

class _OrgColorDialog extends StatefulWidget {
  const _OrgColorDialog({required this.initial});

  final Color initial;

  @override
  State<_OrgColorDialog> createState() => _OrgColorDialogState();
}

class _OrgColorDialogState extends State<_OrgColorDialog> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);
  late final _hexField = TextEditingController(text: OrgColor.hex(widget.initial));
  Timer? _previewTimer;

  Color get _color => _hsv.toColor();

  @override
  void dispose() {
    _previewTimer?.cancel();
    _hexField.dispose();
    super.dispose();
  }

  void _set(HSVColor hsv, {bool fromField = false}) {
    setState(() => _hsv = hsv);
    if (!fromField) _hexField.text = OrgColor.hex(hsv.toColor());
    // The whole app follows, a few times a second at most while dragging.
    _previewTimer ??= Timer(const Duration(milliseconds: 60), () {
      _previewTimer = null;
      if (mounted) OrgColor.preview.value = _color;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(context.t('조직 색', 'Organization color')),
      content: SizedBox(
        width: 340,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              context.t('메뉴를 이 색으로 칠해 조직을 쉽게 구별합니다.',
                  'The menus wear this color, so that organizations are easy to tell apart.'),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            _SaturationValue(hsv: _hsv, onChanged: _set),
            const SizedBox(height: 14),
            _HueBar(hsv: _hsv, onChanged: _set),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final color in OrgColor.palette)
                _Swatch(
                  color: color,
                  selected: color.toARGB32() == _color.toARGB32(),
                  onTap: () => _set(HSVColor.fromColor(color)),
                ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: ShapeDecoration(
                  color: _color,
                  shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _hexField,
                  maxLength: 7,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[#0-9a-fA-F]'))],
                  decoration: const InputDecoration(counterText: '', isDense: true),
                  style: theme.textTheme.bodyLarge!.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  onChanged: (value) {
                    final color = OrgColor.parse(value);
                    if (color != null) _set(HSVColor.fromColor(color), fromField: true);
                  },
                ),
              ),
            ]),
            const SizedBox(height: 4),
            Text(
              context.t('색을 고르는 동안 앱 전체에 미리 보입니다.', 'The whole app shows the color while you pick it.'),
              style: theme.textTheme.bodySmall!.copyWith(color: colors.textTertiary),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.t('취소', 'Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_color),
          child: Text(context.t('저장', 'Save')),
        ),
      ],
    );
  }
}

/// Saturation across, brightness down, at the hue picked below.
class _SaturationValue extends StatelessWidget {
  const _SaturationValue({required this.hsv, required this.onChanged});

  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final size = Size(constraints.maxWidth, 170);
      void pick(Offset at) {
        final s = (at.dx / size.width).clamp(0.0, 1.0);
        final v = 1 - (at.dy / size.height).clamp(0.0, 1.0);
        onChanged(hsv.withSaturation(s).withValue(v));
      }

      final hue = HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor();
      return GestureDetector(
        onPanDown: (d) => pick(d.localPosition),
        onPanUpdate: (d) => pick(d.localPosition),
        child: SizedBox.fromSize(
          size: size,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: DecoratedBox(
                  decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.white, hue])),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0xFF000000)],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: hsv.saturation * size.width - 10,
              top: (1 - hsv.value) * size.height - 10,
              child: _Thumb(color: hsv.toColor()),
            ),
          ]),
        ),
      );
    });
  }
}

/// The hue, around the colour wheel from left to right.
class _HueBar extends StatelessWidget {
  const _HueBar({required this.hsv, required this.onChanged});

  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;

  static final _hues = [for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor()];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      void pick(Offset at) => onChanged(hsv.withHue((at.dx / width).clamp(0.0, 1.0) * 359.9));
      return GestureDetector(
        onPanDown: (d) => pick(d.localPosition),
        onPanUpdate: (d) => pick(d.localPosition),
        child: SizedBox(
          width: width,
          height: 24,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.centerLeft, children: [
            Container(
              height: 14,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(7),
                gradient: LinearGradient(colors: _hues),
              ),
            ),
            Positioned(
              left: hsv.hue / 360 * width - 10,
              child: _Thumb(color: HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor()),
            ),
          ]),
        ),
      );
    });
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 4)],
        ),
      );
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.selected, required this.onTap});

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: selected ? Border.all(color: AppColors.of(context).text, width: 2.5) : null,
            ),
            child: selected ? Icon(Icons.check_rounded, size: 16, color: OrgColor.on(color)) : null,
          ),
        ),
      );
}
