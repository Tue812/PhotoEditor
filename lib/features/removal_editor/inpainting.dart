import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;

import 'removal_selection.dart';

const inpaintingSide = 512;
const _plane = inpaintingSide * inpaintingSide;

typedef InpaintingInput = ({Rect bounds, Float32List tensor});

InpaintingInput prepareInpainting(img.Image image, RemovalSelection selection) {
  final (width: w, height: h) =
      removalMaskSize((width: image.width, height: image.height));
  final mask = rasterizeSelection(selection, w, h);
  var left = w, top = h, right = 0, bottom = 0, covered = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (mask[y * w + x] < 128) continue;
      left = math.min(left, x);
      top = math.min(top, y);
      right = math.max(right, x + 1);
      bottom = math.max(bottom, y + 1);
      covered++;
    }
  }
  if (covered == 0 || covered == mask.length) {
    throw const FormatException('Inpainting needs a selection with context');
  }

  final l = left * image.width / w, t = top * image.height / h;
  final r = right * image.width / w, b = bottom * image.height / h;
  final side = math.max(
    math.min(inpaintingSide, math.min(image.width, image.height)).toDouble(),
    math.max(r - l, b - t) * 1.6,
  );
  // Shift the crop into the image when possible. Only pad dimensions shorter
  // than the crop so the network sees as much real context as possible.
  final x0 = ((l + r - side) / 2).clamp(
      math.min(0.0, image.width - side), math.max(0.0, image.width - side));
  final y0 = ((t + b - side) / 2).clamp(
      math.min(0.0, image.height - side), math.max(0.0, image.height - side));
  final bounds = Rect.fromLTWH(x0 / image.width, y0 / image.height,
      side / image.width, side / image.height);
  final tensor = Float32List(_plane * 4);
  for (var y = 0; y < inpaintingSide; y++) {
    final sy =
        _reflect(y0 + (y + .5) * side / inpaintingSide - .5, image.height);
    final my = ((sy + .5) * h / image.height).floor();
    for (var x = 0; x < inpaintingSide; x++) {
      final sx =
          _reflect(x0 + (x + .5) * side / inpaintingSide - .5, image.width);
      final mx = ((sx + .5) * w / image.width).floor();
      final i = y * inpaintingSide + x;
      if (mask[my * w + mx] >= 128) {
        tensor[3 * _plane + i] = 1;
      } else {
        final pixel = image.getPixelInterpolate(sx, sy);
        tensor[i] = pixel.rNormalized.toDouble();
        tensor[_plane + i] = pixel.gNormalized.toDouble();
        tensor[2 * _plane + i] = pixel.bNormalized.toDouble();
      }
    }
  }
  return (bounds: bounds, tensor: tensor);
}

RemovalPatch encodeInpainting(({Rect bounds, Float32List rgb}) result) {
  final rgb = result.rgb;
  if (rgb.length != _plane * 3) {
    throw const FormatException('Unexpected inpainting output size');
  }
  final patch = img.Image(width: inpaintingSide, height: inpaintingSide);
  for (final pixel in patch) {
    final i = pixel.y * inpaintingSide + pixel.x;
    pixel.setRgb(_channel(rgb[i]), _channel(rgb[_plane + i]),
        _channel(rgb[2 * _plane + i]));
  }
  return RemovalPatch(result.bounds, img.encodePng(patch, level: 1));
}

int _channel(double value) {
  if (!value.isFinite) throw const FormatException('Invalid model output');
  return (value.clamp(0.0, 1.0) * 255).round();
}

double _reflect(double coordinate, int size) {
  if (size == 1) return 0;
  final end = size - 1.0;
  final wrapped = coordinate % (2 * end);
  return wrapped <= end ? wrapped : 2 * end - wrapped;
}
