import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumie_editor/features/adjustments/adjustment_settings.dart';
import 'package:lumie_editor/features/background_editor/background_engine.dart';
import 'package:lumie_editor/features/background_editor/background_panel.dart';
import 'package:lumie_editor/features/background_editor/background_settings.dart';
import 'package:lumie_editor/features/background_editor/id_photo.dart';

PersonMask maskFor(int width, int height, bool Function(int x, int y) inside) =>
    PersonMask(
      Float32List.fromList(List.generate(
        width * height,
        (i) => inside(i % width, i ~/ width) ? 1.0 : 0.0,
      )),
      width,
      height,
    );

void main() {
  const neutral = BackgroundSettings();
  final image = img.Image(width: 100, height: 100)
    ..clear(img.ColorRgb8(90, 110, 130));
  final matte =
      maskFor(100, 100, (x, y) => x >= 40 && x <= 60 && y >= 30 && y <= 70);

  test('cutout, solid color, and replacement photo composite behind the person',
      () {
    final cutout = compositeBackground(
        image, matte, neutral.copyWith(mode: BackgroundMode.transparent));
    expect(cutout.getPixel(0, 0).a, 0);
    expect(cutout.getPixel(50, 50).a, 255);
    expect(cutout.getPixel(50, 50).r, 90);

    final solid = compositeBackground(
        image,
        matte,
        neutral.copyWith(
          mode: BackgroundMode.solid,
          color: 0xff12abde,
        ));
    expect(solid.getPixel(0, 0).r, 0x12);
    expect(solid.getPixel(0, 0).b, 0xde);
    expect(solid.getPixel(50, 50).b, 130);

    final backdrop = img.Image(width: 300, height: 100);
    for (final p in backdrop) {
      p.setRgb(p.x >= 100 && p.x < 200 ? 42 : 220, 90, 120);
    }
    final bytes = img.encodePng(backdrop);
    final photo = compositeBackground(
        image,
        matte,
        neutral.copyWith(
          mode: BackgroundMode.photo,
          photo: (original: bytes, preview: bytes),
        ));
    expect(photo.getPixel(1, 1).r, 42);
    expect(photo.getPixel(99, 99).r, 42);
    expect(photo.getPixel(50, 50).r, 90);
  });

  test('subject and backdrop edits act on different pixels', () {
    final subject =
        const AdjustmentSettings().withBasic(Adjustment.brightness, 1);
    final backdrop = const AdjustmentSettings().withRgb(Channel.blue, -1);
    final edited = compositeBackground(
        image, matte, neutral.copyWith(subject: subject, backdrop: backdrop));
    expect(edited.getPixel(50, 50).r, greaterThan(90));
    expect(edited.getPixel(50, 50).b, greaterThan(130));
    expect(edited.getPixel(0, 0).r, 90);
    expect(edited.getPixel(0, 0).b, lessThan(130));
    expect(image.getPixel(50, 50).r, 90);
  });

  test(
      'blur and Bokeh preserve the subject and avoid pulling its color into the backdrop',
      () {
    final texture = img.Image(width: 100, height: 100);
    for (final p in texture) {
      if (matte.opacity[p.y * 100 + p.x] > .5) {
        p.setRgb(255, 0, 0);
      } else {
        p.setRgb(0, 0, (p.x % 5 == 0 || p.y % 9 == 0) ? 255 : 70);
      }
    }
    final blur =
        compositeBackground(texture, matte, neutral.copyWith(blur: .8));
    final bokeh =
        compositeBackground(texture, matte, neutral.copyWith(bokeh: .8));
    expect(blur.getPixel(50, 50).r, 255);
    expect(bokeh.getPixel(50, 50).r, 255);
    expect(blur.getPixel(39, 50).r, 0);
    expect(bokeh.getPixel(39, 50).r, 0);
    expect(blur.getPixel(20, 20).b, isNot(255));
    expect(bokeh.getBytes(), isNot(orderedEquals(blur.getBytes())));
  });

  test(
      'white outline and soft shadow remain visible on a transparent background',
      () {
    final outlined = compositeBackground(
        image,
        matte,
        neutral.copyWith(
          mode: BackgroundMode.transparent,
          outline: 1,
        ));
    final shadowed = compositeBackground(
        image,
        matte,
        neutral.copyWith(
          mode: BackgroundMode.transparent,
          shadow: 1,
        ));
    expect(outlined.getPixel(39, 50).a, greaterThan(100));
    expect(outlined.getPixel(39, 50).r, 255);
    expect(shadowed.getPixel(62, 70).a, greaterThan(0));
    expect(shadowed.getPixel(62, 70).r, 0);
    expect(shadowed.getPixel(0, 0).a, 0);
  });

  test('preview uses the same cutout and keeps PNG transparency', () {
    const settings =
        BackgroundSettings(mode: BackgroundMode.transparent, outline: .8);
    final adjusted = renderPhotoColors((
      image: image,
      adjustments: const AdjustmentSettings(),
      preset: null,
      mask: matte,
      background: settings,
    ));
    final preview = img.decodePng(renderPhotoPreview((
      bytes: img.encodePng(image),
      adjustments: const AdjustmentSettings(),
      preset: null,
      mask: matte,
      background: settings,
    )))!;
    expect(preview.getBytes(), orderedEquals(adjusted.getBytes()));
  });

  test(
      'ID photo framing follows the subject and exports each exact preset size',
      () {
    const source = (width: 100, height: 100);
    final offCenter =
        maskFor(100, 100, (x, y) => x >= 8 && x <= 26 && y >= 20 && y <= 88);
    for (final size in IdPhotoSize.values) {
      final edits = frameIdPhoto(
          source: source,
          edited: source,
          edits: [],
          mask: offCenter,
          format: size)!;
      final crop = edits.first;
      final center = crop
          .sourcePoint(Offset(crop.output.width / 2, crop.output.height / 2));
      expect(center.dx, lessThan(35));
      expect(edits.last.output, (width: size.width, height: size.height));
    }
    expect(
        frameIdPhoto(
            source: source,
            edited: source,
            edits: [],
            mask: maskFor(100, 100, (_, __) => false),
            format: IdPhotoSize.threeByFour),
        isNull);
  });

  testWidgets(
      'background tools let the user separate and apply a color without leaving the editor',
      (tester) async {
    var settings = neutral;
    var separated = false;
    IdPhotoSize? idSize;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Scaffold(
          body: Center(
              child: SizedBox(
        width: 345,
        height: 235,
        child: StatefulBuilder(
            builder: (context, setState) => BackgroundPanel(
                  settings: settings,
                  hasSubject: separated,
                  detecting: false,
                  onSeparate: () => setState(() {
                    separated = true;
                    settings =
                        settings.copyWith(mode: BackgroundMode.transparent);
                  }),
                  onChange: (value) => setState(() => settings = value),
                  onChoosePhoto: () {},
                  onIdPhoto: (size, _) => idSize = size,
                  onGestureStart: () {},
                  onGestureEnd: () {},
                )),
      ))),
    ));
    await tester.tap(find.text('Tách người khỏi nền'));
    await tester.pumpAndSettle();
    expect(settings.mode, BackgroundMode.transparent);
    await tester.tap(find.byTooltip('Xanh dương'));
    await tester.pumpAndSettle();
    expect(settings.mode, BackgroundMode.solid);
    expect(settings.color, 0xff237cc2);
    await tester.tap(find.text('Ảnh thẻ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 × 4 cm'));
    expect(idSize, IdPhotoSize.threeByFour);
  });
}
