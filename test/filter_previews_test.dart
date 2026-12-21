import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumie_editor/features/filter_editor/filter_previews.dart';

void main() {
  testWidgets('filter thumbnails share the photo and show different colors',
      (tester) async {
    final photo = img.encodePng(
      img.Image(width: 16, height: 16)..clear(img.ColorRgb8(180, 30, 10)),
    );
    const swapRedAndBlue = <double>[
      0,
      0,
      1,
      0,
      0,
      0,
      1,
      0,
      0,
      0,
      1,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];
    final boundaryKey = GlobalKey();
    var selected = 0;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Scaffold(
        body: Center(
          child: RepaintBoundary(
            key: boundaryKey,
            child: SizedBox(
              width: 240,
              height: 106,
              child: StatefulBuilder(
                builder: (context, setState) => FilterPreviews(
                  photo: photo,
                  names: const ['Gốc', 'Đổi kênh màu'],
                  matrices: const [null, swapRedAndBlue],
                  selected: selected,
                  onSelected: (index) => setState(() => selected = index),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    final images = find.byType(Image);
    expect(images, findsNWidgets(2));
    final original = tester.widget<Image>(images.first);
    expect(tester.widget<Image>(images.last).image, same(original.image));
    expect(find.byType(ColorFiltered), findsOneWidget);
    await tester.runAsync(() => precacheImage(
          original.image,
          tester.element(images.first),
        ));
    await tester.pumpAndSettle();

    final origin = tester.getTopLeft(find.byKey(boundaryKey));
    final offsets = [
      tester.getCenter(images.first) - origin,
      tester.getCenter(images.last) - origin,
    ];
    final pixels = await tester.runAsync(() async {
      final boundary = boundaryKey.currentContext!.findRenderObject()!
          as RenderRepaintBoundary;
      final rendered = await boundary.toImage();
      try {
        final data =
            (await rendered.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        return [
          for (final offset in offsets)
            data.getUint32(
                (offset.dy.floor() * rendered.width + offset.dx.floor()) * 4),
        ];
      } finally {
        rendered.dispose();
      }
    });
    expect(pixels, [0xb41e0aff, 0x0a1eb4ff]);

    await tester.tap(find.text('Đổi kênh màu'));
    await tester.pumpAndSettle();
    expect(selected, 1);
  });
}
