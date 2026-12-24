import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'adaptive.dart';

/// The app's scrolling: on a computer, every list also scrolls as a
/// browser's page does with the middle button ([MiddleClickScroll]).
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    final bar = super.buildScrollbar(context, child, details);
    final controller = details.controller;
    // The list's own scope sits inside [child], so its controller is how
    // the press finds the list (Scrollable.of here would find the list
    // around it, or none).
    return isDesktop && controller != null
        ? MiddleClickScroll(direction: details.direction, controller: controller, child: bar)
        : bar;
  }
}

/// A press of the middle button over the list it is in starts scrolling it:
/// the farther the mouse from where it was pressed, the faster, toward the
/// mouse. Held and moved, it stops when let go; clicked, at the next click
/// (which does nothing else), a scroll of the wheel or Esc.
class MiddleClickScroll extends StatefulWidget {
  const MiddleClickScroll({super.key, required this.direction, required this.controller, required this.child});

  final AxisDirection direction;
  final ScrollController controller;
  final Widget child;

  @override
  State<MiddleClickScroll> createState() => _MiddleClickScrollState();
}

class _MiddleClickScrollState extends State<MiddleClickScroll> with SingleTickerProviderStateMixin {
  /// The list scrolling now, if any: one at a time.
  static _MiddleClickScrollState? _active;

  /// The press a list took, so the lists around it leave it.
  static int? _claimed;

  /// Distance from where it was pressed within which it does not scroll.
  static const _rest = 12.0;

  late final Ticker _ticker = createTicker(_tick);
  OverlayEntry? _entry;
  Offset _anchor = Offset.zero;
  Offset _pointer = Offset.zero;
  bool _dragged = false;
  Duration _last = Duration.zero;

  bool get _vertical => axisDirectionToAxis(widget.direction) == Axis.vertical;

  /// The list's position: none while it has none, or when its controller
  /// is shared and so does not say which is this one.
  ScrollPosition? get _position {
    if (!mounted) return null;
    final positions = widget.controller.positions;
    return positions.length == 1 ? positions.single : null;
  }

  void _onDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.mouse || event.buttons != kMiddleMouseButton) return;
    if (_claimed == event.pointer || _active != null) return;
    final position = _position;
    if (position == null || !position.hasContentDimensions) return;
    if (position.maxScrollExtent <= position.minScrollExtent) return;
    _claimed = event.pointer;
    _start(event.position);
  }

  void _start(Offset at) {
    _active = this;
    _anchor = at;
    _pointer = at;
    _dragged = false;
    _last = Duration.zero;
    final overlay = Overlay.of(context, rootOverlay: true);
    final box = overlay.context.findRenderObject() as RenderBox?;
    final local = box?.globalToLocal(at) ?? at;
    _entry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: MouseRegion(
              cursor: SystemMouseCursors.allScroll,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerHover: (e) => _pointer = e.position,
                onPointerDown: (_) => _stop(),
                onPointerSignal: (_) => _stop(),
              ),
            ),
          ),
          Positioned(
            left: local.dx - 15,
            top: local.dy - 15,
            child: IgnorePointer(child: _Anchor(vertical: _vertical)),
          ),
        ],
      ),
    );
    overlay.insert(_entry!);
    HardwareKeyboard.instance.addHandler(_onKey);
    _ticker.start();
  }

  void _stop() {
    if (_active == this) _active = null;
    _ticker.stop();
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
    HardwareKeyboard.instance.removeHandler(_onKey);
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
      _stop();
      return true;
    }
    return false;
  }

  void _onMove(PointerMoveEvent event) {
    if (_active != this) return;
    _pointer = event.position;
    if ((_pointer - _anchor).distance > _rest) _dragged = true;
  }

  void _onUp(PointerUpEvent event) {
    // Held and moved: let go, it stops. Only clicked: it goes on.
    if (_active == this && _dragged) _stop();
  }

  void _tick(Duration elapsed) {
    final seconds = (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = elapsed;
    final position = _position;
    if (position == null) {
      _stop();
      return;
    }
    final offset = _pointer - _anchor;
    final along = _vertical ? offset.dy : offset.dx;
    if (along.abs() <= _rest) return;
    // Toward the mouse on screen, whichever way the list runs.
    final forward = switch (widget.direction) {
      AxisDirection.down || AxisDirection.right => 1.0,
      AxisDirection.up || AxisDirection.left => -1.0,
    };
    final speed = (along.abs() - _rest) * 7; // pixels a second
    final target = (position.pixels + forward * along.sign * speed * seconds).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target != position.pixels) position.jumpTo(target);
  }

  @override
  void dispose() {
    if (_entry != null) _stop();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: _onDown,
    onPointerMove: _onMove,
    onPointerUp: _onUp,
    child: widget.child,
  );
}

/// Where the middle button was pressed: a circle with arrows the ways the
/// list scrolls.
class _Anchor extends StatelessWidget {
  const _Anchor({required this.vertical});

  final bool vertical;

  @override
  Widget build(BuildContext context) => Container(
    width: 30,
    height: 30,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.92),
      shape: BoxShape.circle,
      border: Border.all(color: Colors.black45),
      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
    ),
    child: Icon(vertical ? Icons.unfold_more_rounded : Icons.code_rounded, size: 20, color: Colors.black87),
  );
}
