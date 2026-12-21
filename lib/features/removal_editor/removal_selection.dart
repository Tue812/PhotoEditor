import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;

import '../background_editor/background_settings.dart';
import '../geometry_editor/geometry_edit.dart' show PhotoSize;

enum RemovalTool { brush, person, subtract }

sealed class RemovalMark {
  const RemovalMark();
}

class RemovalStroke extends RemovalMark {
  const RemovalStroke(this.points, this.diameter, {required this.add});

  final List<Offset> points;
  final double diameter;
  final bool add;
}

class RemovalPerson extends RemovalMark {
  const RemovalPerson(this.mask);

  final PersonMask mask;
}

class RemovalSelection {
  const RemovalSelection(this.marks, {this.patch});

  final List<RemovalMark> marks;
  final RemovalPatch? patch;
}

class RemovalPatch {
  const RemovalPatch(this.bounds, this.png);

  final Rect bounds;
  final Uint8List png;
}

typedef RemovalOverlay = ({Uint8List? bytes, bool coversImage});

RemovalOverlay previewRemoval(
    ({PhotoSize size, RemovalSelection selection}) request) {
  final size = request.size;
  final (width: width, height: height) = removalMaskSize(size);
  final mask = rasterizeSelection(request.selection, width, height);
  var covered = 0;
  final overlay = img.Image(width: width, height: height, numChannels: 4);
  for (final p in overlay) {
    final alpha = mask[p.y * width + p.x];
    if (alpha != 0) covered++;
    p.setRgba(255, 84, 130, alpha * 128 ~/ 255);
  }
  return (
    bytes: covered == 0 ? null : img.encodePng(overlay, level: 1),
    coversImage: covered == width * height,
  );
}

PhotoSize removalMaskSize(PhotoSize size) {
  final scale = math.min(1.0, 540 / math.max(size.width, size.height));
  return (
    width: math.max(1, (size.width * scale).round()),
    height: math.max(1, (size.height * scale).round()),
  );
}

Uint8List rasterizeSelection(
    RemovalSelection selection, int width, int height) {
  final raster = img.Image(width: width, height: height, numChannels: 1);
  for (final mark in selection.marks) {
    switch (mark) {
      case RemovalStroke():
        final thickness =
            math.max(2.0, mark.diameter * math.min(width, height));
        final color =
            mark.add ? img.ColorRgb8(255, 255, 255) : img.ColorRgb8(0, 0, 0);
        for (final (index, p) in mark.points.indexed) {
          final x = (p.dx * width).floor().clamp(0, width - 1);
          final y = (p.dy * height).floor().clamp(0, height - 1);
          img.fillCircle(raster,
              x: x, y: y, radius: (thickness / 2).round(), color: color);
          if (index == 0) continue;
          final previous = mark.points[index - 1];
          img.drawLine(raster,
              x1: (previous.dx * width).floor().clamp(0, width - 1),
              y1: (previous.dy * height).floor().clamp(0, height - 1),
              x2: x,
              y2: y,
              color: color,
              thickness: thickness);
        }
      case RemovalPerson():
        for (final p in raster) {
          final coverage =
              mark.mask.sample((p.x + .5) / width, (p.y + .5) / height);
          if (coverage >= .32) p.r = 255;
        }
    }
  }
  return raster.getBytes();
}

/// Selects one connected silhouette. A component with several visible faces
/// must be refined with the brush, since a semantic mask cannot split them.
({RemovalPerson? selection, bool overlapping}) pickPersonForRemoval(
    ({
      PersonMask mask,
      Offset point,
      List<Offset> faces,
    }) request) {
  final mask = request.mask;
  final w = mask.width, h = mask.height;
  int cell(Offset point) =>
      (point.dy * h).floor().clamp(0, h - 1) * w +
      (point.dx * w).floor().clamp(0, w - 1);
  final seed = cell(request.point);
  if (mask.opacity[seed] < .5) return (selection: null, overlapping: false);
  final selected = Float32List(w * h);
  final queue = Int32List(w * h);
  var next = 0, end = 1;
  selected[seed] = mask.opacity[seed];
  queue[0] = seed;
  void visit(int i) {
    if (selected[i] != 0 || mask.opacity[i] < .48) return;
    selected[i] = mask.opacity[i];
    queue[end++] = i;
  }

  while (next < end) {
    final index = queue[next++];
    final x = index % w;
    if (x > 0) visit(index - 1);
    if (x + 1 < w) visit(index + 1);
    if (index >= w) visit(index - w);
    if (index + w < selected.length) visit(index + w);
  }

  final faceCount =
      request.faces.where((point) => selected[cell(point)] != 0).length;
  if (faceCount > 1) return (selection: null, overlapping: true);

  // Pick up soft clothing/hair edges and a thin margin so the inpaint does not
  // leave an outline of the removed person behind.
  final expanded = Float32List.fromList(selected);
  for (var j = 0; j < end; j++) {
    final index = queue[j], x = index % w, y = index ~/ w;
    for (var dy = math.max(-1, -y); dy <= math.min(1, h - 1 - y); dy++) {
      for (var dx = math.max(-1, -x); dx <= math.min(1, w - 1 - x); dx++) {
        final i = index + dy * w + dx;
        if (selected[i] == 0 && mask.opacity[i] >= .48) continue;
        expanded[i] = math.max(.48, selected[i]);
      }
    }
  }
  return (
    selection: RemovalPerson(PersonMask.fromOpacity(expanded, w, h)),
    overlapping: false
  );
}
