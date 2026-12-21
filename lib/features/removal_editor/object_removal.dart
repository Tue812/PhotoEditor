import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../background_editor/background_settings.dart';
import 'removal_selection.dart';

({img.Image image, PersonMask? mask}) removeObjects(
    img.Image image, PersonMask? mask, List<RemovalSelection> selections) {
  final legacy = selections.where((selection) => selection.patch == null);
  if (legacy.isNotEmpty) {
    final restored = _restoreLegacyRemovals(image, mask, legacy);
    image = restored.image;
    mask = restored.mask;
  }
  final patches = selections.where((selection) => selection.patch != null);
  if (patches.isEmpty) return (image: image, mask: mask);

  final channels = image.hasAlpha ? 4 : 3;
  if (image.hasPalette ||
      image.numChannels != channels ||
      image.format != img.Format.uint8) {
    image = image.convert(format: img.Format.uint8, numChannels: channels);
  }
  final (width: w, height: h) =
      removalMaskSize((width: image.width, height: image.height));
  final remaining = mask == null ? null : Float32List.fromList(mask.opacity);
  for (final selection in patches) {
    final patch = selection.patch!;
    final pixels = img.decodePng(patch.png);
    if (pixels == null) throw const FormatException('Invalid inpainting patch');
    final selected = rasterizeSelection(selection, w, h);
    final bounds = patch.bounds;
    final left = math.max(0, (bounds.left * image.width).floor());
    final top = math.max(0, (bounds.top * image.height).floor());
    final right = math.min(image.width, (bounds.right * image.width).ceil());
    final bottom =
        math.min(image.height, (bounds.bottom * image.height).ceil());
    for (var y = top; y < bottom; y++) {
      final v = (y + .5) / image.height;
      final row = (v * h).floor() * w;
      for (var x = left; x < right; x++) {
        final u = (x + .5) / image.width;
        if (selected[row + (u * w).floor()] < 128) continue;
        final color = pixels.getPixelInterpolate(
          (((u - bounds.left) / bounds.width) * pixels.width - .5)
              .clamp(0.0, pixels.width - 1.0),
          (((v - bounds.top) / bounds.height) * pixels.height - .5)
              .clamp(0.0, pixels.height - 1.0),
        );
        image.getPixel(x, y).setRgb(color.r, color.g, color.b);
      }
    }
    if (mask == null || remaining == null) continue;
    for (var y = 0; y < mask.height; y++) {
      final row = ((y + .5) * h / mask.height).floor() * w;
      for (var x = 0; x < mask.width; x++) {
        if (selected[row + ((x + .5) * w / mask.width).floor()] >= 128) {
          remaining[y * mask.width + x] = 0;
        }
      }
    }
  }
  return (
    image: image,
    mask: mask == null
        ? null
        : PersonMask.fromOpacity(remaining!, mask.width, mask.height),
  );
}

// Sessions opened before hot reload may still contain these selections.

({img.Image image, PersonMask? mask}) _restoreLegacyRemovals(img.Image image,
    PersonMask? personMask, Iterable<RemovalSelection> selections) {
  final scale = math.min(1.0, 720 / math.max(image.width, image.height));
  final w = math.max(1, (image.width * scale).round());
  final h = math.max(1, (image.height * scale).round());
  final count = w * h;
  final mask = Uint8List(count);
  for (final selection in selections) {
    final layer = rasterizeSelection(selection, w, h);
    for (var i = 0; i < count; i++) {
      if (layer[i] > 127) mask[i] = 1;
    }
  }

  var l = w, t = h, r = -1, b = -1;
  final holes = <int>[];
  for (var i = 0; i < count; i++) {
    if (mask[i] == 0) continue;
    holes.add(i);
    l = math.min(l, i % w);
    r = math.max(r, i % w);
    t = math.min(t, i ~/ w);
    b = math.max(b, i ~/ w);
  }
  if (holes.isEmpty || holes.length == count) {
    return (image: image, mask: personMask);
  }

  final channels = image.hasAlpha ? 4 : 3;
  if (image.hasPalette ||
      image.numChannels != channels ||
      image.format != img.Format.uint8) {
    image = image.convert(format: img.Format.uint8, numChannels: channels);
  }

  final small = scale == 1
      ? image
      : img.copyResize(image,
          width: w, height: h, interpolation: img.Interpolation.average);
  final original = small.getBytes(order: img.ChannelOrder.rgba);
  final filled = Float32List(original.length);
  for (var i = 0; i < original.length; i++) {
    filled[i] = original[i].toDouble();
  }
  _fillSelection(original, filled, mask, holes, w, h);
  final patch = img.Image(width: r - l + 1, height: b - t + 1, numChannels: 4);
  for (final p in patch) {
    final i = ((p.y + t) * w + p.x + l) * 4;
    p.setRgba(filled[i].round(), filled[i + 1].round(), filled[i + 2].round(),
        filled[i + 3].round());
  }

  final left = (l * image.width / w).floor(),
      top = (t * image.height / h).floor();
  final right = math.min(image.width, ((r + 1) * image.width / w).ceil());
  final bottom = math.min(image.height, ((b + 1) * image.height / h).ceil());
  for (var y = top; y < bottom; y++) {
    final my = (y + .5) * h / image.height;
    for (var x = left; x < right; x++) {
      final mx = (x + .5) * w / image.width;
      if (mask[my.floor() * w + mx.floor()] == 0) continue;
      // Interpolate within the fill without painting unselected pixels.
      image.setPixel(
          x,
          y,
          patch.getPixelInterpolate(
            (mx - l - .5).clamp(0.0, patch.width - 1.0),
            (my - t - .5).clamp(0.0, patch.height - 1.0),
            interpolation: img.Interpolation.linear,
          ));
    }
  }

  final subject = personMask;
  if (subject == null) return (image: image, mask: null);
  final remaining = Float32List.fromList(subject.opacity);
  for (var y = 0; y < subject.height; y++) {
    final row = ((y + .5) * h / subject.height).floor() * w;
    for (var x = 0; x < subject.width; x++) {
      if (mask[row + ((x + .5) * w / subject.width).floor()] != 0) {
        remaining[y * subject.width + x] = 0;
      }
    }
  }
  return (
    image: image,
    mask: PersonMask.fromOpacity(remaining, subject.width, subject.height)
  );
}

void _fillSelection(Uint8List source, Float32List filled, Uint8List mask,
    List<int> holes, int width, int height) {
  final count = mask.length;
  final accumulated = Float32List(count * 4);
  final total = Float32List(count);
  final previous = Int32List(count);
  final donor = Int32List(count)..fillRange(0, count, -1);
  final distance = Int32List(count)..fillRange(0, count, width + height);

  for (final (dx, dy) in [
    (1, 0),
    (-1, 0),
    (0, 1),
    (0, -1),
    (1, 1),
    (-1, 1),
    (1, -1),
    (-1, -1)
  ]) {
    for (var row = 0; row < height; row++) {
      final y = dy < 0 ? height - 1 - row : row;
      for (var col = 0; col < width; col++) {
        final x = dx < 0 ? width - 1 - col : col;
        final i = y * width + x;
        if (mask[i] == 0) {
          previous[i] = i;
          continue;
        }
        final sx = x - dx, sy = y - dy;
        final sample = sx < 0 || sx >= width || sy < 0 || sy >= height
            ? -1
            : previous[sy * width + sx];
        previous[i] = sample;
        if (sample < 0) continue;
        final gap =
            math.max((x - sample % width).abs(), (y - sample ~/ width).abs());
        final weight = (dx != 0 && dy != 0 ? .68 : 1) / (gap * gap);
        total[i] += weight;
        for (var c = 0; c < 4; c++) {
          accumulated[i * 4 + c] += source[sample * 4 + c] * weight;
        }
        if (gap < distance[i]) {
          distance[i] = gap;
          donor[i] = sample;
        }
      }
    }
  }

  // A winding mask can leave pixels without a straight line to the boundary.
  // Propagate bordering samples to those pixels before smoothing the fill.
  final queue = Int32List(holes.length);
  var head = 0, tail = 0;
  for (final i in holes) {
    if (total[i] == 0) continue;
    queue[tail++] = i;
    for (var c = 0; c < 4; c++) {
      filled[i * 4 + c] = accumulated[i * 4 + c] / total[i];
    }
  }
  void propagate(int from, int to) {
    if (mask[to] == 0 || donor[to] >= 0) return;
    donor[to] = donor[from];
    distance[to] = distance[from] + 1;
    for (var c = 0; c < 4; c++) {
      filled[to * 4 + c] = filled[from * 4 + c];
    }
    queue[tail++] = to;
  }

  while (head < tail) {
    final i = queue[head++], x = i % width;
    if (x > 0) propagate(i, i - 1);
    if (x + 1 < width) propagate(i, i + 1);
    if (i >= width) propagate(i, i - width);
    if (i + width < count) propagate(i, i + width);
  }

  for (var pass = 0; pass < 12; pass++) {
    for (var j = 0; j < holes.length; j++) {
      final i = holes[pass.isEven ? j : holes.length - 1 - j];
      final x = i % width;
      final left = (x > 0 ? i - 1 : i) * 4;
      final right = (x + 1 < width ? i + 1 : i) * 4;
      final up = (i >= width ? i - width : i) * 4;
      final down = (i + width < count ? i + width : i) * 4;
      for (var c = 0; c < 4; c++) {
        final mean = (filled[left + c] +
                filled[right + c] +
                filled[up + c] +
                filled[down + c]) *
            .25;
        filled[i * 4 + c] += (mean - filled[i * 4 + c]) * .55;
      }
    }
  }
  for (final i in holes) {
    final sample = donor[i];
    if (sample < 0 || distance[i] < 2) continue;
    final x = sample % width, y = sample ~/ width;
    final tx = (x + (i % 5) - 2).clamp(0, width - 1);
    final ty = (y + (i ~/ width % 5) - 2).clamp(0, height - 1);
    final texture = ty * width + tx;
    if (mask[texture] != 0) continue;
    final neighbors = [
      if (tx > 0 && mask[texture - 1] == 0) texture - 1,
      if (tx + 1 < width && mask[texture + 1] == 0) texture + 1,
      if (ty > 0 && mask[texture - width] == 0) texture - width,
      if (ty + 1 < height && mask[texture + width] == 0) texture + width,
    ];
    if (neighbors.length < 3) continue;
    for (var c = 0; c < 3; c++) {
      var mean = 0.0;
      for (final n in neighbors) {
        mean += source[n * 4 + c];
      }
      final detail = (source[texture * 4 + c] - mean / neighbors.length)
          .clamp(-24.0, 24.0);
      filled[i * 4 + c] = (filled[i * 4 + c] + detail * .40).clamp(0.0, 255.0);
    }
  }
}
