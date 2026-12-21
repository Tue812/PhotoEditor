import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumie_editor/features/adjustments/adjustment_settings.dart';
import 'package:lumie_editor/features/background_editor/background_settings.dart';
import 'package:lumie_editor/features/portrait_editor/portrait_render.dart';
import 'package:lumie_editor/features/portrait_editor/portrait_settings.dart';
import 'package:lumie_editor/features/removal_editor/inpainting.dart';
import 'package:lumie_editor/features/removal_editor/object_removal.dart';
import 'package:lumie_editor/features/removal_editor/removal_selection.dart';

PersonMask _people({bool touch = false}) {
  const width = 80, height = 50;
  return PersonMask.fromOpacity(
      Float32List.fromList([
        for (var y = 0; y < height; y++)
          for (var x = 0; x < width; x++)
            if ((y >= 14 && y < 42 && x >= 10 && x < 24) ||
                (y >= 9 && y < 35 && x >= 50 && x < 66) ||
                (touch && y == 25 && x >= 24 && x < 50))
              1
            else
              0,
      ]),
      width,
      height);
}

const _faces = [Offset(.20, .35), Offset(.72, .30)];

void main() {
  test('brush strokes remove an object and preserve pixels outside the mask',
      () {
    final image = img.Image(width: 90, height: 60)
      ..clear(img.ColorRgb8(48, 112, 181));
    img.fillRect(image,
        x1: 39, y1: 26, x2: 51, y2: 34, color: img.ColorRgb8(234, 21, 17));
    const selection = RemovalSelection([
      RemovalStroke([Offset(.43, .5), Offset(.57, .5)], .20, add: true),
      RemovalStroke([Offset(.50, .5)], .05, add: false),
    ]);
    final overlay =
        previewRemoval((size: (width: 90, height: 60), selection: selection));
    final guide = img.decodePng(overlay.bytes!)!;
    expect(guide.getPixel(41, 30).a, greaterThan(0));
    expect(guide.getPixel(45, 30).a, 0);
    expect(overlay.coversImage, isFalse);

    final restored = removeObjects(img.Image.from(image), null, [
      RemovalSelection([selection.marks.first])
    ]);
    expect(restored.image.getPixel(40, 30).b, 181);
    expect(restored.image.getPixel(45, 30).b, 181);
    expect(restored.image.getPixel(5, 30).b, 181);

    final refined = removeObjects(image, null, [selection]).image;
    expect(refined.getPixel(40, 30).b, greaterThan(120));
    expect(refined.getPixel(45, 30).r, 234);
  });

  test('an empty selection or a completely covered picture cannot fill', () {
    final image = img.Image(width: 12, height: 12)
      ..clear(img.ColorRgb8(28, 108, 184));
    const covered = RemovalSelection([
      RemovalStroke([Offset(.5, .5)], 2, add: true),
    ]);
    final overlay =
        previewRemoval((size: (width: 12, height: 12), selection: covered));
    expect(overlay.coversImage, isTrue);
    expect(removeObjects(image, null, [covered]).image.getPixel(6, 6).b, 184);
    expect(
        previewRemoval((
          size: (width: 12, height: 12),
          selection: const RemovalSelection([]),
        )).bytes,
        isNull);
  });

  test('the tapped person is removed without changing the main subject', () {
    final mask = _people();
    final selection =
        pickPersonForRemoval((mask: mask, point: _faces.last, faces: _faces))
            .selection!;
    expect(selection.mask.sample(.20, .35), 0);
    expect(selection.mask.sample(.72, .30), greaterThan(.9));
    final image = img.Image(width: mask.width, height: mask.height)
      ..clear(img.ColorRgb8(120, 173, 206));
    img.fillRect(image,
        x1: 10, y1: 14, x2: 23, y2: 41, color: img.ColorRgb8(47, 52, 55));
    img.fillRect(image,
        x1: 50, y1: 9, x2: 65, y2: 34, color: img.ColorRgb8(222, 50, 22));
    final removals = [
      RemovalSelection([selection])
    ];
    final output = renderEditorColors((
      photo: (
        image: img.Image.from(image),
        adjustments: const AdjustmentSettings(),
        preset: null,
        mask: mask,
        background: const BackgroundSettings(mode: BackgroundMode.transparent),
      ),
      portrait: (landmarks: [], edits: const PortraitEdits(), smoothing: 0),
      removals: removals,
    ));
    expect(output.getPixel(57, 16).a, 0);
    expect(output.getPixel(16, 20).a, 255);

    final preview = img.decodeImage(renderEditorPreview((
      photo: (
        bytes: img.encodePng(image),
        adjustments: const AdjustmentSettings(),
        preset: null,
        mask: mask,
        background: const BackgroundSettings(),
      ),
      portrait: (landmarks: [], edits: const PortraitEdits(), smoothing: 0),
      removals: removals,
    )))!;
    expect(preview.getPixel(57, 16).b, closeTo(206, 6));
    expect(preview.getPixel(16, 20).r, closeTo(47, 6));
  });

  test('AI receives the masked crop and only selected pixels are replaced', () {
    final image = img.Image(width: 96, height: 64, numChannels: 4);
    for (final pixel in image) {
      pixel.setRgba(30 + pixel.x, 80 + pixel.y, 178, 210);
    }
    const selection = RemovalSelection([
      RemovalStroke([Offset(.16, .68), Offset(.28, .68)], .18, add: true),
      RemovalStroke([Offset(.24, .68)], .045, add: false),
    ]);
    final request = prepareInpainting(image, selection);
    final plane = inpaintingSide * inpaintingSide;
    final x =
        ((.16 - request.bounds.left) / request.bounds.width * inpaintingSide)
            .floor();
    final y =
        ((.68 - request.bounds.top) / request.bounds.height * inpaintingSide)
            .floor();
    final object = y * inpaintingSide + x;
    expect(request.tensor[object], 0);
    expect(request.tensor[object + 3 * plane], 1);
    expect(request.tensor[0], greaterThan(0));
    expect(request.tensor[3 * plane], 0);

    final patch = encodeInpainting((
      bounds: request.bounds,
      rgb: Float32List(plane * 3)
        ..fillRange(0, plane, .9)
        ..fillRange(plane, 2 * plane, .6)
        ..fillRange(2 * plane, 3 * plane, .2),
    ));
    final committed = RemovalSelection(selection.marks, patch: patch);
    final mask = rasterizeSelection(selection, image.width, image.height);
    final rendered =
        removeObjects(img.Image.from(image), null, [committed]).image;
    for (final pixel in rendered) {
      final i = pixel.y * image.width + pixel.x;
      final original = image.getPixel(pixel.x, pixel.y);
      expect(pixel.a, original.a);
      if (mask[i] == 0) {
        expect(
            [pixel.r, pixel.g, pixel.b], [original.r, original.g, original.b]);
      } else {
        expect(pixel.r, 229);
        expect(pixel.g, 153);
        expect(pixel.b, 51);
      }
    }
  });

  test('people with touching outlines require a manual selection', () {
    final result = pickPersonForRemoval((
      mask: _people(touch: true),
      point: _faces.last,
      faces: _faces,
    ));
    expect(result.overlapping, isTrue);
    expect(result.selection, isNull);
  });
}
