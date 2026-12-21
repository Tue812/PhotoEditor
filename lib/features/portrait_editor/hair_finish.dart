import 'dart:math' as math;
import 'dart:ui';

import 'package:image/image.dart' as img;

import '../background_editor/background_settings.dart';
import 'portrait_regions.dart';
import 'portrait_settings.dart';

double hairBrushRadius(PortraitFace face) => math.max(2, face.w * .085);

void finishHair(
    img.Image image, PortraitFace face, FaceEdits edits, PersonMask? subject) {
  final tint = edits['hair.color'], volume = edits['hair.volume'];
  final thickness = edits['hair.thickness'], hairline = edits['hair.line'];
  final flyaways = edits['hair.flyaways'],
      smooth = edits['hair.smooth'],
      shine = edits['hair.shine'];
  if (tint == 0 &&
      volume == 0 &&
      thickness == 0 &&
      hairline == 0 &&
      flyaways == 0 &&
      smooth == 0 &&
      shine == 0 &&
      edits.style == HairStyle.original) {
    return;
  }

  final box = face.bounds, w = face.w, h = face.h;
  final root = Offset(box.center.dx, box.top - h * .13);
  final crown = Offset(box.center.dx, box.top - h * .22);
  final brush = hairBrushRadius(face);
  var area = Rect.fromLTRB(box.left - w * .48, box.top - h * .83,
      box.right + w * .48, box.bottom + h * .48);
  Offset projected(Offset p) => Offset(p.dx * image.width, p.dy * image.height);
  for (final stroke in edits.hairStrokes) {
    for (final point in stroke.points) {
      area = area.expandToInclude(
          Rect.fromCircle(center: projected(point), radius: brush * 2));
    }
  }

  final left = area.left.floor().clamp(0, image.width - 1),
      top = area.top.floor().clamp(0, image.height - 1),
      right = area.right.ceil().clamp(0, image.width - 1),
      bottom = area.bottom.ceil().clamp(0, image.height - 1);
  final original = img.copyCrop(image,
      x: left, y: top, width: right - left + 1, height: bottom - top + 1);
  final mask =
      img.Image(width: original.width, height: original.height, numChannels: 1);
  final center = face.center([4, 5, 6]);
  final skin = image.getPixel(center.dx.round().clamp(0, image.width - 1),
      center.dy.round().clamp(0, image.height - 1));
  final reference = luma(skin.r, skin.g, skin.b);
  final leftSide = Offset(box.left - w * .04, box.top + h * .36);
  final rightSide = Offset(box.right + w * .04, box.top + h * .36);
  for (final p in mask) {
    final x = p.x + left + .5, y = p.y + top + .5;
    if (face.outline.contains(x, y)) continue;
    final topWeight = falloff(x, y, crown, w * .8, h * .62);
    final side = math.max(falloff(x, y, leftSide, w * .27, h * .84),
        falloff(x, y, rightSide, w * .27, h * .84));
    final base = original.getPixel(p.x, p.y);
    final brightness = luma(base.r, base.g, base.b);
    final dark = unit((reference * .94 + 24 - brightness) / 66);
    final person = subject?.sample(x / image.width, y / image.height) ?? 1;
    p.r =
        (math.max(topWeight, side) * dark * person * 255).round().clamp(0, 255);
  }

  for (final stroke in edits.hairStrokes) {
    final points = stroke.points
        .map(projected)
        .map((p) => p - Offset(left.toDouble(), top.toDouble()))
        .toList();
    final color =
        stroke.add ? img.ColorRgb8(255, 255, 255) : img.ColorRgb8(0, 0, 0);
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      img.fillCircle(mask,
          x: p.dx.round(),
          y: p.dy.round(),
          radius: brush.round(),
          color: color);
      if (i > 0) {
        final a = points[i - 1];
        img.drawLine(mask,
            x1: a.dx.round(),
            y1: a.dy.round(),
            x2: p.dx.round(),
            y2: p.dy.round(),
            color: color,
            thickness: brush * 2);
      }
    }
  }
  final feathered =
      img.gaussianBlur(mask, radius: math.max(1, (w * .022).round()));
  final darkSmooth = smooth + flyaways == 0
      ? null
      : img.gaussianBlur(img.Image.from(original),
          radius: math.max(1, (w * .018).round()));
  final color = edits.hairColor;
  final cr = (color >> 16) & 255, cg = (color >> 8) & 255, cb = color & 255;
  final colorLight = luma(cr, cg, cb);
  for (final p in feathered) {
    final x = p.x + left + .5, y = p.y + top + .5;
    final shapeWeight = falloff(x, y, root, w * 1.2, h * 1.75) *
        (face.outline.contains(x, y) ? .12 : 1);
    final mass = ((y - root.dy) / h).clamp(-1.0, 1.5);
    final (styleX, styleY) = switch (edits.style) {
      HairStyle.original => (0.0, 0.0),
      HairStyle.shorter => (0.0, math.max(0.0, mass) * .28),
      HairStyle.longer => (0.0, -math.max(0.0, mass) * .25),
      HairStyle.swept => (.24 * unit(1 - mass), 0.0),
      HairStyle.lifted => (0.0, math.max(0.0, -mass) * .5),
    };
    final sx =
        p.x + shapeWeight * ((root.dx - x) * thickness * .48 + styleX * w);
    final sy = p.y +
        shapeWeight *
            ((root.dy - y) * volume * .55 +
                hairline * h * .18 * (1 - unit(mass.abs())) +
                styleY * h);
    final sampleX = sx.clamp(0.0, original.width - 1.0);
    final sampleY = sy.clamp(0.0, original.height - 1.0);
    final moved = feathered.getPixelInterpolate(sampleX, sampleY).r / 255;
    final old = p.r / 255;
    final opacity = math.max(moved, old);
    if (opacity < .01) continue;
    final sample = original.getPixelInterpolate(sampleX, sampleY);
    final soft = darkSmooth?.getPixelInterpolate(sampleX, sampleY);
    final detail = unit(smooth * moved * .55 + flyaways * (1 - moved) * .65);
    final brightness = luma(sample.r, sample.g, sample.b);
    final light = shine * unit((brightness - 45) / 182) * 31;
    final dye = tint * moved * .83;
    final strength = unit((brightness + 32) / (colorLight + 32));
    num channel(num base, num transformed, num? blurred, int pigment) {
      final edited =
          transformed + ((blurred ?? transformed) - transformed) * detail;
      final value = edited +
          (edited * .45 +
                  (brightness + 12) * .55 +
                  (pigment - colorLight) * strength -
                  edited) *
              dye +
          light;
      return (base + (value - base) * opacity).round().clamp(0, 255);
    }

    final current = original.getPixel(p.x, p.y);
    image.setPixelRgba(
        p.x + left,
        p.y + top,
        channel(current.r, sample.r, soft?.r, cr),
        channel(current.g, sample.g, soft?.g, cg),
        channel(current.b, sample.b, soft?.b, cb),
        current.a);
  }
}
