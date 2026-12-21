import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;

import '../background_editor/background_engine.dart';
import '../background_editor/background_settings.dart';
import 'portrait_regions.dart';
import 'portrait_settings.dart';

class BodyReshape {
  static ({img.Image image, PersonMask mask}) render(
      img.Image source, PersonMask mask, PortraitEdits settings,
      {Rect? head}) {
    if (settings.body.isEmpty) return (image: source, mask: mask);
    final bounds = _subjectBounds(mask);
    if (bounds == null) return (image: source, mask: mask);

    final warp = _BodyWarp(bounds, settings, head);
    final updatedMask = _warpMask(mask, warp);

    final output = img.Image.from(source, noAnimation: true);
    final area = warp.area;
    final left = (area.left * source.width).floor().clamp(0, source.width - 1);
    final top = (area.top * source.height).floor().clamp(0, source.height - 1);
    final right = (area.right * source.width).ceil().clamp(0, source.width - 1);
    final bottom =
        (area.bottom * source.height).ceil().clamp(0, source.height - 1);
    img.Image? cleanPlate;
    for (var y = top; y <= bottom; y++) {
      for (var x = left; x <= right; x++) {
        final u = (x + .5) / source.width, v = (y + .5) / source.height;
        final mapped = warp.map(u, v);
        if (mapped.dx == u && mapped.dy == v) continue;
        final oldAlpha = mask.sample(u, v);
        final newAlpha = _opacityAt(mask, mapped);
        if (settings.protectBackground && oldAlpha < .002 && newAlpha < .002) {
          continue;
        }
        final shifted = _sample(source, mapped.dx, mapped.dy);
        if (!settings.protectBackground) {
          output.setPixel(x, y, shifted);
          continue;
        }

        final original = source.getPixel(x, y);
        final exposed = unit((oldAlpha - newAlpha) * 2);
        img.Color base = original;
        if (exposed > .005) {
          cleanPlate ??= fillBehindPerson(
            img.copyResize(source,
                width: mask.width,
                height: mask.height,
                interpolation: img.Interpolation.average),
            mask,
          );
          base = _sample(cleanPlate, u, v);
        }
        num blend(num original, num backdrop, num moved) =>
            (original + (backdrop - original) * exposed) * (1 - newAlpha) +
            moved * newAlpha;
        output.setPixelRgba(
            x,
            y,
            blend(original.r, base.r, shifted.r).round().clamp(0, 255),
            blend(original.g, base.g, shifted.g).round().clamp(0, 255),
            blend(original.b, base.b, shifted.b).round().clamp(0, 255),
            (original.a * (1 - newAlpha) + shifted.a * newAlpha)
                .round()
                .clamp(0, 255));
      }
    }
    return (image: output, mask: updatedMask);
  }

  static PersonMask transformMask(PersonMask mask, PortraitEdits settings,
      {Rect? head}) {
    if (settings.body.isEmpty) return mask;
    final bounds = _subjectBounds(mask);
    if (bounds == null) return mask;
    return _warpMask(mask, _BodyWarp(bounds, settings, head));
  }

  static PersonMask _warpMask(PersonMask mask, _BodyWarp warp) {
    final newOpacity = Float32List(mask.opacity.length);
    for (var y = 0; y < mask.height; y++) {
      for (var x = 0; x < mask.width; x++) {
        final point = warp.map((x + .5) / mask.width, (y + .5) / mask.height);
        newOpacity[y * mask.width + x] = _opacityAt(mask, point);
      }
    }
    return PersonMask.fromOpacity(newOpacity, mask.width, mask.height);
  }

  static Rect? _subjectBounds(PersonMask mask) {
    var l = mask.width, t = mask.height, r = -1, b = -1;
    for (var y = 0; y < mask.height; y++) {
      for (var x = 0; x < mask.width; x++) {
        if (mask.opacity[y * mask.width + x] < .65) continue;
        l = math.min(l, x);
        t = math.min(t, y);
        r = math.max(r, x);
        b = math.max(b, y);
      }
    }
    if (r < l || b < t) return null;
    return Rect.fromLTRB(l / mask.width, t / mask.height, (r + 1) / mask.width,
        (b + 1) / mask.height);
  }

  static double _opacityAt(PersonMask mask, Offset p) =>
      p.dx < 0 || p.dy < 0 || p.dx > 1 || p.dy > 1
          ? 0
          : mask.sample(p.dx, p.dy);

  static img.Color _sample(img.Image image, double x, double y) =>
      image.getPixelInterpolate(
        (x * image.width - .5).clamp(0.0, image.width - 1.0),
        (y * image.height - .5).clamp(0.0, image.height - 1.0),
        interpolation: img.Interpolation.linear,
      );
}

class _BodyWarp {
  _BodyWarp(this.bounds, this.settings, this.head)
      : area = Rect.fromLTRB(
          bounds.left - bounds.width * .32,
          bounds.top - bounds.height * .22,
          bounds.right + bounds.width * .32,
          bounds.bottom + bounds.height * .22,
        );

  final Rect bounds, area;
  final PortraitEdits settings;
  final Rect? head;

  double _value(String key) => settings.body[key] ?? 0;
  double _band(double t, double center, double radius) {
    final a = unit(1 - ((t - center) / radius).abs());
    return a * a * (3 - 2 * a);
  }

  Offset map(double x, double y) {
    if (x < area.left || x > area.right || y < area.top || y > area.bottom) {
      return Offset(x, y);
    }
    final width = bounds.width, height = bounds.height;
    final t = (y - bounds.top) / height;
    final nx = (x - bounds.center.dx) / (width * .82);
    final lateral = unit(1 - nx * nx);
    final waist = settings.waistPosition;
    final hips = settings.legPosition;
    final shoulderBand = _band(t, .235, .205);
    final waistBand = _band(t, waist, .24);
    final hipBand = _band(t, hips, .21);
    final legBand = _band(t, (hips + 1) / 2, (1 - hips) / 2 + .1);
    final side = math.max(0.0, nx.abs() - .24);
    final direction = nx.sign;
    var sx = x +
        lateral *
            width *
            (nx *
                    (_value('body.waist') * waistBand * .25 -
                        _value('body.shoulders') * shoulderBand * .22 -
                        _value('body.curve') *
                            (hipBand - waistBand * .62) *
                            .16) +
                direction *
                    side *
                    (_value('body.arms') * _band(t, .39, .27) * .22) -
                (nx - direction * .28) *
                    _value('body.legWidth') *
                    legBand *
                    .18);
    var sy = y -
        height *
            lateral *
            (_value('body.height') * (t - .48) * _band(t, .5, .75) * .32 +
                _value('body.legs') *
                    math.max(0.0, t - hips) *
                    _band(t, (hips + 1) / 2, .45) *
                    .42);
    final headCenter =
        head?.center ?? Offset(bounds.center.dx, bounds.top + height * .11);
    final headW = head?.width ?? width * .46;
    final headH = head?.height ?? height * .20;
    final hx = (x - headCenter.dx) / math.max(.001, headW);
    final hy = (y - headCenter.dy) / math.max(.001, headH);
    final headWeight = unit(1 - hx * hx - hy * hy);
    final headSize = _value('body.head') * headWeight * headWeight * .38;
    sx -= (x - headCenter.dx) * headSize;
    sy -= (y - headCenter.dy) * headSize;
    return Offset(sx, sy);
  }
}
