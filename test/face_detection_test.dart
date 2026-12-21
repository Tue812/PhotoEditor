import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumie_editor/features/face_editor/engines/face_detection.dart';
import 'package:lumie_editor/features/face_editor/engines/face_frame.dart';
import 'package:lumie_editor/features/face_editor/engines/face_reshape_engine.dart';

import 'portrait_editor_test.dart' show faceFixture;

FaceMesh meshInFrame(FaceMesh mesh, FaceScanFrame frame, Size size) => [
      for (final p in mesh)
        (frame.axes
                .toLocal(Offset(p.dx * size.width, p.dy * size.height))
                .scale(1 / frame.extent.width, 1 / frame.extent.height)) +
            const Offset(.5, .5),
    ];

FaceMesh rotateMesh(
    FaceMesh landmarks, Size size, Offset center, double angle) {
  final origin = Offset(center.dx * size.width, center.dy * size.height);
  final axis = FaceFrame(origin, math.cos(angle), math.sin(angle));
  return [
    for (final p in landmarks)
      axis
          .toImage(Offset(p.dx * size.width, p.dy * size.height) - origin)
          .scale(1 / size.width, 1 / size.height),
  ];
}

void main() {
  test('a physically rotated scan projects pixel centers back to the source',
      () {
    final image = img.Image(width: 3, height: 2)..setPixelRgb(2, 0, 255, 0, 0);
    final frame = FaceScanFrame.forRect(const Rect.fromLTWH(0, 0, 3, 2),
        tilt: math.pi / 2);
    final prepared = prepareFaceScan((source: image, frame: frame));
    expect((prepared.width, prepared.height), (2, 3));
    // The top right source pixel becomes the top left of this scan.
    expect(prepared.bytes[0], 255);
    final p = frame.toSource(const Offset(.25, 1 / 6));
    expect(p.dx, closeTo(2.5, 1e-8));
    expect(p.dy, closeTo(.5, 1e-8));
  });

  test('a sideways face is recovered and its central landmarks refined',
      () async {
    const size = Size(600, 600);
    final mesh =
        rotateMesh(faceFixture(.5), size, const Offset(.5, .44), math.pi / 2);
    final refined = [...mesh];
    refined[1] += const Offset(.006, -.004);
    final calls = <FaceScanFrame>[];
    final result = await findFaceMeshes(
      imageSize: size,
      detect: (frame) async {
        calls.add(frame);
        if (frame.limit == 512) return [meshInFrame(refined, frame, size)];
        if (frame.axes.angle.abs() < .01) return [];
        return [meshInFrame(mesh, frame, size)];
      },
    );
    expect(calls.first.axes.angle, 0);
    expect(calls[1].axes.angle, closeTo(math.pi / 2, 1e-8));
    expect(calls.last.axes.angle, closeTo(math.pi / 2, 1e-8));
    expect(result.single.length, 478);
    expect((result.single[1] - refined[1]).distance, lessThan(1e-8));
  });

  test('overlapping detail scans recover a second face without duplicates',
      () async {
    const size = Size(1600, 1200);
    FaceMesh smallFace(double x) => [
          for (final p in faceFixture(x))
            Offset(x + (p.dx - x) * .42, .44 + (p.dy - .44) * .42),
        ];
    final left = smallFace(.29), right = smallFace(.71);
    var tiles = 0;
    final result = await findFaceMeshes(
      imageSize: size,
      detect: (frame) async {
        if (frame.limit == 1152) return [meshInFrame(left, frame, size)];
        if (frame.limit == 960) tiles++;
        return [
          for (final mesh in [left, right])
            if ((frame.axes.origin.dx / size.width - mesh[1].dx).abs() <
                frame.extent.width / size.width / 2)
              meshInFrame(mesh, frame, size),
        ];
      },
    );
    expect(tiles, 4);
    expect(result.map((mesh) => mesh.length), [478, 478]);
    expect(result.first[1].dx, closeTo(.29, 1e-8));
    expect(result.last[1].dx, closeTo(.71, 1e-8));
  });

  test('central and eye retouch follows a face rotated by 90 degrees', () {
    const size = 160;
    final source = img.Image(width: size, height: size);
    for (final p in source) {
      p.setRgb(p.x, p.y, (p.x * 5 + p.y * 3) % 256);
    }
    final face = faceFixture(.5);
    final upright = FaceReshapeEngine.apply(
      source: img.Image.from(source),
      faces: [face],
      values: const {'Mắt|Kích cỡ': 1, 'Mũi|Thu nhỏ': 1, 'Môi|Kích cỡ': .8},
    );
    final turned = FaceReshapeEngine.apply(
      source: img.copyRotate(source, angle: 90),
      faces: [
        [for (final p in face) Offset((size - 1) / size - p.dy, p.dx)]
      ],
      values: const {'Mắt|Kích cỡ': 1, 'Mũi|Thu nhỏ': 1, 'Môi|Kích cỡ': .8},
    );
    final restored = img.copyRotate(turned, angle: 270);
    var difference = 0, changed = 0;
    for (final p in upright) {
      difference += (p.b - restored.getPixel(p.x, p.y).b).abs().toInt();
      if (p.b != source.getPixel(p.x, p.y).b) changed++;
    }
    expect(changed, greaterThan(200));
    expect(difference, lessThan(150));
  });

  test('a cancelled scan stops after the current inference', () async {
    var current = true;
    var calls = 0;
    final result = await findFaceMeshes(
      imageSize: const Size(600, 600),
      isCurrent: () => current,
      detect: (_) async {
        calls++;
        current = false;
        return [];
      },
    );
    expect(calls, 1);
    expect(result, isEmpty);
  });
}
