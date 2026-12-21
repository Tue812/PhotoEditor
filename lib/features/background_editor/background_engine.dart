import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../adjustments/adjustment_engine.dart';
import '../adjustments/adjustment_settings.dart';
import '../geometry_editor/geometry_edit.dart';
import 'background_settings.dart';

typedef PhotoColorRequest = ({
  img.Image image,
  AdjustmentSettings adjustments,
  List<double>? preset,
  PersonMask? mask,
  BackgroundSettings background,
});

typedef PhotoPreviewRequest = ({
  Uint8List bytes,
  AdjustmentSettings adjustments,
  List<double>? preset,
  PersonMask? mask,
  BackgroundSettings background,
});

Uint8List renderPhotoPreview(PhotoPreviewRequest request) {
  final image = renderPhotoColors((
    image: decodePhoto(request.bytes),
    adjustments: request.adjustments,
    preset: request.preset,
    mask: request.mask,
    background: request.background,
  ), preview: true);
  return image.hasAlpha
      ? img.encodePng(image, level: 1)
      : img.encodeJpg(image, quality: 93);
}

img.Image renderPhotoColors(PhotoColorRequest request, {bool preview = false}) {
  final image = renderAdjustedImage((
    image: request.image,
    settings: request.adjustments,
    preset: request.preset,
  ));
  final mask = request.mask;
  if (mask == null || request.background.isNeutral) return image;
  return compositeBackground(image, mask, request.background, preview: preview);
}

img.Image compositeBackground(
    img.Image source, PersonMask mask, BackgroundSettings settings,
    {bool preview = false}) {
  if (settings.isNeutral) return source;
  final width = source.width, height = source.height;
  final transparent = settings.mode == BackgroundMode.transparent;
  final original = settings.mode == BackgroundMode.original;
  final base =
      transparent ? null : _makeBackground(source, mask, settings, preview);
  final flat =
      base?.width == 1 && base?.height == 1 ? base!.getPixel(0, 0) : null;
  final matchesSource = base?.width == width && base?.height == height;
  final preserveAlpha = original && source.hasAlpha;
  final subject = settings.subject.isNeutral
      ? source
      : renderAdjustedImage((
          image: img.Image.from(source, noAnimation: true),
          settings: settings.subject,
          preset: null,
        ));

  final outline =
      settings.outline == 0 ? null : _outline(mask, settings.outline);
  final shadow = settings.shadow == 0 ? null : _shadow(mask, settings.shadow);
  final shift = settings.shadow * .045;
  final result = img.Image(
    width: width,
    height: height,
    numChannels: transparent || preserveAlpha ? 4 : 3,
  );
  for (final pixel in result) {
    final u = (pixel.x + .5) / width, v = (pixel.y + .5) / height;
    final foreground = subject.getPixel(pixel.x, pixel.y);
    final coverage = mask.sample(u, v);
    final basePixel = flat ??
        (base == null
            ? null
            : matchesSource
                ? base.getPixel(pixel.x, pixel.y)
                : _sample(base, u, v));
    final a = coverage * foreground.a / 255;
    final sourceOpacity =
        preserveAlpha ? source.getPixel(pixel.x, pixel.y).a / 255 : 1.0;
    var alpha = transparent
        ? 0.0
        : preserveAlpha
            ? (a == 1 ? 0.0 : sourceOpacity * (1 - coverage) / (1 - a))
            : 1.0;
    var r = (basePixel?.r ?? 0) * alpha;
    var g = (basePixel?.g ?? 0) * alpha;
    var b = (basePixel?.b ?? 0) * alpha;
    final under = shadow == null
        ? 0.0
        : _sampleMatte(shadow, u - shift * .65, v - shift) *
            settings.shadow *
            .62;
    r *= 1 - under;
    g *= 1 - under;
    b *= 1 - under;
    alpha += (1 - alpha) * under;
    final edge = outline == null ? 0.0 : _sampleMatte(outline, u, v);
    r += (255 - r) * edge;
    g += (255 - g) * edge;
    b += (255 - b) * edge;
    alpha += (1 - alpha) * edge;
    final out = a + (1 - a) * alpha;
    if (out == 0) continue;
    pixel
      ..r = ((foreground.r * a + r * (1 - a)) / out).round().clamp(0, 255)
      ..g = ((foreground.g * a + g * (1 - a)) / out).round().clamp(0, 255)
      ..b = ((foreground.b * a + b * (1 - a)) / out).round().clamp(0, 255)
      ..a = (out * 255).round();
  }
  return result;
}

img.Color _sample(img.Image image, double u, double v) =>
    image.getPixelInterpolate(
      (u * image.width - .5).clamp(0.0, image.width - 1.0),
      (v * image.height - .5).clamp(0.0, image.height - 1.0),
      interpolation: img.Interpolation.linear,
    );

double _sampleMatte(img.Image matte, double u, double v) =>
    u < 0 || u > 1 || v < 0 || v > 1 ? 0 : _sample(matte, u, v).r / 255;

img.Image _makeBackground(img.Image source, PersonMask mask,
    BackgroundSettings settings, bool preview) {
  final effects = settings.blur > 0 || settings.bokeh > 0;
  final img.Image plate;
  switch (settings.mode) {
    case BackgroundMode.transparent:
      throw StateError('A transparent background has no image layer');
    case BackgroundMode.original:
      plate = effects
          ? fillBehindPerson(_resizeLongest(source, 560), mask)
          : settings.backdrop.isNeutral
              ? source
              : img.Image.from(source, noAnimation: true);
    case BackgroundMode.solid:
      plate = _solid(settings.color);
    case BackgroundMode.photo:
      final photo = settings.photo;
      plate = photo == null
          ? _solid(settings.color)
          : _coverPhoto(
              decodePhoto(preview ? photo.preview : photo.original),
              source.width,
              source.height,
              effects ? 560 : null,
              settings.color,
            );
  }
  final adjusted = renderAdjustedImage(
    (image: plate, settings: settings.backdrop, preset: null),
  );
  if (!effects || adjusted.width == 1 || adjusted.height == 1) return adjusted;
  final short = math.min(adjusted.width, adjusted.height);
  final softened = settings.blur > 0
      ? img.gaussianBlur(adjusted,
          radius: math.max(1, (short * .08 * settings.blur).round()))
      : adjusted;
  return settings.bokeh == 0
      ? softened
      : _apertureBlur(softened, settings.bokeh);
}

img.Image _solid(int color) => img.Image(width: 1, height: 1)
  ..setPixelRgb(0, 0, (color >> 16) & 255, (color >> 8) & 255, color & 255);

img.Image _resizeLongest(img.Image image, int maximum) {
  final scale = math.min(1.0, maximum / math.max(image.width, image.height));
  if (scale == 1) return image;
  return img.copyResize(image,
      width: math.max(1, (image.width * scale).round()),
      height: math.max(1, (image.height * scale).round()),
      interpolation: img.Interpolation.average);
}

img.Image _coverPhoto(
    img.Image photo, int width, int height, int? maximum, int color) {
  final aspect = width / height;
  final cropWidth =
      math.min(photo.width, math.max(1, (photo.height * aspect).round()));
  final cropHeight =
      math.min(photo.height, math.max(1, (photo.width / aspect).round()));
  var cropped = img.copyCrop(photo,
      x: (photo.width - cropWidth) ~/ 2,
      y: (photo.height - cropHeight) ~/ 2,
      width: cropWidth,
      height: cropHeight);
  if (maximum != null) cropped = _resizeLongest(cropped, maximum);
  if (!cropped.hasAlpha) return cropped;
  final opaque = img.Image(width: cropped.width, height: cropped.height)
    ..clear(
        img.ColorRgb8((color >> 16) & 255, (color >> 8) & 255, color & 255));
  return img.compositeImage(opaque, cropped);
}

img.Image fillBehindPerson(img.Image source, PersonMask mask) {
  final w = source.width, h = source.height;
  final owners = Int32List(w * h)..fillRange(0, w * h, -1);
  final queue = Int32List(w * h);
  var head = 0, tail = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (mask.sample((x + .5) / w, (y + .5) / h) > .12) continue;
      final i = y * w + x;
      owners[i] = i;
      queue[tail++] = i;
    }
  }
  void visit(int neighbor, int owner) {
    if (owners[neighbor] >= 0) return;
    owners[neighbor] = owner;
    queue[tail++] = neighbor;
  }

  // Fill behind the subject with neighboring background colors before defocusing.
  while (head < tail) {
    final index = queue[head++];
    final x = index % w;
    final owner = owners[index];
    if (x > 0) visit(index - 1, owner);
    if (x < w - 1) visit(index + 1, owner);
    if (index >= w) visit(index - w, owner);
    if (index < w * (h - 1)) visit(index + w, owner);
  }
  final plate = img.Image(width: w, height: h);
  for (final pixel in plate) {
    final i = pixel.y * w + pixel.x;
    final owner = owners[i];
    if (owner < 0) {
      pixel.setRgb(128, 128, 128);
    } else {
      final p = source.getPixel(owner % w, owner ~/ w);
      pixel.setRgb(p.r, p.g, p.b);
    }
  }
  return plate;
}

img.Image _apertureBlur(img.Image input, double strength) {
  final radius =
      math.max(1.0, math.min(input.width, input.height) * .065 * strength);
  final positions = <(int, int)>{(0, 0)};
  for (final (distance, count) in [(.48, 8), (.8, 13), (1.0, 17)]) {
    for (var i = 0; i < count; i++) {
      final angle = 2 * math.pi * i / count;
      positions.add((
        (math.cos(angle) * radius * distance).round(),
        (math.sin(angle) * radius * distance).round()
      ));
    }
  }
  final output = img.Image(width: input.width, height: input.height);
  for (final pixel in output) {
    var r = 0.0, g = 0.0, b = 0.0, weight = 0.0;
    for (final (dx, dy) in positions) {
      final sample = input.getPixel((pixel.x + dx).clamp(0, input.width - 1),
          (pixel.y + dy).clamp(0, input.height - 1));
      final bright = math.max(sample.r, math.max(sample.g, sample.b)) / 255;
      final boost = 1 + math.pow(bright, 5) * 4 * strength;
      r += sample.r * boost;
      g += sample.g * boost;
      b += sample.b * boost;
      weight += boost;
    }
    pixel.setRgb(
        (r / weight).round(), (g / weight).round(), (b / weight).round());
  }
  return output;
}

img.Image _shadow(PersonMask mask, double strength) {
  final matte =
      img.Image(width: mask.width, height: mask.height, numChannels: 1);
  for (final p in matte) {
    p.r = (mask.opacity[p.y * mask.width + p.x] * 255).round();
  }
  return img.gaussianBlur(matte,
      radius: math.max(
          1,
          (math.min(mask.width, mask.height) * (.012 + strength * .035))
              .round()));
}

img.Image _outline(PersonMask mask, double strength) {
  final w = mask.width, h = mask.height;
  final distance = Float32List(w * h);
  for (var i = 0; i < distance.length; i++) {
    distance[i] = mask.opacity[i] >= .5 ? 0 : double.infinity;
  }
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = y * w + x;
      var d = distance[i];
      if (x > 0) d = math.min(d, distance[i - 1] + 1);
      if (y > 0) {
        d = math.min(d, distance[i - w] + 1);
        if (x > 0) d = math.min(d, distance[i - w - 1] + 1.414);
        if (x + 1 < w) d = math.min(d, distance[i - w + 1] + 1.414);
      }
      distance[i] = d;
    }
  }
  for (var y = h - 1; y >= 0; y--) {
    for (var x = w - 1; x >= 0; x--) {
      final i = y * w + x;
      var d = distance[i];
      if (x + 1 < w) d = math.min(d, distance[i + 1] + 1);
      if (y + 1 < h) {
        d = math.min(d, distance[i + w] + 1);
        if (x > 0) d = math.min(d, distance[i + w - 1] + 1.414);
        if (x + 1 < w) d = math.min(d, distance[i + w + 1] + 1.414);
      }
      distance[i] = d;
    }
  }
  final radius = math.min(w, h) * .025 * strength;
  final layer = img.Image(width: w, height: h, numChannels: 1);
  for (final p in layer) {
    p.r =
        (255 * (radius + .5 - distance[p.y * w + p.x]).clamp(0.0, 1.0)).round();
  }
  return layer;
}
