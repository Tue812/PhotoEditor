import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../geometry_editor/geometry_edit.dart';
import 'adjustment_settings.dart';

typedef EditingPhoto = ({PhotoSize size, Uint8List preview});
typedef AdjustmentPreviewRequest = ({
  Uint8List bytes,
  AdjustmentSettings settings,
  List<double>? preset,
});
typedef AdjustmentImageRequest = ({
  img.Image image,
  AdjustmentSettings settings,
  List<double>? preset,
});

EditingPhoto prepareEditingPhoto(Uint8List bytes) {
  final source = decodePhoto(bytes);
  final longest = math.max(source.width, source.height);
  final preview = longest <= 900
      ? source
      : img.copyResize(
          source,
          width: math.max(1, (source.width * 900 / longest).round()),
          height: math.max(1, (source.height * 900 / longest).round()),
          interpolation: img.Interpolation.average,
        );
  return (
    size: (width: source.width, height: source.height),
    preview: _encodePreview(preview),
  );
}

Uint8List _encodePreview(img.Image image) => image.hasAlpha
    ? img.encodePng(image, level: 1)
    : img.encodeJpg(image, quality: 93);

Uint8List renderAdjustmentPreview(AdjustmentPreviewRequest request) {
  final image = decodePhoto(request.bytes);
  return _encodePreview(renderAdjustedImage(
    (image: image, settings: request.settings, preset: request.preset),
  ));
}

typedef _Rgb = ({double r, double g, double b});

double _unit(double value) => value.clamp(0.0, 1.0);
double _luma(double r, double g, double b) => .2126 * r + .7152 * g + .0722 * b;

double _smooth(double start, double end, double value) {
  final t = _unit((value - start) / (end - start));
  return t * t * (3 - 2 * t);
}

double _expose(double value, double gain) {
  final linear =
      value <= .04045 ? value / 12.92 : math.pow((value + .055) / 1.055, 2.4);
  final exposed = linear * gain;
  return exposed <= .0031308
      ? 12.92 * exposed
      : 1.055 * math.pow(exposed, 1 / 2.4) - .055;
}

_Rgb _hueRgb(double hue, double chroma, double base) {
  final sector = (hue % 360) / 60;
  final x = chroma * (1 - ((sector % 2) - 1).abs());
  return switch (sector.floor()) {
    0 => (r: chroma + base, g: x + base, b: base),
    1 => (r: x + base, g: chroma + base, b: base),
    2 => (r: base, g: chroma + base, b: x + base),
    3 => (r: base, g: x + base, b: chroma + base),
    4 => (r: x + base, g: base, b: chroma + base),
    _ => (r: chroma + base, g: base, b: x + base),
  };
}

_Rgb _applyHsl(
    double r, double g, double b, Map<HueBand, HslAdjustment> settings) {
  final max = math.max(r, math.max(g, b)), min = math.min(r, math.min(g, b));
  final chroma = max - min;
  if (chroma < .0001) return (r: r, g: g, b: b);

  final hue = (60 *
          (max == r
              ? (g - b) / chroma
              : max == g
                  ? (b - r) / chroma + 2
                  : (r - g) / chroma + 4)) %
      360;
  var light = (max + min) / 2;
  final saturation = _unit(chroma / (1 - (2 * light - 1).abs()));
  const bands = HueBand.values;
  var i = bands.length - 1;
  while (hue < bands[i].degrees) {
    i--;
  }
  final left = bands[i], right = bands[(i + 1) % bands.length];
  final nextHue = i == bands.length - 1 ? 360 : right.degrees;
  final weight = _smooth(left.degrees, nextHue.toDouble(), hue);
  final a = settings[left] ?? neutralHsl, d = settings[right] ?? neutralHsl;
  final hueShift = a.hue + (d.hue - a.hue) * weight;
  final satShift = a.saturation + (d.saturation - a.saturation) * weight;
  final lightShift = a.lightness + (d.lightness - a.lightness) * weight;
  final newSat = _unit(saturation * (1 + satShift));
  light = _unit(light + lightShift * .35 * _smooth(0, .22, saturation));
  final newChroma = (1 - (2 * light - 1).abs()) * newSat;
  return _hueRgb(hue + hueShift * 60, newChroma, light - newChroma / 2);
}

_Rgb _gradeOffsets(GradeAdjustment grade) {
  final color = _hueRgb(grade.hue, 1, 0);
  final center = _luma(color.r, color.g, color.b);
  final strength = grade.strength * .36, lightness = grade.lightness * .3;
  return (
    r: (color.r - center) * strength + lightness,
    g: (color.g - center) * strength + lightness,
    b: (color.b - center) * strength + lightness,
  );
}

double _lookup(List<double> values, double x) {
  final index = _unit(x) * (values.length - 1);
  final low = index.floor();
  return values[low] + (values[index.ceil()] - values[low]) * (index - low);
}

double _noise(int x, int y) {
  // A deterministic hash also produces stable grain while changing sliders.
  var value = ((x * 374761393) ^ (y * 668265263)) & 0xffffffff;
  value = (value ^ (value << 13)) & 0xffffffff;
  value ^= value >>> 17;
  value = (value ^ (value << 5)) & 0xffffffff;
  return (value & 65535) / 32767.5 - 1;
}

img.Image renderAdjustedImage(AdjustmentImageRequest request) {
  final settings = request.settings;
  final preset = request.preset;
  if (settings.isNeutral && preset == null) return request.image;
  final source = request.image;
  final channels = source.hasAlpha ? 4 : 3;
  final image = source.format == img.Format.uint8 &&
          !source.hasPalette &&
          source.numChannels == channels
      ? source
      : source.convert(format: img.Format.uint8, numChannels: channels);

  final exposure = settings[Adjustment.exposure];
  final exposureGain = math.pow(2, exposure * 2).toDouble();
  final exposureLut = exposure == 0
      ? null
      : List.generate(1025, (i) => _expose(i / 1024, exposureGain));
  final brightness = settings[Adjustment.brightness] * .19;
  final contrast = 1 + settings[Adjustment.contrast] * .8;
  final highlights = settings[Adjustment.highlights];
  final shadows = settings[Adjustment.shadows];
  final warmth = settings[Adjustment.temperature] * .13;
  final tint = settings[Adjustment.tint] * .10;
  final saturation = settings[Adjustment.saturation];
  final vibrance = settings[Adjustment.vibrance];
  final redGain = 1 + (settings.rgb[Channel.red] ?? 0) * .75;
  final greenGain = 1 + (settings.rgb[Channel.green] ?? 0) * .75;
  final blueGain = 1 + (settings.rgb[Channel.blue] ?? 0) * .75;
  final composite = settings.curves[Channel.composite];
  List<double>? curveTable(Channel channel) {
    final curve = settings.curves[channel];
    if (composite == null && curve == null) return null;
    return List.generate(1025, (i) {
      final value = composite?.sample(i / 1024) ?? i / 1024;
      return curve?.sample(value) ?? value;
    });
  }

  final redCurve = curveTable(Channel.red);
  final greenCurve = curveTable(Channel.green);
  final blueCurve = curveTable(Channel.blue);
  final grades = {
    for (final entry in settings.grading.entries)
      if (entry.value.strength != 0 || entry.value.lightness != 0)
        entry.key: _gradeOffsets(entry.value),
  };
  final shade = grades[ToneRange.shadows], middle = grades[ToneRange.midtones];
  final light = grades[ToneRange.highlights];
  final useToneRanges = shadows != 0 || highlights != 0 || grades.isNotEmpty;

  for (final p in image) {
    if (p.a == 0) continue;
    var r = p.r / 255, g = p.g / 255, b = p.b / 255;
    if (preset != null) {
      final a = p.a / 255;
      final pr = preset[0] * r +
          preset[1] * g +
          preset[2] * b +
          preset[3] * a +
          preset[4] / 255;
      final pg = preset[5] * r +
          preset[6] * g +
          preset[7] * b +
          preset[8] * a +
          preset[9] / 255;
      final pb = preset[10] * r +
          preset[11] * g +
          preset[12] * b +
          preset[13] * a +
          preset[14] / 255;
      r = _unit(pr);
      g = _unit(pg);
      b = _unit(pb);
    }
    if (exposureLut != null) {
      r = _lookup(exposureLut, r);
      g = _lookup(exposureLut, g);
      b = _lookup(exposureLut, b);
    }

    r = (r - .5) * contrast + .5 + brightness + warmth + tint * .5;
    g = (g - .5) * contrast + .5 + brightness - tint;
    b = (b - .5) * contrast + .5 + brightness - warmth + tint * .5;
    if (useToneRanges) {
      final luminance = _luma(r, g, b);
      final darkWeight = 1 - _smooth(.05, .55, luminance);
      final lightWeight = _smooth(.45, .95, luminance);
      final midWeight = 1 - darkWeight - lightWeight;
      final tone = .24 * (shadows * darkWeight + highlights * lightWeight);
      r += tone +
          (shade?.r ?? 0) * darkWeight +
          (middle?.r ?? 0) * midWeight +
          (light?.r ?? 0) * lightWeight;
      g += tone +
          (shade?.g ?? 0) * darkWeight +
          (middle?.g ?? 0) * midWeight +
          (light?.g ?? 0) * lightWeight;
      b += tone +
          (shade?.b ?? 0) * darkWeight +
          (middle?.b ?? 0) * midWeight +
          (light?.b ?? 0) * lightWeight;
    }
    if (saturation != 0 || vibrance != 0) {
      final luminance = _luma(r, g, b);
      final spread = math.max(r, math.max(g, b)) - math.min(r, math.min(g, b));
      final scale =
          (1 + saturation) * (1 + vibrance * (1 - _unit(spread)) * .9);
      r = luminance + (r - luminance) * scale;
      g = luminance + (g - luminance) * scale;
      b = luminance + (b - luminance) * scale;
    }
    if (settings.hsl.isNotEmpty) {
      final adjusted = _applyHsl(_unit(r), _unit(g), _unit(b), settings.hsl);
      r = adjusted.r;
      g = adjusted.g;
      b = adjusted.b;
    }
    r *= redGain;
    g *= greenGain;
    b *= blueGain;
    p
      ..r = (_unit(redCurve == null ? r : _lookup(redCurve, r)) * 255).round()
      ..g =
          (_unit(greenCurve == null ? g : _lookup(greenCurve, g)) * 255).round()
      ..b =
          (_unit(blueCurve == null ? b : _lookup(blueCurve, b)) * 255).round();
  }

  _applyDetails(image, settings);
  return image;
}

void _applyDetails(img.Image image, AdjustmentSettings settings) {
  final sharpness = settings[Adjustment.sharpness];
  final clarity = settings[Adjustment.clarity];
  final grain = settings[Adjustment.grain];
  final vignette = settings[Adjustment.vignette];
  if (sharpness == 0 && clarity == 0 && grain == 0 && vignette == 0) return;

  final width = image.width, height = image.height;
  final shortSide = math.min(width, height);
  final fineRadius = math.max(1, (shortSide / 800).round());
  final wideRadius = math.max(fineRadius + 1, (shortSide / 60).round());
  final useLocalContrast = sharpness != 0 || clarity != 0;
  final luminance = useLocalContrast ? Uint8List(width * height) : null;
  final opacity =
      useLocalContrast && image.hasAlpha ? Uint8List(width * height) : null;
  if (luminance != null) {
    for (final p in image) {
      final index = p.y * width + p.x;
      luminance[index] =
          _luma(p.r.toDouble(), p.g.toDouble(), p.b.toDouble()).round();
      opacity?[index] = p.a.toInt();
    }
  }

  double detail(int x, int y, int radius, int center) {
    var total = 0.0, weight = 0.0;
    for (var row = -1; row <= 1; row++) {
      final start = (y + row * radius).clamp(0, height - 1) * width;
      for (var col = -1; col <= 1; col++) {
        final index = start + (x + col * radius).clamp(0, width - 1);
        final alpha = opacity?[index] ?? 255;
        weight += alpha;
        total += luminance![index] * alpha;
      }
    }
    return weight == 0 ? 0 : center - total / weight;
  }

  final noiseScale = 1400 / shortSide;
  for (final p in image) {
    if (p.a == 0) continue;
    final x = p.x, y = p.y;
    var change = 0.0;
    if (luminance != null) {
      final center = luminance[y * width + x];
      if (sharpness != 0) {
        change += detail(x, y, fineRadius, center) * sharpness * 1.5;
      }
      if (clarity != 0) {
        final midtone = 1 - ((center / 255) * 2 - 1).abs();
        change += detail(x, y, wideRadius, center) * clarity * midtone * 1.2;
      }
    }
    if (grain != 0) {
      change += _noise((x * noiseScale).floor(), (y * noiseScale).floor()) *
          grain *
          32;
    }
    var shading = 1.0;
    if (vignette != 0) {
      final dx = (x + .5) * 2 / width - 1, dy = (y + .5) * 2 / height - 1;
      shading -= vignette * .8 * _smooth(.2, 1.55, dx * dx + dy * dy);
    }
    p
      ..r = ((p.r + change) * shading).round().clamp(0, 255)
      ..g = ((p.g + change) * shading).round().clamp(0, 255)
      ..b = ((p.b + change) * shading).round().clamp(0, 255);
  }
}
