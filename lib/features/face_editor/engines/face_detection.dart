import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:image/image.dart' as img;

import '../../geometry_editor/geometry_edit.dart' show decodePhoto;
import 'face_frame.dart';
import 'face_reshape_engine.dart';

typedef FaceMesh = List<Offset>;

img.Image decodeFaceSource(Uint8List bytes) {
  final image = decodePhoto(bytes);
  final scale = math.min(1.0, 1920 / math.max(image.width, image.height));
  if (scale == 1) return image;
  return img.copyResize(image,
      width: math.max(1, (image.width * scale).round()),
      height: math.max(1, (image.height * scale).round()),
      interpolation: img.Interpolation.average);
}

/// Maps an inference image back to the EXIF-oriented source.
class FaceScanFrame {
  const FaceScanFrame(this.axes, this.extent, {required this.limit});

  factory FaceScanFrame.forRect(Rect rect,
      {double tilt = 0, int limit = 1152}) {
    final axes = FaceFrame(rect.center, math.cos(tilt), math.sin(tilt));
    final extent = axes.localBounds([
      rect.topLeft,
      rect.topRight,
      rect.bottomRight,
      rect.bottomLeft,
    ]).size;
    return FaceScanFrame(axes, extent, limit: limit);
  }

  final FaceFrame axes;
  final Size extent;
  final int limit;

  Offset toSource(Offset normalized) => axes.toImage(
        Offset((normalized.dx - .5) * extent.width,
            (normalized.dy - .5) * extent.height),
      );
}

typedef FaceScanPixels = ({Uint8List bytes, int width, int height});

FaceScanPixels prepareFaceScan(
    ({img.Image source, FaceScanFrame frame}) request) {
  final source = request.source;
  final frame = request.frame;
  final longest = math.max(frame.extent.width, frame.extent.height);
  final scale = math.min(frame.limit <= 512 ? 2.0 : 1.0, frame.limit / longest);
  final width = math.max(1, (frame.extent.width * scale).round());
  final height = math.max(1, (frame.extent.height * scale).round());
  if (frame.axes.angle.abs() < 1e-6) {
    final crop = Rect.fromCenter(
        center: frame.axes.origin,
        width: frame.extent.width,
        height: frame.extent.height);
    if (crop ==
        Rect.fromLTWH(
            0, 0, source.width.toDouble(), source.height.toDouble())) {
      final resized = width == source.width && height == source.height
          ? source
          : img.copyResize(source,
              width: width,
              height: height,
              interpolation: img.Interpolation.average);
      return (
        bytes: resized.getBytes(order: img.ChannelOrder.rgba),
        width: width,
        height: height
      );
    }
  }
  final output = img.Image(width: width, height: height);
  for (final pixel in output) {
    final p =
        frame.toSource(Offset((pixel.x + .5) / width, (pixel.y + .5) / height));
    if (p.dx < 0 || p.dy < 0 || p.dx > source.width || p.dy > source.height) {
      pixel.setRgb(32, 32, 32);
      continue;
    }
    pixel.set(source.getPixelInterpolate(
      (p.dx - .5).clamp(0.0, source.width - 1.0),
      (p.dy - .5).clamp(0.0, source.height - 1.0),
      interpolation: img.Interpolation.linear,
    ));
  }
  return (
    bytes: output.getBytes(order: img.ChannelOrder.rgba),
    width: width,
    height: height
  );
}

/// Run a broad scan, recover rotated or small faces, then refine each mesh with
/// a head-aligned crop. The inference callback supplies normalized model points.
Future<List<FaceMesh>> findFaceMeshes({
  required Size imageSize,
  required Future<List<FaceMesh>> Function(FaceScanFrame frame) detect,
  bool Function()? isCurrent,
  int maximumFaces = 5,
}) async {
  final full = Offset.zero & imageSize;
  final faces = <_FaceCandidate>[];

  Future<List<_FaceCandidate>> scan(FaceScanFrame frame) async {
    if (isCurrent?.call() == false) return const [];
    final detected = await detect(frame);
    final candidates = <_FaceCandidate>[];
    for (final mesh in detected) {
      if (mesh.length < 468 || mesh.any((p) => !p.isFinite)) continue;
      final anchor = mesh[1];
      if (!(Offset.zero & const Size(1, 1)).contains(anchor)) continue;
      final candidate =
          _FaceCandidate.fromMesh(mesh.map(frame.toSource).toList());
      if (candidate.isUsable(imageSize)) candidates.add(candidate);
    }
    return candidates;
  }

  void merge(List<_FaceCandidate> candidates) {
    for (final face in candidates) {
      if (faces.length == maximumFaces) break;
      if (!faces.any(face.matches)) faces.add(face);
    }
  }

  merge(await scan(FaceScanFrame.forRect(full)));
  if (faces.isEmpty) {
    for (final angle in [
      math.pi / 2,
      -math.pi / 2,
      math.pi,
      math.pi / 5,
      -math.pi / 5
    ]) {
      merge(await scan(FaceScanFrame.forRect(full, tilt: angle, limit: 960)));
      if (faces.isNotEmpty || isCurrent?.call() == false) break;
    }
  }

  final shortest = math.min(full.width, full.height);
  if (shortest >= 400 &&
      faces.length < maximumFaces &&
      (faces.length != 1 || faces.first.bounds.longestSide < shortest * .44)) {
    // Overlap the tiles so a face on the former midpoint keeps its contour.
    final width = full.width * .64, height = full.height * .64;
    for (final x in [0.0, full.width - width]) {
      for (final y in [0.0, full.height - height]) {
        merge(await scan(FaceScanFrame.forRect(
            Rect.fromLTWH(x, y, width, height),
            limit: 960)));
        if (faces.length == maximumFaces) break;
      }
      if (faces.length == maximumFaces || isCurrent?.call() == false) break;
    }
  }

  for (var index = 0; index < faces.length; index++) {
    if (isCurrent?.call() == false) return const [];
    final initial = faces[index];
    final axes = FaceFrame.fromLandmarks(initial.points);
    final local = axes.localBounds(
        FaceReshapeEngine.faceOutline.map((i) => initial.points[i]));
    final side = math.max(32.0, local.longestSide * 1.72);
    final crop = FaceScanFrame(
      FaceFrame(axes.toImage(local.center), axes.cos, axes.sin),
      Size.square(side),
      limit: 512,
    );
    final refined = await scan(crop);
    var bestDistance = double.infinity;
    for (final candidate in refined) {
      if (!initial.matches(candidate)) continue;
      final areaRatio = candidate.bounds.size.width *
          candidate.bounds.size.height /
          (initial.bounds.width * initial.bounds.height);
      if (areaRatio < .60 || areaRatio > 1.70) continue;
      final distance =
          (initial.points[1] - candidate.points[1]).distanceSquared;
      if (distance >= bestDistance) continue;
      bestDistance = distance;
      faces[index] = candidate;
    }
  }

  if (isCurrent?.call() == false) return const [];
  faces.sort((a, b) => a.points[1].dx.compareTo(b.points[1].dx));
  return [
    for (final face in faces)
      [
        for (final p in face.points)
          Offset(p.dx / imageSize.width, p.dy / imageSize.height)
      ],
  ];
}

class _FaceCandidate {
  _FaceCandidate.fromMesh(this.points) {
    final outline = FaceReshapeEngine.faceOutline.map((i) => points[i]);
    bounds = Rect.fromLTRB(
      outline.map((p) => p.dx).reduce(math.min),
      outline.map((p) => p.dy).reduce(math.min),
      outline.map((p) => p.dx).reduce(math.max),
      outline.map((p) => p.dy).reduce(math.max),
    );
  }

  final FaceMesh points;
  late final Rect bounds;

  bool isUsable(Size size) {
    if (bounds.shortestSide < 7 || bounds.longestSide < 14) return false;
    final intersection = bounds.intersect(Offset.zero & size);
    if (intersection.isEmpty ||
        intersection.width * intersection.height <
            bounds.width * bounds.height * .45) {
      return false;
    }
    final margin = bounds.inflate(bounds.shortestSide * .16);
    // Missing or implausible core anchors make a mesh unsuitable for retouch.
    return [1, 33, 61, 133, 152, 263, 291, 362]
            .every((i) => margin.contains(points[i])) &&
        (points[10] - points[152]).distance > bounds.shortestSide * .32 &&
        (points[33] - points[263]).distance > bounds.shortestSide * .22 &&
        (points[61] - points[291]).distance > bounds.shortestSide * .07;
  }

  bool matches(_FaceCandidate other) {
    final common = bounds.intersect(other.bounds);
    if (common.isEmpty) return false;
    final smallest = math.min(
        bounds.width * bounds.height, other.bounds.width * other.bounds.height);
    final anchorDistance = (points[1] - other.points[1]).distance;
    final tolerance =
        math.min(bounds.shortestSide, other.bounds.shortestSide) * .34;
    return common.width * common.height > smallest * .40 &&
        anchorDistance < tolerance;
  }
}
