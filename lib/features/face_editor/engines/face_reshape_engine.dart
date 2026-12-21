import 'dart:math' as math;
import 'dart:ui';

import 'package:image/image.dart' as img;

import 'face_frame.dart';

/// Local, inverse-mapped face warp. Landmarks and parameters are normalized to
/// the source image, so the same engine can render small previews and exports.
class FaceReshapeEngine {
  static const faceOutline = [
    10,
    338,
    297,
    332,
    284,
    251,
    389,
    356,
    454,
    323,
    361,
    288,
    397,
    365,
    379,
    378,
    400,
    377,
    152,
    148,
    176,
    149,
    150,
    136,
    172,
    58,
    132,
    93,
    234,
    127,
    162,
    21,
    54,
    103,
    67,
    109,
  ];
  static const leftEye = [33, 160, 158, 133, 153, 144, 145, 163];
  static const rightEye = [362, 385, 387, 263, 373, 380, 374, 390];
  static const lips = [
    61,
    146,
    91,
    181,
    84,
    17,
    314,
    405,
    321,
    375,
    291,
    409,
    270,
    269,
    267,
    0,
    37,
    39,
    40,
    185,
  ];
  static const brows = [70, 63, 105, 66, 107, 336, 296, 334, 293, 300];

  static img.Image apply({
    required img.Image source,
    required List<List<Offset>> faces,
    required Map<String, double> values,
  }) {
    if (faces.isEmpty || values.isEmpty) return source;
    const supported = {
      'Khuôn mặt|Thon thả',
      'Khuôn mặt|Mặt nhỏ',
      'Khuôn mặt|Độ rộng',
      'Khuôn mặt|V-line',
      'Khuôn mặt|Cằm',
      'Khuôn mặt|Cằm dài',
      'Khuôn mặt|Cằm ngắn',
      'Mắt|Kích cỡ',
      'Mắt|To mắt',
      'Mắt|Độ rộng',
      'Mắt|Độ cao',
      'Mắt|Khoảng cách',
      'Mũi|Thu nhỏ',
      'Mũi|Độ rộng',
      'Mũi|Kích cỡ',
      'Mũi|Chiều dài',
      'Mũi|Sống mũi',
      'Môi|Đầy đặn',
      'Môi|Độ dày',
      'Môi|Độ rộng',
      'Môi|Kích cỡ',
      'Mắt|Nâng đuôi',
      'Lông mày|Độ cao',
      'Lông mày|Kích cỡ',
      'Lông mày|Độ cong',
      'Tỷ lệ|Phần trên khuôn mặt',
      'Tỷ lệ|Vương miện',
      'Tỷ lệ|Phần giữa khuôn mặt',
      'Tỷ lệ|Phần dưới khuôn mặt',
      'Tỷ lệ|Khoảng cách hai mắt',
      'face.jaw',
      'face.jawAngle',
      'face.chinWidth',
      'face.cheeks',
      'face.cheekLift',
      'face.foreheadHeight',
      'face.foreheadWidth',
      'face.browGap',
      'face.noseWings',
      'face.philtrum',
      'face.balance',
      'face.eyeBags',
    };
    if (!values.entries.any(
        (entry) => supported.contains(entry.key) && entry.value.abs() > .001)) {
      return source;
    }
    final original = img.Image.from(source);
    final output = source;
    for (final face in faces) {
      if (face.length <= 454) continue;
      final pixels = [
        for (final p in face) Offset(p.dx * source.width, p.dy * source.height),
      ];
      final frame = FaceFrame.fromLandmarks(pixels);
      final outline = faceOutline.map((index) => pixels[index]);
      final localBounds = frame.localBounds(outline);
      final fw = math.max(1.0, localBounds.width);
      final fh = math.max(1.0, localBounds.height);
      final localArea = localBounds.inflate(math.max(fw * .32, fh * .28));
      final area = const FaceFrame(Offset.zero, 1, 0).localBounds([
        for (final corner in [
          localArea.topLeft,
          localArea.topRight,
          localArea.bottomLeft,
          localArea.bottomRight
        ])
          frame.toImage(corner),
      ]);
      final left = area.left.floor().clamp(0, source.width - 1);
      final top = area.top.floor().clamp(0, source.height - 1);
      final right = area.right.ceil().clamp(0, source.width - 1);
      final bottom = area.bottom.ceil().clamp(0, source.height - 1);

      Offset center(List<int> indices) =>
          frame.toLocal(indices.map((i) => pixels[i]).reduce((a, b) => a + b) /
              indices.length.toDouble());

      final faceCenter = center([10, 152]);
      final chin = center([152, 176, 148]);
      final eyes = [center(leftEye), center(rightEye)];
      final eyeWidths = [
        (pixels[33] - pixels[133]).distance,
        (pixels[362] - pixels[263]).distance
      ];
      final nose = center([1, 2, 4, 5, 6]);
      final mouth = center(lips);
      final brow = center(brows);
      final forehead = center([10, 151, 9, 107, 336]);
      final jaws = [
        center([172, 136]),
        center([397, 365])
      ];
      final cheeks = [
        center([50, 118, 205]),
        center([280, 347, 425])
      ];
      final eyebrows = [
        center(brows.take(5).toList()),
        center(brows.skip(5).toList())
      ];
      final noseWings = [
        center([98, 97]),
        center([327, 326])
      ];
      final philtrum = center([2, 0, 37, 267]);
      for (var py = top; py <= bottom; py++) {
        for (var px = left; px <= right; px++) {
          final p = frame.toLocal(Offset(px.toDouble(), py.toDouble()));
          if (!localArea.contains(p)) continue;
          final x = p.dx, y = p.dy;
          const faceAlpha = 1.0;
          var sx = x, sy = y;

          final slim = _value(values, 'Khuôn mặt|Thon thả');
          final small = _value(values, 'Khuôn mặt|Mặt nhỏ');
          final vee = _value(values, 'Khuôn mặt|V-line');
          final width = _value(values, 'Khuôn mặt|Độ rộng');
          _radial(
              x,
              y,
              faceCenter,
              fw * .78,
              fh * .74,
              (slim + small - width) * .42,
              small * .35,
              (v) => sx += v,
              (v) => sy += v);
          _radial(x, y, chin - Offset(0, fh * .16), fw * .66, fh * .33,
              vee * .65, 0, (v) => sx += v, (v) => sy += v);
          _radial(
              x,
              y,
              chin,
              fw * .25,
              fh * .19,
              -_value(values, 'face.chinWidth') * .55,
              0,
              (v) => sx += v,
              (v) => sy += v);
          _radial(
              x,
              y,
              forehead,
              fw * .56,
              fh * .24,
              -_value(values, 'face.foreheadWidth') * .48,
              -_value(values, 'face.foreheadHeight') * .48,
              (v) => sx += v,
              (v) => sy += v);
          _radial(
              x,
              y,
              philtrum,
              fw * .14,
              fh * .17,
              0,
              -_value(values, 'face.philtrum') * .55,
              (v) => sx += v,
              (v) => sy += v);

          for (var i = 0; i < 2; i++) {
            final sign = i == 0 ? -1.0 : 1.0;
            final jaw = _value(values, 'face.jaw');
            final angle = _value(values, 'face.jawAngle');
            final cheek = _value(values, 'face.cheeks');
            sx += sign *
                fw *
                (jaw * .07 + angle * .028) *
                _weight(x, y, jaws[i], fw * .30, fh * .23);
            sy +=
                angle * fh * .055 * _weight(x, y, jaws[i], fw * .29, fh * .23);
            final cheekWeight = _weight(x, y, cheeks[i], fw * .29, fh * .25);
            sx += sign * fw * cheek * .065 * cheekWeight;
            sy += _value(values, 'face.cheekLift') * fh * .075 * cheekWeight;
            sx -= sign *
                _value(values, 'face.browGap') *
                fw *
                .055 *
                _weight(x, y, eyebrows[i], fw * .23, fh * .105);
            sx += sign *
                _value(values, 'face.noseWings') *
                fw *
                .05 *
                _weight(x, y, noseWings[i], fw * .16, fh * .115);
            final balance = _value(values, 'face.balance');
            sy += (eyes[i].dy - eyes[1 - i].dy) *
                balance *
                .28 *
                _weight(x, y, eyes[i], fw * .22, fh * .15);
          }
          final balance = _value(values, 'face.balance');
          sx += (mouth.dx - faceCenter.dx) *
              balance *
              .45 *
              _weight(x, y, mouth, fw * .26, fh * .18);
          sx += (nose.dx - faceCenter.dx) *
              balance *
              .36 *
              _weight(x, y, nose, fw * .24, fh * .21);

          final chinValue = _value(values, 'Khuôn mặt|Cằm dài') -
              _value(values, 'Khuôn mặt|Cằm ngắn');
          _radial(x, y, chin, fw * .23, fh * .19, 0,
              -chinValue * .22 * faceAlpha, (v) => sx += v, (v) => sy += v);
          _radial(
              x,
              y,
              chin,
              fw * .23,
              fh * .19,
              0,
              -_value(values, 'Khuôn mặt|Cằm') * .18 * faceAlpha,
              (v) => sx += v,
              (v) => sy += v);

          final upper = _value(values, 'Tỷ lệ|Phần trên khuôn mặt') +
              _value(values, 'Tỷ lệ|Vương miện');
          _radial(x, y, forehead, fw * .34, fh * .22, 0,
              -upper * .12 * faceAlpha, (v) => sx += v, (v) => sy += v);
          _radial(
              x,
              y,
              nose,
              fw * .35,
              fh * .19,
              0,
              -_value(values, 'Tỷ lệ|Phần giữa khuôn mặt') * .10 * faceAlpha,
              (v) => sx += v,
              (v) => sy += v);
          _radial(
              x,
              y,
              chin,
              fw * .35,
              fh * .22,
              0,
              -_value(values, 'Tỷ lệ|Phần dưới khuôn mặt') * .12 * faceAlpha,
              (v) => sx += v,
              (v) => sy += v);

          for (var i = 0; i < eyes.length; i++) {
            final rx = (eyeWidths[i] * .92).clamp(fw * .064, fw * .24);
            final ry = (rx * .68).clamp(fh * .042, fh * .115);
            final size =
                (_value(values, 'Mắt|Kích cỡ') + _value(values, 'Mắt|To mắt'))
                    .clamp(-1.0, 1.0);
            final wide = _value(values, 'Mắt|Độ rộng').clamp(-1.0, 1.0);
            final tall = _value(values, 'Mắt|Độ cao').clamp(-1.0, 1.0);
            final distance = (_value(values, 'Mắt|Khoảng cách') +
                    _value(values, 'Tỷ lệ|Khoảng cách hai mắt'))
                .clamp(-1.0, 1.0);
            final sign = i == 0 ? 1.0 : -1.0;
            _radial(
                x,
                y,
                eyes[i],
                rx,
                ry,
                -(size + wide) * .38 * faceAlpha,
                -(size + tall) * .38 * faceAlpha,
                (v) => sx += v,
                (v) => sy += v);
            if (distance != 0) {
              final nx = (x - eyes[i].dx) / (rx);
              final ny = (y - eyes[i].dy) / ry;
              final d = nx * nx + ny * ny;
              if (d < 1) {
                sx +=
                    sign * distance * fw * .035 * (1 - d) * (1 - d) * faceAlpha;
              }
            }
            sy += _value(values, 'face.eyeBags') *
                fh *
                .028 *
                _weight(
                    x, y, eyes[i] + Offset(0, fh * .068), fw * .17, fh * .075);
            final tailLift = _value(values, 'Mắt|Nâng đuôi');
            if (tailLift != 0) {
              final nx = (x - eyes[i].dx) / (rx);
              final ny = (y - eyes[i].dy) / ry;
              final d = nx * nx + ny * ny;
              final outer = (i == 0 ? -nx : nx).clamp(0.0, 1.0);
              if (d < 1) {
                sy += tailLift *
                    fh *
                    .025 *
                    outer *
                    (1 - d) *
                    (1 - d) *
                    faceAlpha;
              }
            }
          }

          final noseNarrow =
              (_value(values, 'Mũi|Thu nhỏ') + _value(values, 'Mũi|Độ rộng'))
                  .clamp(-1.0, 1.0);
          final noseSize = _value(values, 'Mũi|Kích cỡ');
          _radial(
              x,
              y,
              nose,
              fw * .20,
              fh * .25,
              (noseNarrow + noseSize) * .32 * faceAlpha,
              (noseSize +
                      _value(values, 'Mũi|Chiều dài') +
                      _value(values, 'Mũi|Sống mũi')) *
                  .24 *
                  faceAlpha,
              (v) => sx += v,
              (v) => sy += v);

          final lipSize =
              (_value(values, 'Môi|Đầy đặn') + _value(values, 'Môi|Độ dày'))
                  .clamp(-1.0, 1.0);
          _radial(
              x,
              y,
              mouth,
              fw * .25,
              fh * .12,
              -(_value(values, 'Môi|Độ rộng') + _value(values, 'Môi|Kích cỡ')) *
                  .38 *
                  faceAlpha,
              -lipSize * .34 * faceAlpha,
              (v) => sx += v,
              (v) => sy += v);

          final browLift = _value(values, 'Lông mày|Độ cao');
          final browShape = _value(values, 'Lông mày|Kích cỡ') +
              _value(values, 'Lông mày|Độ cong');
          _radial(x, y, brow, fw * .35, fh * .12, 0,
              -browShape * .12 * faceAlpha, (v) => sx += v, (v) => sy += v);
          if (browLift != 0) {
            final nx = (x - brow.dx) / (fw * .35);
            final ny = (y - brow.dy) / (fh * .12);
            final d = nx * nx + ny * ny;
            if (d < 1) {
              sy += browLift * fh * .018 * (1 - d) * (1 - d) * faceAlpha;
            }
          }

          // The displacement is bounded, then fades smoothly to zero outside
          // its radial influence. The nearby background moves continuously
          // with the jaw instead of exposing a clipped face-mask edge.
          final shiftX = (sx - x).clamp(-fw * .09, fw * .09);
          final shiftY = (sy - y).clamp(-fh * .09, fh * .09);
          if (shiftX == 0 && shiftY == 0) continue;
          final mapped = frame.toImage(Offset(x + shiftX, y + shiftY));
          final sampled = _bilinear(original, mapped.dx, mapped.dy);
          output.setPixelRgba(px, py, sampled.$1, sampled.$2, sampled.$3,
              original.getPixel(px, py).a);
        }
      }
    }
    return output;
  }

  static double _value(Map<String, double> values, String key) =>
      (values[key] ?? 0).clamp(-1.0, 1.0);

  static double _weight(
      double x, double y, Offset center, double rx, double ry) {
    final dx = (x - center.dx) / rx, dy = (y - center.dy) / ry;
    final remainder = (1 - dx * dx - dy * dy).clamp(0.0, 1.0);
    return remainder * remainder;
  }

  static void _radial(
      double x,
      double y,
      Offset center,
      double rx,
      double ry,
      double horizontal,
      double vertical,
      void Function(double) addX,
      void Function(double) addY) {
    if (rx <= 0 || ry <= 0 || (horizontal == 0 && vertical == 0)) return;
    final nx = (x - center.dx) / rx, ny = (y - center.dy) / ry;
    final d = nx * nx + ny * ny;
    if (d >= 1) return;
    final falloff = (1 - d) * (1 - d);
    addX((x - center.dx) * falloff * horizontal);
    addY((y - center.dy) * falloff * vertical);
  }

  static (int, int, int, int) _bilinear(img.Image image, double x, double y) {
    final px = x.clamp(0.0, image.width - 1.0),
        py = y.clamp(0.0, image.height - 1.0);
    final x0 = px.floor(), y0 = py.floor();
    final x1 = math.min(x0 + 1, image.width - 1),
        y1 = math.min(y0 + 1, image.height - 1);
    final fx = px - x0, fy = py - y0;
    final a = image.getPixel(x0, y0), b = image.getPixel(x1, y0);
    final c = image.getPixel(x0, y1), d = image.getPixel(x1, y1);
    int channel(num Function(img.Pixel) get) {
      final top = get(a) * (1 - fx) + get(b) * fx;
      final bottom = get(c) * (1 - fx) + get(d) * fx;
      return (top * (1 - fy) + bottom * fy).round().clamp(0, 255);
    }

    return (
      channel((p) => p.r),
      channel((p) => p.g),
      channel((p) => p.b),
      channel((p) => p.a)
    );
  }
}
