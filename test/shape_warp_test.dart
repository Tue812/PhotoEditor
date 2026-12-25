import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumie_editor/features/background_editor/background_settings.dart';
import 'package:lumie_editor/features/portrait_editor/portrait_panel.dart';
import 'package:lumie_editor/features/portrait_editor/portrait_render.dart';
import 'package:lumie_editor/features/portrait_editor/portrait_settings.dart';
import 'package:lumie_editor/features/portrait_editor/shape_warp.dart';

void main() {
  img.Image grid() {
    final image = img.Image(width: 201, height: 101, numChannels: 4);
    for (final p in image) {
      p.setRgba(p.x, p.y, 0, p.x);
    }
    return image;
  }

  ShapeStroke stroke(double x, double y, {bool shrink = false}) =>
      ShapeStroke([const Offset(.5, .5), Offset(x, y)], .25, shrink, 201 / 101);

  test(
      'Drag moves pixels and mask together without a face or changes outside the brush',
      () {
    final image = grid();
    final shapes = [stroke(120.5 / 201, .5)];
    final settings = PortraitEdits(shapes: shapes).withBody('body.legs', 0);
    final result = applyPortrait(
        image,
        PersonMask.fromOpacity(
            Float32List.fromList([for (final p in image) p.x / 200]), 201, 101),
        (landmarks: [], edits: settings, smoothing: 0));
    final p = result.image.getPixel(120, 50);
    expect(p.r, closeTo(100, 1));
    expect(p.a, closeTo(100, 1));
    expect(result.mask!.opacity[50 * 201 + 120], closeTo(.5, .001));
    expect(result.image.getPixel(120, 80).r, 120);
    expect(image.getPixel(120, 50).r, 120);
    expect(settings.copyWith(shapes: const []).renders, isFalse);
  });
  test('Diagonal pull follows the swipe direction', () {
    final p =
        warpPhoto(grid(), [stroke(85.5 / 201, 65.5 / 101)]).getPixel(85, 65);
    expect(p.r, closeTo(100, 1));
    expect(p.g, closeTo(50, 1));
  });
  test(
      'Shrink fixes the center and pulls both sides inward with swipe distance',
      () {
    final a = warpPhoto(grid(), [stroke(.53, .5, shrink: true)]);
    final b = warpPhoto(grid(), [stroke(.7, .5, shrink: true)]);
    expect(b.getPixel(100, 50).r, 100);
    expect(b.getPixel(110, 50).r, greaterThan(a.getPixel(110, 50).r));
    expect(b.getPixel(90, 50).r, lessThan(a.getPixel(90, 50).r));
    expect(b.getPixel(130, 50).r, 130);
  });
  testWidgets('Shape tool opens in beauty without face detection',
      (tester) async {
    var shape = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 320,
                height: 100,
                child: StatefulBuilder(
                    builder: (context, update) => PortraitPanel(
                          section: shape
                              ? PortraitSection.shape
                              : PortraitSection.skin,
                          edits: const PortraitEdits(),
                          faceCount: 0,
                          selectedFace: 0,
                          detecting: false,
                          hasSubject: false,
                          onDetect: () {},
                          onFaceSelected: (_) {},
                          onChanged: (_) {},
                          onGestureStart: () {},
                          onGestureEnd: () {},
                          onShape: () => update(() => shape = true),
                          onBeautyChanged: (_) => update(() => shape = false),
                          shapeControls: const Text('Kéo'),
                        ))))));
    await tester.tap(find.text('Điều chỉnh hình dáng'));
    await tester.pumpAndSettle();
    expect(find.text('Kéo'), findsOneWidget);
    await tester.tap(find.text('Da'));
    await tester.pumpAndSettle();
    expect(find.text('Nhận diện khuôn mặt'), findsOneWidget);
  });
}
