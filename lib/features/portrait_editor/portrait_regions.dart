import 'dart:math' as math;
import 'dart:ui';

import 'package:image/image.dart' as img;

import '../face_editor/engines/face_frame.dart';
import '../face_editor/engines/face_reshape_engine.dart';

double unit(double value) => value.clamp(0.0, 1.0);

double falloff(double x, double y, Offset center, double rx, double ry) {
  final dx = (x - center.dx) / math.max(1, rx);
  final dy = (y - center.dy) / math.max(1, ry);
  final t = unit(1 - dx * dx - dy * dy);
  return t * t;
}

double luma(num r, num g, num b) => .2126 * r + .7152 * g + .0722 * b;

class PortraitFace {
  PortraitFace(this.landmarks, img.Image image)
      : width = image.width,
        height = image.height;

  final List<Offset> landmarks;
  final int width, height;

  Offset at(int index) =>
      Offset(landmarks[index].dx * width, landmarks[index].dy * height);

  Offset center(List<int> indices) =>
      indices.map(at).reduce((a, b) => a + b) / indices.length.toDouble();

  late final axes = FaceFrame.fromLandmarks([
    for (final p in landmarks) Offset(p.dx * width, p.dy * height),
  ]);
  late final Region outline = region(FaceReshapeEngine.faceOutline);
  late final Rect bounds = outline.bounds;
  double get w => math.max(1.0, bounds.width);
  double get h => math.max(1.0, bounds.height);

  Region region(List<int> indices) => Region(indices.map(at).toList());
}

class Region {
  Region(this.points);
  final List<Offset> points;
  late final bounds = Rect.fromLTRB(
    points.map((p) => p.dx).reduce(math.min),
    points.map((p) => p.dy).reduce(math.min),
    points.map((p) => p.dx).reduce(math.max),
    points.map((p) => p.dy).reduce(math.max),
  );

  bool contains(double x, double y) {
    if (x < bounds.left ||
        x >= bounds.right ||
        y < bounds.top ||
        y >= bounds.bottom) {
      return false;
    }
    var inside = false;
    var previous = points.last;
    for (final point in points) {
      if ((point.dy > y) != (previous.dy > y) &&
          x <
              (previous.dx - point.dx) *
                      (y - point.dy) /
                      (previous.dy - point.dy) +
                  point.dx) {
        inside = !inside;
      }
      previous = point;
    }
    return inside;
  }
}

double distanceToSegment(Offset point, Offset a, Offset b) {
  final delta = b - a;
  final lengthSquared = delta.distanceSquared;
  if (lengthSquared == 0) return (point - a).distance;
  final relative = point - a;
  return (relative -
          delta *
              unit((relative.dx * delta.dx + relative.dy * delta.dy) /
                  lengthSquared))
      .distance;
}
