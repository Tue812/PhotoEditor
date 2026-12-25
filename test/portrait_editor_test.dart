import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumie_editor/features/adjustments/adjustment_settings.dart';
import 'package:lumie_editor/features/background_editor/background_settings.dart';
import 'package:lumie_editor/features/face_editor/engines/face_reshape_engine.dart';
import 'package:lumie_editor/features/portrait_editor/body_reshape.dart';
import 'package:lumie_editor/features/portrait_editor/portrait_panel.dart';
import 'package:lumie_editor/features/portrait_editor/portrait_render.dart';
import 'package:lumie_editor/features/portrait_editor/portrait_settings.dart';

List<Offset> faceFixture(double cx, [double cy = .44]) {
  const width = .29, height = .48;
  Offset point(double x, double y) => Offset(cx + x * width, cy + y * height);
  final face = List<Offset>.filled(478, point(0, 0));
  void oval(List<int> indices, double x, double y, double rx, double ry,
      {double start = -math.pi / 2}) {
    for (final (i, index) in indices.indexed) {
      final angle = start + 2 * math.pi * i / indices.length;
      face[index] = point(x + rx * math.cos(angle), y + ry * math.sin(angle));
    }
  }

  oval(FaceReshapeEngine.faceOutline, 0, 0, .5, .5);
  oval([33, 160, 158, 133, 153, 144, 163], -.2, -.12, .12, .048,
      start: math.pi);
  oval([362, 385, 387, 263, 374, 380, 382], .2, -.12, .12, .048,
      start: math.pi);
  oval([70, 63, 105, 66, 107, 55, 65, 52, 53, 46], -.2, -.235, .14, .025);
  oval(
      [336, 296, 334, 293, 300, 276, 283, 282, 295, 285], .2, -.235, .14, .025);
  oval(FaceReshapeEngine.lips, 0, .24, .21, .055, start: math.pi);
  oval([
    78,
    95,
    88,
    178,
    87,
    14,
    317,
    402,
    318,
    324,
    308,
    415,
    310,
    311,
    312,
    13,
    82,
    81,
    80,
    191
  ], 0, .24, .14, .024, start: -math.pi);
  face[468] = point(-.2, -.12);
  face[473] = point(.2, -.12);
  face[50] = face[101] = face[205] = point(-.31, .18);
  face[280] = face[330] = face[425] = point(.31, .18);
  face[172] = face[136] = point(-.37, .36);
  face[397] = face[365] = point(.37, .36);
  face[152] = point(0, .5);
  face[10] = point(0, -.5);
  return face;
}

void main() {
  const settings = PortraitEdits();

  test(
      'a retouch belongs to the selected face and leaves the other face unchanged',
      () {
    final image = img.Image(width: 200, height: 140)
      ..clear(img.ColorRgb8(130, 94, 73));
    final result = applyPortrait(image, null, (
      landmarks: [faceFixture(.25), faceFixture(.75)],
      edits:
          settings.withFace(1, const FaceEdits().withValue('skin.bright', 1)),
      smoothing: 0,
    )).image;
    expect(result.getPixel(150, 58).r, greaterThan(130));
    expect(result.getPixel(50, 58).r, 130);
    expect(result.getPixel(5, 5).r, 130);
  });

  test(
      'skin whitening reaches the shaded forehead and outside cheek on a tilted face',
      () {
    const width = 240, height = 200;
    final image = img.Image(width: width, height: height);
    for (final p in image) {
      final dx = (p.x + .5 - 120) / 40, dy = (p.y + .5 - 84) / 56;
      if (dx * dx + dy * dy < 1) {
        final shadow = (math.max(0, dx) * 30 + math.max(0, -dy) * 19).round();
        p.setRgb(180 - shadow, 136 - shadow, 111 - shadow);
      } else {
        p.setRgb(26, 25, 32);
      }
    }
    // A disconnected skin-colored detail close to the cheek stays untouched.
    image.setPixelRgb(161, 87, 150, 106, 81);
    final rotated = img.copyRotate(image, angle: 90);
    final landmarks = [
      for (final p in faceFixture(.5)) Offset(1 - p.dy, p.dx),
    ];
    final before = img.Image.from(rotated);
    final result = applyPortrait(rotated, null, (
      landmarks: [landmarks],
      edits:
          settings.withFace(0, const FaceEdits().withValue('skin.bright', 1)),
      smoothing: 0,
    )).image;
    num red(img.Image image, int x, int y) =>
        image.getPixel(height - 1 - y, x).r;
    num lift(int x, int y) => red(result, x, y) - red(before, x, y);
    expect(lift(120, 86), greaterThan(10));
    expect(lift(120, 34), greaterThanOrEqualTo(lift(120, 86)));
    expect(lift(157, 87), greaterThanOrEqualTo(lift(120, 86)));
    expect(lift(120, 26), 0); // Hair beyond the hairline.
    expect(lift(161, 87), 0);
    expect(lift(106, 76), 0); // Eye.
    expect(lift(120, 111), 0); // Lips.
  });

  test('jaw shaping is local and leaves a distant face untouched', () {
    final image = img.Image(width: 200, height: 140);
    for (final pixel in image) {
      pixel.setRgb(pixel.x, pixel.y, 90);
    }
    final original = img.Image.from(image);
    final result = applyPortrait(image, null, (
      landmarks: [faceFixture(.25), faceFixture(.75)],
      edits: settings.withFace(0, const FaceEdits().withValue('face.jaw', 1)),
      smoothing: 0,
    )).image;
    expect(result.getPixel(150, 90), original.getPixel(150, 90));
    expect(result.getBytes(), isNot(orderedEquals(original.getBytes())));
  });

  test(
      'manual spot healing restores surrounding color without brightening the whole face',
      () {
    final image = img.Image(width: 200, height: 160)
      ..clear(img.ColorRgb8(164, 104, 77));
    const spot = Offset(.55, .45);
    image.setPixelRgb(110, 72, 37, 19, 17);
    final output = applyPortrait(image, null, (
      landmarks: [faceFixture(.5)],
      edits: settings.withFace(0, const FaceEdits(spots: [spot])),
      smoothing: 0,
    )).image;
    expect(output.getPixel(110, 72).r, greaterThan(105));
    expect(output.getPixel(125, 72).r, 164);
  });

  test('a makeup preset colors facial features without tinting the background',
      () {
    final image = img.Image(width: 180, height: 180)
      ..clear(img.ColorRgb8(132, 99, 77));
    final result = applyPortrait(image, null, (
      landmarks: [faceFixture(.5)],
      edits: settings.withFace(0, const FaceEdits().withLook(MakeupLook.rosy)),
      smoothing: 0,
    )).image;
    expect(result.getPixel(90, 103).r, greaterThan(132));
    expect(result.getPixel(8, 8).r, 132);
  });

  test('manual hair mask restricts dye, and a hair style changes the image',
      () {
    final image = img.Image(width: 180, height: 160)
      ..clear(img.ColorRgb8(151, 135, 113));
    for (var y = 18; y < 58; y++) {
      for (var x = 65; x < 114; x++) {
        image.setPixelRgb(x, y, 30 + x % 15, 22 + y % 19, 17);
      }
    }
    final original = img.Image.from(image);
    final hairstyle = const FaceEdits(
      hairColor: 0x315ea5,
      style: HairStyle.lifted,
      hairStrokes: [
        HairStroke([Offset(.49, .23), Offset(.52, .23)], add: true)
      ],
    ).withValue('hair.color', 1);
    final result = applyPortrait(image, null, (
      landmarks: [faceFixture(.5)],
      edits: settings.withFace(0, hairstyle),
      smoothing: 0,
    )).image;
    expect(result.getPixel(90, 37).b, greaterThan(original.getPixel(90, 37).b));
    expect(result.getPixel(90, 83), original.getPixel(90, 83));
    expect(result.getPixel(160, 12), original.getPixel(160, 12));
  });

  test(
      'waist reshape changes the subject mask and protects a patterned backdrop',
      () {
    const size = 100;
    final image = img.Image(width: size, height: size);
    final confidence = Float32List(size * size);
    for (final pixel in image) {
      final inside =
          pixel.x >= 28 && pixel.x <= 71 && pixel.y >= 9 && pixel.y <= 91;
      confidence[pixel.y * size + pixel.x] = inside ? 1 : 0;
      pixel.setRgb(
          inside ? 220 : 10, inside ? 50 : pixel.y, inside ? 20 : pixel.x);
    }
    final mask = PersonMask(confidence, size, size);
    final body = settings.withBody('body.waist', 1).withBody('body.legs', .6);
    final result = BodyReshape.render(image, mask, body);
    expect(result.mask.sample(.29, .48), lessThan(mask.sample(.29, .48)));
    expect(result.image.getPixel(9, 42), image.getPixel(9, 42));
    expect(result.image.getPixel(94, 61), image.getPixel(94, 61));
  });

  test('portrait preview and export share face effects and cutout alpha', () {
    final image = img.Image(width: 100, height: 120)
      ..clear(img.ColorRgb8(132, 99, 77));
    final mask = PersonMask(
        Float32List.fromList(List.generate(
            12000, (i) => i % 100 > 20 && i % 100 < 80 ? 1.0 : 0.0)),
        100,
        120);
    const background = BackgroundSettings(mode: BackgroundMode.transparent);
    const adjustments = AdjustmentSettings();
    final portrait = (
      landmarks: [faceFixture(.5)],
      edits: settings.withFace(
          0,
          const FaceEdits()
              .withLook(MakeupLook.natural)
              .withValue('skin.bright', .8)),
      smoothing: .3,
    );
    final preview = img.decodePng(renderPortraitPreview((
      photo: (
        bytes: img.encodePng(image),
        adjustments: adjustments,
        preset: null,
        mask: mask,
        background: background
      ),
      portrait: portrait,
    )))!;
    final exported = renderPortraitColors((
      photo: (
        image: image,
        adjustments: adjustments,
        preset: null,
        mask: mask,
        background: background
      ),
      portrait: portrait,
    ));
    expect(preview.getBytes(), orderedEquals(exported.getBytes()));
  });

  testWidgets('choosing another person edits only their settings',
      (tester) async {
    var selected = 0;
    var section = PortraitSection.skin;
    var edits = settings;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Scaffold(
        body: SizedBox(
            width: 330,
            height: 148,
            child: StatefulBuilder(
              builder: (context, update) => PortraitPanel(
                section: section,
                key: ValueKey(section),
                onBeautyChanged: (makeup) => update(() => section =
                    makeup ? PortraitSection.makeup : PortraitSection.skin),
                edits: edits,
                faceCount: 2,
                selectedFace: selected,
                detecting: false,
                hasSubject: true,
                onDetect: () {},
                onFaceSelected: (value) => update(() => selected = value),
                onChanged: (value) => update(() => edits = value),
                onGestureStart: () {},
                onGestureEnd: () {},
              ),
            )),
      ),
    ));
    await tester.ensureVisible(find.text('Người 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Người 2'));
    await tester.pumpAndSettle();
    await tester.tapAt(
        tester.getCenter(find.byType(Slider).first) + const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(edits.face(1)['skin.smooth'], greaterThan(0));
    expect(edits.face(0)['skin.smooth'], 0);
    expect(find.byType(Slider), findsOneWidget);
    final sliderBottom = tester.getBottomLeft(find.byType(Slider)).dy;
    for (final label in ['Làm mịn da', 'Người 2']) {
      expect(sliderBottom,
          lessThanOrEqualTo(tester.getTopLeft(find.text(label)).dy));
    }
    final smooth = edits.face(1)['skin.smooth'];
    await tester.tap(find.text('Làm trắng da'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(Slider)));
    await tester.pumpAndSettle();
    expect(edits.face(1)['skin.bright'], greaterThan(0));
    expect(edits.face(1)['skin.smooth'], smooth);
    await tester.ensureVisible(find.text('Trang điểm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trang điểm'));
    await tester.pumpAndSettle();
    expect(find.text('Son môi'), findsOneWidget);
    await tester.tap(find.text('Da'));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(find.byType(Slider)).value, smooth);
  });
}
