import 'dart:math' as math;
import 'dart:ui';

import 'dart:typed_data';
import 'package:flutter/rendering.dart' show Matrix4, MatrixUtils;
import 'package:image/image.dart' as img;

typedef PhotoSize = ({int width, int height});

const unitCorners = [
  Offset.zero,
  Offset(1, 0),
  Offset(1, 1),
  Offset(0, 1),
];

img.Image decodePhoto(Uint8List bytes) {
  final image = img.decodeImage(bytes);
  if (image == null) throw const FormatException('Unsupported image');
  return image.exif.imageIfd.hasOrientation
      ? img.bakeOrientation(image)
      : image;
}

/// An inverse map from the output rectangle to a quadrilateral in the source.
class GeometryEdit {
  GeometryEdit._(this.input, this.output, this.inverse,
      {this.introducesTransparency = false, this.resizes = false})
      : forward = Matrix4.inverted(inverse);

  factory GeometryEdit.crop(PhotoSize input, Rect region,
      {int? ratioWidth, int? ratioHeight}) {
    var width = (region.width * input.width).round().clamp(1, input.width);
    var height = (region.height * input.height).round().clamp(1, input.height);
    if (ratioWidth != null && ratioHeight != null) {
      final units = math.min(
        (region.width * input.width / ratioWidth + 1e-8).floor(),
        (region.height * input.height / ratioHeight + 1e-8).floor(),
      );
      if (units == 0) {
        return GeometryEdit._(
          input,
          (width: ratioWidth, height: ratioHeight),
          Matrix4.diagonal3Values(
            region.width * input.width / ratioWidth,
            region.height * input.height / ratioHeight,
            1,
          )
            ..setEntry(0, 3, region.left * input.width)
            ..setEntry(1, 3, region.top * input.height),
        );
      }
      width = units * ratioWidth;
      height = units * ratioHeight;
    }
    final left = (region.center.dx * input.width - width / 2)
        .round()
        .clamp(0, input.width - width);
    final top = (region.center.dy * input.height - height / 2)
        .round()
        .clamp(0, input.height - height);
    return GeometryEdit._(
      input,
      (width: width, height: height),
      Matrix4.translationValues(left.toDouble(), top.toDouble(), 0),
    );
  }

  factory GeometryEdit.rotate(PhotoSize input, int degrees) {
    final angle = degrees * math.pi / 180;
    final cos =
        degrees % 90 == 0 ? math.cos(angle).roundToDouble() : math.cos(angle);
    final sin =
        degrees % 90 == 0 ? math.sin(angle).roundToDouble() : math.sin(angle);
    final width = (input.width * cos.abs() + input.height * sin.abs()).ceil();
    final height = (input.width * sin.abs() + input.height * cos.abs()).ceil();
    final inverse = Matrix4.identity()
      ..setEntry(0, 0, cos)
      ..setEntry(0, 1, sin)
      ..setEntry(1, 0, -sin)
      ..setEntry(1, 1, cos)
      ..setEntry(0, 3, (input.width - cos * width - sin * height) / 2)
      ..setEntry(1, 3, (input.height + sin * width - cos * height) / 2);
    return GeometryEdit._(input, (width: width, height: height), inverse,
        introducesTransparency: degrees % 90 != 0);
  }

  factory GeometryEdit.flip(PhotoSize input,
      {required bool horizontal, required bool vertical}) {
    return GeometryEdit._(
      input,
      input,
      Matrix4.diagonal3Values(horizontal ? -1 : 1, vertical ? -1 : 1, 1)
        ..setEntry(0, 3, horizontal ? input.width.toDouble() : 0)
        ..setEntry(1, 3, vertical ? input.height.toDouble() : 0),
    );
  }

  factory GeometryEdit.resize(PhotoSize input, PhotoSize output) =>
      GeometryEdit._(
        input,
        output,
        Matrix4.diagonal3Values(
          input.width / output.width,
          input.height / output.height,
          1,
        ),
        resizes: true,
      );

  factory GeometryEdit.perspective(PhotoSize input, List<Offset> corners) {
    if (corners.length != 4) {
      throw ArgumentError.value(corners, 'corners', 'Expected four corners');
    }
    final points = corners.map(input.point).toList();
    final a = points[0], b = points[1], c = points[2], d = points[3];
    final width =
        math.max(1, math.max((b - a).distance, (c - d).distance).round());
    final height =
        math.max(1, math.max((d - a).distance, (c - b).distance).round());
    final delta = a - b + c - d;
    final bc = b - c;
    final dc = d - c;
    final determinant = bc.dx * dc.dy - dc.dx * bc.dy;
    final g = (delta.dx * dc.dy - dc.dx * delta.dy) / determinant;
    final h = (bc.dx * delta.dy - delta.dx * bc.dy) / determinant;
    final inverse = Matrix4.identity()
      ..setEntry(0, 0, ((1 + g) * b.dx - a.dx) / width)
      ..setEntry(1, 0, ((1 + g) * b.dy - a.dy) / width)
      ..setEntry(0, 1, ((1 + h) * d.dx - a.dx) / height)
      ..setEntry(1, 1, ((1 + h) * d.dy - a.dy) / height)
      ..setEntry(0, 3, a.dx)
      ..setEntry(1, 3, a.dy)
      ..setEntry(3, 0, g / width)
      ..setEntry(3, 1, h / height);
    return GeometryEdit._(input, (width: width, height: height), inverse);
  }

  final PhotoSize input;
  final PhotoSize output;
  final Matrix4 inverse;
  final Matrix4 forward;
  final bool introducesTransparency;
  final bool resizes;

  Offset sourcePoint(Offset point) =>
      MatrixUtils.transformPoint(inverse, point);

  img.Image render(img.Image source) {
    assert(source.width == input.width && source.height == input.height);
    if (resizes) {
      return img.copyResize(source,
          width: output.width,
          height: output.height,
          interpolation: img.Interpolation.linear);
    }
    final destination = img.Image(
      width: output.width,
      height: output.height,
      numChannels: source.numChannels == 4 || introducesTransparency ? 4 : 3,
    );
    for (final pixel in destination) {
      final p = sourcePoint(Offset(pixel.x + .5, pixel.y + .5));
      if (p.dx < 0 || p.dy < 0 || p.dx >= input.width || p.dy >= input.height) {
        continue;
      }
      pixel.set(source.getPixelInterpolate(
        (p.dx - .5).clamp(0.0, input.width - 1.0),
        (p.dy - .5).clamp(0.0, input.height - 1.0),
        interpolation: img.Interpolation.linear,
      ));
    }
    return destination;
  }
}

extension GeometryPhotoSize on PhotoSize {
  Size get logicalSize => Size(width.toDouble(), height.toDouble());
  Offset point(Offset normalized) =>
      Offset(normalized.dx * width, normalized.dy * height);
  Offset normalize(Offset point) => Offset(point.dx / width, point.dy / height);
}

img.Image renderGeometry(
    ({img.Image image, List<GeometryEdit> edits}) request) {
  var image = request.image;
  for (final edit in request.edits) {
    image = edit.render(image);
  }
  return image;
}
