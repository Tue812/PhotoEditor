import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;

import '../background_editor/background_settings.dart';
import 'portrait_regions.dart';

/// Uses the detected face as a seed and follows connected skin past the mesh,
/// so visible forehead and cheek pixels can be included before the soft edge.
void whitenFaceSkin(
    img.Image image, PortraitFace face, double strength, List<Region> protected,
    {PersonMask? subject}) {
  if (strength <= 0) return;

  final axes = face.axes;
  final faceBox = axes.localBounds(face.outline.points);
  final faceWidth = math.max(1.0, faceBox.width);
  final faceHeight = math.max(1.0, faceBox.height);
  final references = [
    for (final i in [151, 9, 50, 101, 205, 280, 330, 425, 6])
      for (final tone in [_sampleTone(image, face, protected, i)])
        if (tone != null) tone,
  ]..sort((a, b) => a.light.compareTo(b.light));
  final referenceLight =
      references.isEmpty ? null : references[references.length ~/ 2].light;

  final area =
      face.bounds.inflate(math.max(faceWidth * .10, faceHeight * .15) + 2);
  final left = area.left.floor().clamp(0, image.width - 1);
  final top = area.top.floor().clamp(0, image.height - 1);
  final right = area.right.ceil().clamp(0, image.width - 1);
  final bottom = area.bottom.ceil().clamp(0, image.height - 1);
  final width = right - left + 1, height = bottom - top + 1;
  final scale = math.max(1.0, math.max(width, height) / 400);
  final cols = (width / scale).ceil(), rows = (height / scale).ceil();
  final stepX = width / cols, stepY = height / rows;
  final count = cols * rows;
  final depth = Int16List(count)..fillRange(0, count, -1);
  final reach = Uint8List(count);
  final light = Uint8List(count);
  final queue = Int32List(count);
  var first = 0, last = 0;
  for (var y = 0; y < rows; y++) {
    for (var x = 0; x < cols; x++) {
      final index = y * cols + x;
      final point = Offset(left + (x + .5) * stepX, top + (y + .5) * stepY);
      final pixel = image.getPixel(point.dx.floor(), point.dy.floor());
      if (pixel.a == 0) continue;
      final tone = _SkinTone(pixel);
      light[index] = tone.light.round();
      if (face.outline.contains(point.dx, point.dy)) {
        depth[index] = 0;
        queue[last++] = index;
      } else if (references.any(tone.matches) &&
          (subject == null ||
              subject.sample(point.dx / image.width, point.dy / image.height) >
                  .45)) {
        final local = axes.toLocal(point);
        final fraction = (local.dy - faceBox.top) / faceHeight;
        final allowance = fraction < .23
            ? faceHeight * .145
            : fraction < .84
                ? faceWidth * .085
                : faceWidth * .025;
        reach[index] = (allowance / scale).ceil().clamp(1, 255);
      }
    }
  }

  void extend(int from, int to) {
    if (depth[to] >= 0 || reach[to] == 0) return;
    final next = depth[from] + 1;
    if (next > reach[to] ||
        (light[from] - light[to]).abs() > 22 + light[from] * .045) {
      return;
    }
    depth[to] = next;
    queue[last++] = to;
  }

  while (first < last) {
    final index = queue[first++];
    final x = index % cols, y = index ~/ cols;
    if (x > 0) extend(index, index - 1);
    if (x + 1 < cols) extend(index, index + 1);
    if (y > 0) extend(index, index - cols);
    if (y + 1 < rows) extend(index, index + cols);
  }

  final mask = img.Image(width: cols, height: rows, numChannels: 1);
  final feather = (faceWidth * .017 / scale).round().clamp(1, 7);
  for (final p in mask) {
    final i = p.y * cols + p.x;
    if (depth[i] == 0) {
      p.r = 255;
    } else if (depth[i] > 0) {
      p.r = (255 * unit((reach[i] - depth[i] + 1) / feather)).round();
    }
  }
  final softened = img.gaussianBlur(mask, radius: feather);
  for (var y = top; y <= bottom; y++) {
    for (var x = left; x <= right; x++) {
      final mx = ((x - left + .5) / stepX).clamp(0.0, cols - 1e-6);
      final my = ((y - top + .5) / stepY).clamp(0.0, rows - 1e-6);
      final cell = depth[my.floor() * cols + mx.floor()];
      if (cell < 0 || protected.any((r) => r.contains(x + .5, y + .5))) {
        continue;
      }
      final pixel = image.getPixel(x, y);
      if (pixel.a == 0) continue;
      final tone = _SkinTone(pixel);
      if (cell > 0 && !references.any(tone.matches)) continue;
      final alpha = softened
              .getPixelInterpolate(
                (mx - .5).clamp(0.0, cols - 1.0),
                (my - .5).clamp(0.0, rows - 1.0),
              )
              .r /
          255;
      final visible = referenceLight == null || referenceLight < 8
          ? 1.0
          : unit((tone.light / referenceLight - .36) / .23);
      final shadows = referenceLight == null
          ? 0.0
          : unit((referenceLight - tone.light) / 52) * 14;
      final lift =
          (32 * (1 - tone.light / 300) + shadows) * strength * alpha * visible;
      pixel
        ..r = (pixel.r + lift).round().clamp(0, 255)
        ..g = (pixel.g + lift).round().clamp(0, 255)
        ..b = (pixel.b + lift).round().clamp(0, 255);
    }
  }
}

_SkinTone? _sampleTone(
    img.Image image, PortraitFace face, List<Region> protected, int index) {
  final point = face.at(index);
  if (!face.outline.contains(point.dx, point.dy) ||
      protected.any((r) => r.contains(point.dx, point.dy))) {
    return null;
  }
  if (!(Offset.zero & Size(image.width.toDouble(), image.height.toDouble()))
      .contains(point)) {
    return null;
  }
  final pixel = image.getPixel(point.dx.floor(), point.dy.floor());
  return pixel.a == 0 ? null : _SkinTone(pixel);
}

class _SkinTone {
  _SkinTone(img.Pixel p)
      : light = luma(p.r, p.g, p.b),
        red = p.r - p.g,
        blue = p.g - p.b;
  final double light;
  final num red, blue;

  bool matches(_SkinTone reference) {
    final scale = light + 42;
    final otherScale = reference.light + 42;
    return light >= reference.light * .55 - 8 &&
        light <= reference.light * 1.37 + 24 &&
        (red / scale - reference.red / otherScale).abs() < .14 &&
        (blue / scale - reference.blue / otherScale).abs() < .15;
  }
}
