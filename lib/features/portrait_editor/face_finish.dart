import 'dart:math' as math;
import 'dart:ui';

import 'package:image/image.dart' as img;

import '../background_editor/background_settings.dart';
import '../face_editor/engines/face_reshape_engine.dart';
import 'portrait_regions.dart';
import 'portrait_settings.dart';
import 'skin_whitening.dart';

const _upperEyes = [
  [33, 160, 158, 133],
  [362, 385, 387, 263],
];
const _innerLips = [
  78,
  95,
  88,
  178,
  87,
  14,
  317,
  402,
  318,
  324,
  308,
  415,
  310,
  311,
  312,
  13,
  82,
  81,
  80,
  191
];
const _eyeContours = [
  [33, 160, 158, 133, 153, 144, 163],
  [362, 385, 387, 263, 374, 380, 382],
];
const _browContours = [
  [70, 63, 105, 66, 107, 55, 65, 52, 53, 46],
  [336, 296, 334, 293, 300, 276, 283, 282, 295, 285],
];

void healFaceSpots(img.Image image, PortraitFace face, List<Offset> spots) {
  final radius = math.max(2.0, face.w * .034);
  for (final normalized in spots) {
    final at =
        Offset(normalized.dx * image.width, normalized.dy * image.height);
    if (!face.outline.contains(at.dx, at.dy)) continue;
    final area = Rect.fromCircle(center: at, radius: radius * 3);
    final left = area.left.floor().clamp(0, image.width - 1);
    final top = area.top.floor().clamp(0, image.height - 1);
    final right = area.right.ceil().clamp(0, image.width - 1);
    final bottom = area.bottom.ceil().clamp(0, image.height - 1);
    final patch = img.copyCrop(image,
        x: left, y: top, width: right - left + 1, height: bottom - top + 1);
    final neighbors = <({Offset delta, double luminance})>[];
    for (var i = 0; i < 12; i++) {
      final angle = i * math.pi / 6;
      final delta = Offset(math.cos(angle), math.sin(angle)) * radius * 1.8;
      final near = at + delta;
      if (!face.outline.contains(near.dx, near.dy)) continue;
      final sample = image.getPixel(near.dx.floor(), near.dy.floor());
      neighbors
          .add((delta: delta, luminance: luma(sample.r, sample.g, sample.b)));
    }
    if (neighbors.isEmpty) continue;
    neighbors.sort((a, b) => a.luminance.compareTo(b.luminance));
    final offset = neighbors[neighbors.length ~/ 2].delta;
    for (var y = math.max(top, (at.dy - radius).floor());
        y <= math.min(bottom, (at.dy + radius).ceil());
        y++) {
      for (var x = math.max(left, (at.dx - radius).floor());
          x <= math.min(right, (at.dx + radius).ceil());
          x++) {
        final alpha = falloff(x + .5, y + .5, at, radius, radius);
        if (alpha == 0 || !face.outline.contains(x + .5, y + .5)) continue;
        final sample = patch.getPixelInterpolate(
            (x - left + offset.dx).clamp(0.0, patch.width - 1.0),
            (y - top + offset.dy).clamp(0.0, patch.height - 1.0));
        final target = image.getPixel(x, y);
        target
          ..r = (target.r + (sample.r - target.r) * alpha).round()
          ..g = (target.g + (sample.g - target.g) * alpha).round()
          ..b = (target.b + (sample.b - target.b) * alpha).round();
      }
    }
  }
}

void finishFace(
    img.Image image, PortraitFace face, FaceEdits edits, double globalSmoothing,
    {PersonMask? subject}) {
  if (globalSmoothing == 0 &&
      !edits.values.keys
          .any((key) => key.startsWith('skin.') || key.startsWith('makeup.'))) {
    return;
  }

  final axes = face.axes;
  final faceBounds = axes.localBounds(face.outline.points);
  final w = math.max(1.0, faceBounds.width),
      h = math.max(1.0, faceBounds.height);
  final eyes = _eyeContours.map(face.region).toList();
  final eyebrows = _browContours.map(face.region).toList();
  final lips = face.region(FaceReshapeEngine.lips);
  final teeth = face.region(_innerLips);
  final cheeks = [
    face.center([50, 101, 205]),
    face.center([280, 330, 425])
  ].map(axes.toLocal).toList();
  final mouthCorners = [face.at(61), face.at(291)].map(axes.toLocal).toList();
  final nose = axes.toLocal(face.center([4, 5, 6]));
  final forehead = axes.toLocal(face.center([10, 151, 9]));
  final eyeCenters = _upperEyes.map(face.center).map(axes.toLocal).toList();
  final upper = [
    for (final indices in _upperEyes)
      indices.map(face.at).map(axes.toLocal).toList()
  ];
  final irises = [
    for (var i = 0; i < 2; i++)
      face.landmarks.length > 477
          ? axes.toLocal(face.at(i == 0 ? 468 : 473))
          : eyeCenters[i],
  ];

  final smooth = unit(edits.values['skin.smooth'] ?? globalSmoothing);
  final bright = edits['skin.bright'];
  if (bright > 0) {
    whitenFaceSkin(image, face, bright, [...eyes, ...eyebrows, lips, teeth],
        subject: subject);
    if (globalSmoothing == 0 &&
        !edits.values.keys.any((key) =>
            key != 'skin.bright' &&
            key != 'skin.texture' &&
            (key.startsWith('skin.') || key.startsWith('makeup.')))) {
      return;
    }
  }
  final even = edits['skin.even'], shine = edits['skin.shine'];
  final acne = edits['skin.acne'],
      freckles = edits['skin.freckles'],
      wrinkles = edits['skin.wrinkles'];
  final smileLines = edits['skin.smileLines'],
      bags = edits['skin.bags'],
      circles = edits['skin.circles'];
  final eyeLight = edits['skin.eyes'], toothLight = edits['skin.teeth'];
  final texture = edits['skin.texture'];
  final lipstick = edits['makeup.lips'], blush = edits['makeup.blush'];
  final foundation = edits['makeup.foundation'],
      highlight = edits['makeup.highlight'];
  final contour = edits['makeup.contour'], eyeShadow = edits['makeup.shadow'];
  final liner = edits['makeup.liner'], lashes = edits['makeup.lashes'];
  final browColor = edits['makeup.brows'], contacts = edits['makeup.contacts'];

  final radius = math.max(1, (w * .018).round());
  final maxRadius = math.max(radius + 1, (w * .045).round());
  final needsDetail = smooth +
          even +
          acne +
          freckles +
          wrinkles +
          smileLines +
          bags +
          foundation >
      0;
  final area = face.bounds.inflate(maxRadius + 2);
  final left = area.left.floor().clamp(0, image.width - 1),
      top = area.top.floor().clamp(0, image.height - 1),
      right = area.right.ceil().clamp(0, image.width - 1),
      bottom = area.bottom.ceil().clamp(0, image.height - 1);
  final cutout = needsDetail
      ? img.copyCrop(image,
          x: left, y: top, width: right - left + 1, height: bottom - top + 1)
      : null;
  final fine = cutout == null
      ? null
      : img.gaussianBlur(img.Image.from(cutout), radius: radius);
  final broad =
      cutout == null ? null : img.gaussianBlur(cutout, radius: maxRadius);

  for (var y = top; y <= bottom; y++) {
    for (var x = left; x <= right; x++) {
      final px = x + .5, py = y + .5;
      if (!face.outline.contains(px, py)) continue;
      final p = image.getPixel(x, y);
      if (p.a == 0) continue;
      var r = p.r.toDouble(), g = p.g.toDouble(), b = p.b.toDouble();
      final point = axes.toLocal(Offset(px, py));
      final u = point.dx, v = point.dy;
      final value = luma(r, g, b);
      final inEye = eyes.any((region) => region.contains(px, py));
      final inBrow = eyebrows.any((region) => region.contains(px, py));
      final inLips = lips.contains(px, py);
      final inTeeth = teeth.contains(px, py);
      final skin = !inEye && !inLips && !inBrow;
      final edge = unit(math.min(
            math.min(u - faceBounds.left, faceBounds.right - u),
            math.min(v - faceBounds.top, faceBounds.bottom - v),
          ) /
          (w * .075));
      void mix(num rr, num gg, num bb, double opacity) {
        final a = unit(opacity);
        r += (rr - r) * a;
        g += (gg - g) * a;
        b += (bb - b) * a;
      }

      void tint(int color, double opacity, {double preserveLight = .6}) {
        final cr = (color >> 16) & 255,
            cg = (color >> 8) & 255,
            cb = color & 255;
        final delta = (value - luma(cr, cg, cb)) * preserveLight;
        mix(cr + delta, cg + delta, cb + delta, opacity);
      }

      if (skin) {
        final underEye = [
          for (final eye in eyeCenters)
            falloff(u, v, eye + Offset(0, h * .071), w * .17, h * .076),
        ].reduce(math.max);
        final fold = [
          for (final corner in mouthCorners)
            falloff(u, v, corner - Offset(0, h * .065), w * .11, h * .105),
        ].reduce(math.max);
        final cheek = cheeks
            .map((c) => falloff(u, v, c, w * .205, h * .125))
            .reduce(math.max);
        if (fine != null && broad != null) {
          final small = fine.getPixel(x - left, y - top);
          final large = broad.getPixel(x - left, y - top);
          final smallLight = luma(small.r, small.g, small.b);
          final residual = smallLight - value;
          final redness = (r - g) - (small.r - small.g);
          final spot = unit((residual - 4) / 26);
          final blemish = freckles * spot + acne * unit((redness - 3) / 22);
          final crease = wrinkles *
                  math.max(
                      underEye, falloff(u, v, forehead, w * .38, h * .18)) +
              smileLines * fold;
          final keep = .35 + texture * .65;
          mix(
              small.r,
              small.g,
              small.b,
              edge *
                  math.min(
                      .92,
                      smooth * (.68 - keep * .46) +
                          blemish * .86 +
                          crease * .75));
          mix(large.r, large.g, large.b,
              edge * (even * .23 + bags * underEye * .47 + foundation * .22));
        }
        final oil = shine *
            unit((value - 162) / 80) *
            (1 -
                unit((math.max(r, math.max(g, b)) -
                        math.min(r, math.min(g, b))) /
                    120));
        final lift = underEye * (circles * 39 + bags * 13) - oil * 32;
        r += lift * edge;
        g += (lift + underEye * circles * 3) * edge;
        b += (lift - underEye * circles * 4) * edge;
        tint(edits.look.blush, blush * cheek * .58);
        final illuminated =
            math.max(cheek * .45, falloff(u, v, nose, w * .09, h * .22));
        final shaded = unit((u - faceBounds.center.dx).abs() / (w * .48)) *
            edge *
            unit((v - faceBounds.top) / (h * .7));
        final sculpt = highlight * illuminated * 42 - contour * shaded * 37;
        r += sculpt;
        g += sculpt * .94;
        b += sculpt * .9;
      }

      if (inLips && !inTeeth) tint(edits.look.lips, lipstick * .8);
      if (inTeeth) {
        final enamel = unit((value - 105) / 83) * (1 - unit((r - g - 14) / 55));
        final a = toothLight * enamel * .8;
        final white = value + (255 - value) * .55;
        mix(white, white, white, a);
      }
      if (inBrow) tint(0x493335, browColor * .64, preserveLight: .28);

      for (var i = 0; i < eyes.length; i++) {
        final eye = eyeCenters[i], iris = irises[i];
        final eyeWidth = (upper[i].first - upper[i].last).distance;
        final within = eyes[i].contains(px, py);
        if (within) {
          final sclera = unit((value - 88) / 92) *
              (1 - falloff(u, v, iris, eyeWidth * .24, eyeWidth * .24));
          mix(255, 252, 251, eyeLight * sclera * .4);
          final ring = falloff(u, v, iris, eyeWidth * .235, eyeWidth * .235);
          final pupil = falloff(u, v, iris, eyeWidth * .095, eyeWidth * .095);
          tint(0x528591, contacts * ring * (1 - pupil) * .85);
        }
        if (!inEye && !inBrow) {
          final upperShadow =
              falloff(u, v, eye - Offset(0, h * .039), eyeWidth * .68, h * .08);
          tint(edits.look.shadow, eyeShadow * upperShadow * .52);
        }

        if (liner > 0 || lashes > 0) {
          var lineDistance = double.infinity, lashDistance = double.infinity;
          for (var j = 1; j < upper[i].length; j++) {
            final a = upper[i][j - 1], b = upper[i][j];
            lineDistance =
                math.min(lineDistance, distanceToSegment(point, a, b));
            if (lashes > 0) {
              for (var k = 1; k <= 3; k++) {
                final root = Offset.lerp(a, b, k / 4)!;
                final end = root +
                    Offset((root.dx - eye.dx) * .17,
                        -h * (.011 + (k % 2) * .005) * lashes);
                lashDistance =
                    math.min(lashDistance, distanceToSegment(point, root, end));
              }
            }
          }
          final a = liner * unit(1 - lineDistance / math.max(1, h * .01));
          final b = lashes * unit(1 - lashDistance / math.max(.75, h * .003));
          mix(25, 18, 25, math.max(a, b) * .83);
        }
      }

      p
        ..r = r.round().clamp(0, 255)
        ..g = g.round().clamp(0, 255)
        ..b = b.round().clamp(0, 255);
    }
  }
}
