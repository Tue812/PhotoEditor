import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumie_editor/features/geometry_editor/geometry_edit.dart';
import 'package:lumie_editor/features/geometry_editor/geometry_page.dart';
import 'package:lumie_editor/features/geometry_editor/geometry_preview.dart';

void main() {
  const size = (width: 8, height: 6);

  test('geometry dimensions follow the EXIF orientation', () {
    final jpeg = img.Image(width: 8, height: 6);
    jpeg.exif.imageIfd.orientation = 6;
    final oriented = decodePhoto(img.encodeJpg(jpeg));
    expect((oriented.width, oriented.height), (6, 8));
  });

  test('crop preserves the selected pixels and ratio', () {
    final image = img.Image(width: 8, height: 6);
    image.setPixelRgb(1, 0, 255, 0, 0);
    final crop = GeometryEdit.crop(size, const Rect.fromLTRB(.125, 0, .875, 1),
        ratioWidth: 1, ratioHeight: 1);
    final result = crop.render(image);
    expect(crop.output, (width: 6, height: 6));
    expect(result.getPixel(0, 0).r, 255);
  });

  test('rotation, flip, and resize apply in order', () {
    final image = img.Image(width: 8, height: 6);
    image.setPixelRgb(0, 0, 255, 0, 0);
    final rotate = GeometryEdit.rotate(size, 90);
    final flip =
        GeometryEdit.flip(rotate.output, horizontal: true, vertical: true);
    final resize = GeometryEdit.resize(flip.output, (width: 12, height: 20));
    final flipped = renderGeometry((image: image, edits: [rotate, flip]));
    expect(rotate.output, (width: 6, height: 8));
    expect(flipped.getPixel(0, 7).r, 255);
    final resized = resize.render(flipped);
    expect((resized.width, resized.height), (12, 20));
  });

  test('fine rotation keeps transparent corners and opaque image content', () {
    final image = img.Image(width: 8, height: 6)
      ..clear(img.ColorRgb8(255, 0, 0));
    final result = GeometryEdit.rotate(size, -30).render(image);
    expect(result.getPixel(0, 0).a, 0);
    expect(result.getPixel(result.width ~/ 2, result.height ~/ 2).a, 255);
  });

  test('perspective maps all four output corners to the selected quadrilateral',
      () {
    const corners = [
      Offset(.2, .15),
      Offset(.85, .05),
      Offset(.95, .8),
      Offset(.05, .9)
    ];
    final edit = GeometryEdit.perspective(size, corners);
    for (var i = 0; i < corners.length; i++) {
      final mapped = edit.sourcePoint(edit.output.point(unitCorners[i]));
      expect((mapped - size.point(corners[i])).distance, lessThan(1e-8));
    }
  });

  testWidgets('preview clips the crop before rotating it', (tester) async {
    const sourceSize = (width: 100, height: 100);
    final crop =
        GeometryEdit.crop(sourceSize, const Rect.fromLTWH(0, 0, .5, 1));
    final rotate = GeometryEdit.rotate(crop.output, 90);
    final boundary = GlobalKey();
    await tester.pumpWidget(Center(
      child: RepaintBoundary(
        key: boundary,
        child: SizedBox(
          width: 100,
          height: 50,
          child: GeometryPreview(
            sourceSize: sourceSize,
            edits: [crop, rotate],
            child: const Row(textDirection: TextDirection.ltr, children: [
              Expanded(
                  child: ColoredBox(
                      color: Color(0xffff0000), child: SizedBox.expand())),
              Expanded(
                  child: ColoredBox(
                      color: Color(0xff0000ff), child: SizedBox.expand())),
            ]),
          ),
        ),
      ),
    ));
    final image = await tester.runAsync(() async {
      final rendered = await (boundary.currentContext!.findRenderObject()!
              as RenderRepaintBoundary)
          .toImage();
      try {
        return await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
      } finally {
        rendered.dispose();
      }
    });
    expect(image!.getUint32((25 * 100 + 50) * 4), 0xff0000ff);
    expect(image.getUint32((49 * 100 + 50) * 4), 0xff0000ff);
  });

  testWidgets('ratio tool shows and applies exact portrait dimensions',
      (tester) async {
    GeometryEdit? applied;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            applied = await Navigator.of(context).push<GeometryEdit>(
              MaterialPageRoute(
                  builder: (_) => const GeometryPage(
                        tool: GeometryTool.ratio,
                        size: (width: 1600, height: 900),
                        preview: ColoredBox(color: Colors.red),
                      )),
            );
          },
          child: const Text('Mở'),
        ),
      ),
    ));
    await tester.tap(find.text('Mở'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('9:16'));
    await tester.pumpAndSettle();
    expect(find.text('504 × 896 px'), findsOneWidget);
    await tester.tap(find.text('Xem kết quả'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Áp dụng'));
    await tester.pumpAndSettle();
    expect(applied?.output, (width: 504, height: 896));
  });
}
