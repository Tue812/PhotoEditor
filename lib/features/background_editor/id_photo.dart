import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/rendering.dart' show MatrixUtils;

import '../geometry_editor/geometry_edit.dart';
import 'background_settings.dart';

List<GeometryEdit>? frameIdPhoto({
  required PhotoSize source,
  required PhotoSize edited,
  required List<GeometryEdit> edits,
  required PersonMask mask,
  required IdPhotoSize format,
  List<Offset>? face,
}) {
  Offset? project(Offset point) {
    var location = source.point(point);
    for (final edit in edits) {
      location = MatrixUtils.transformPoint(edit.forward, location);
      if (!(Offset.zero & edit.output.logicalSize).contains(location)) {
        return null;
      }
    }
    return location;
  }

  Rect? subject;
  final stride = math.max(1, math.max(mask.width, mask.height) ~/ 180);
  for (var y = 0; y < mask.height; y += stride) {
    for (var x = 0; x < mask.width; x += stride) {
      if (mask.opacity[y * mask.width + x] < .65) continue;
      final location =
          project(Offset((x + .5) / mask.width, (y + .5) / mask.height));
      if (location == null) continue;
      final point = Rect.fromPoints(location, location);
      subject = subject?.expandToInclude(point) ?? point;
    }
  }
  if (subject == null || subject.isEmpty) return null;

  final top = face != null && face.length > 152 ? project(face[10]) : null;
  final chin = face != null && face.length > 152 ? project(face[152]) : null;
  final faceHeight = top == null || chin == null ? 0.0 : (top - chin).distance;
  final ratio = format.ratioWidth / format.ratioHeight;
  final maxHeight = math.min(edited.height.toDouble(), edited.width / ratio);
  final targetHeight = faceHeight > 0
      ? faceHeight * 2.1
      : math.max(subject.width * 1.18 / ratio, subject.height * .6);
  final height = targetHeight.clamp(math.min(2.0, maxHeight), maxHeight);
  final width = height * ratio;
  final x =
      top != null && chin != null ? (top.dx + chin.dx) / 2 : subject.center.dx;
  final left = (x - width / 2).clamp(0.0, math.max(0.0, edited.width - width));
  final upper = ((top?.dy ?? subject.top) - height * .13)
      .clamp(0.0, math.max(0.0, edited.height - height));
  final crop = GeometryEdit.crop(
    edited,
    Rect.fromLTWH(left / edited.width, upper / edited.height,
        width / edited.width, height / edited.height),
    ratioWidth: format.ratioWidth,
    ratioHeight: format.ratioHeight,
  );
  return [
    crop,
    GeometryEdit.resize(
        crop.output, (width: format.width, height: format.height)),
  ];
}
