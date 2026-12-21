import 'dart:math' as math;
import 'dart:ui';

/// An orthonormal frame whose vertical axis follows the head's roll.
/// Construct with pixel coordinates so angles also work on non-square photos.
class FaceFrame {
  const FaceFrame(this.origin, this.cos, this.sin);

  factory FaceFrame.fromLandmarks(List<Offset> pixels) {
    final forehead = pixels[10], chin = pixels[152];
    final vertical = chin - forehead;
    final length = vertical.distance;
    if (length < 1e-6) return FaceFrame(forehead, 1, 0);
    return FaceFrame(
        (forehead + chin) / 2, vertical.dy / length, -vertical.dx / length);
  }

  final Offset origin;
  final double cos, sin;

  double get angle => math.atan2(sin, cos);

  Offset toLocal(Offset point) {
    final p = point - origin;
    return Offset(cos * p.dx + sin * p.dy, cos * p.dy - sin * p.dx);
  }

  Offset toImage(Offset point) => origin + direction(point);

  Offset direction(Offset local) =>
      Offset(cos * local.dx - sin * local.dy, sin * local.dx + cos * local.dy);

  Rect localBounds(Iterable<Offset> points) {
    final local = points.map(toLocal).toList(growable: false);
    return Rect.fromLTRB(
      local.map((p) => p.dx).reduce(math.min),
      local.map((p) => p.dy).reduce(math.min),
      local.map((p) => p.dx).reduce(math.max),
      local.map((p) => p.dy).reduce(math.max),
    );
  }
}
