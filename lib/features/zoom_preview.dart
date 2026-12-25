import 'package:flutter/material.dart';

/// Keeps pointer coordinates in the child's local space for editing tools.
class ZoomPreview extends StatefulWidget {
  const ZoomPreview(
      {super.key,
      required this.child,
      required this.drawing,
      required this.onGestureMode});
  final Widget child;
  final bool drawing;
  final ValueChanged<bool> onGestureMode;

  @override
  State<ZoomPreview> createState() => _ZoomPreviewState();
}

class _ZoomPreviewState extends State<ZoomPreview> {
  final pointers = <int, Offset>{};
  double scale = 1;
  Offset pan = Offset.zero;
  bool pinching = false;

  void down(PointerDownEvent event) {
    pointers[event.pointer] = event.localPosition;
    if (pointers.length == 1) {
      pinching = false;
      widget.onGestureMode(false);
    } else if (pointers.length == 2) {
      pinching = true;
      widget.onGestureMode(true);
    }
  }

  void end(PointerEvent event) => pointers.remove(event.pointer);

  Offset bounded(Offset offset, Size size, double zoom) {
    final limit = size.center(Offset.zero) * (zoom - 1);
    return Offset(offset.dx.clamp(-limit.dx, limit.dx),
        offset.dy.clamp(-limit.dy, limit.dy));
  }

  void move(PointerMoveEvent event, Size size) {
    final previous = pointers[event.pointer];
    if (previous == null) return;
    pointers[event.pointer] = event.localPosition;
    final offset = bounded(pan, size, scale);
    if (pointers.length == 1 && !pinching && !widget.drawing && scale > 1) {
      setState(() =>
          pan = bounded(offset + event.localPosition - previous, size, scale));
    } else if (pointers.length == 2) {
      final other =
          pointers.entries.firstWhere((p) => p.key != event.pointer).value;
      final distance = (previous - other).distance;
      if (distance < 1) return;
      final next = (scale * (event.localPosition - other).distance / distance)
          .clamp(1.0, 6.0);
      // The stationary finger anchors each incremental change in scale.
      final anchor = other - size.center(Offset.zero);
      setState(() {
        pan = bounded(anchor + (offset - anchor) * (next / scale), size, next);
        scale = next;
      });
    }
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, bounds) {
        final size = bounds.biggest;
        return ClipRect(
            child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: down,
          onPointerMove: (event) => move(event, size),
          onPointerUp: end,
          onPointerCancel: end,
          child: Transform.translate(
              offset: bounded(pan, size, scale),
              child: Transform.scale(scale: scale, child: widget.child)),
        ));
      });
}
