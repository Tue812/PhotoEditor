import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;

import '../background_editor/background_settings.dart';

/// Points are normalized to the untransformed photo. Radius is a fraction
/// of its short edge, including when the segmentation mask is square.
class ShapeStroke {
  ShapeStroke(List<Offset> points, this.radius, this.shrink, this.aspect)
      : points = List.unmodifiable(points);
  final List<Offset> points;
  final double radius, aspect;
  final bool shrink;

  Iterable<_Warp> _steps() sync* {
    if (points.length < 2) return;
    final rx = radius / math.max(1.0, aspect);
    final ry = radius * math.min(1.0, aspect);
    double distance(Offset d) => Offset(d.dx / rx, d.dy / ry).distance;
    var start = points.first;
    if (shrink) {
      final amount = distance(points.last - start).clamp(0.0, 1.5) * .6;
      if (amount > 0) yield _Warp(start, rx, ry, Offset.zero, amount);
      return;
    }
    // Bound each displacement to keep the inverse map smooth on fast swipes.
    for (var i = 1; i < points.length; i++) {
      final delta = points[i] - start;
      final length = distance(delta);
      if (length < .22 && i < points.length - 1) continue;
      final count = (length / .32).ceil();
      if (count == 0) continue;
      final step = delta / count.toDouble();
      for (var j = 1; j <= count; j++) {
        yield _Warp(start + step * j.toDouble(), rx, ry, step, 0);
      }
      start = points[i];
    }
  }
}

class _Warp {
  const _Warp(this.center, this.rx, this.ry, this.delta, this.amount);
  final Offset center, delta;
  final double rx, ry, amount;

  Offset inverse(Offset point) {
    final x = point.dx - center.dx, y = point.dy - center.dy;
    final weight = 1 - x * x / (rx * rx) - y * y / (ry * ry);
    if (weight <= 0) return point;
    final fade = weight * weight;
    return Offset(point.dx + (x * amount - delta.dx) * fade,
        point.dy + (y * amount - delta.dy) * fade);
  }
}

// Compose inverse maps before sampling so repeated strokes don't blur details.
// Track a conservative source rectangle per tile while walking backwards.
void _visit(int width, int height, List<ShapeStroke> strokes,
    void Function(int, int, Offset) write) {
  final steps = strokes.expand((s) => s._steps()).toList().reversed;
  const tile = 48;
  for (var top = 0; top < height; top += tile) {
    for (var left = 0; left < width; left += tile) {
      final right = math.min(width, left + tile),
          bottom = math.min(height, top + tile);
      var area = Rect.fromLTRB(
          left / width, top / height, right / width, bottom / height);
      final local = <_Warp>[];
      for (final step in steps) {
        final bounds = Rect.fromCenter(
            center: step.center, width: 2 * step.rx, height: 2 * step.ry);
        if (!area.overlaps(bounds)) continue;
        local.add(step);
        area = area
            .expandToInclude(bounds.expandToInclude(bounds.shift(-step.delta)));
      }
      if (local.isEmpty) continue;
      for (var y = top; y < bottom; y++) {
        for (var x = left; x < right; x++) {
          final p = Offset((x + .5) / width, (y + .5) / height);
          var source = p;
          for (final step in local) {
            source = step.inverse(source);
          }
          if (source != p) write(x, y, source);
        }
      }
    }
  }
}

img.Image warpPhoto(img.Image image, List<ShapeStroke> strokes) {
  if (strokes.isEmpty) return image;
  final output = img.Image.from(image);
  _visit(image.width, image.height, strokes, (x, y, p) {
    output.setPixel(
        x,
        y,
        image.getPixelInterpolate(
            (p.dx * image.width - .5).clamp(0.0, image.width - 1.0),
            (p.dy * image.height - .5).clamp(0.0, image.height - 1.0),
            interpolation: img.Interpolation.linear));
  });
  return output;
}

PersonMask warpMask(PersonMask mask, List<ShapeStroke> strokes) {
  if (strokes.isEmpty) return mask;
  final opacity = Float32List.fromList(mask.opacity);
  _visit(mask.width, mask.height, strokes, (x, y, p) {
    opacity[y * mask.width + x] = mask.sample(p.dx, p.dy);
  });
  return PersonMask.fromOpacity(opacity, mask.width, mask.height);
}
