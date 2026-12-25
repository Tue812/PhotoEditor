import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lumie_editor/features/adjustments/adjustment_engine.dart';
import 'package:lumie_editor/features/adjustments/adjustment_panel.dart';
import 'package:lumie_editor/features/adjustments/adjustment_settings.dart';

img.Image pixels(List<(int, int, int)> colors) {
  final image = img.Image(width: colors.length, height: 1);
  for (final (index, (r, g, b)) in colors.indexed) {
    image.setPixelRgb(index, 0, r, g, b);
  }
  return image;
}

img.Image adjust(img.Image image, AdjustmentSettings settings) =>
    renderAdjustedImage(
        (image: img.Image.from(image), settings: settings, preset: null));

void main() {
  const neutral = AdjustmentSettings();

  test('neutral controls preserve RGB and alpha', () {
    final image = img.Image(width: 1, height: 1, numChannels: 4)
      ..setPixelRgba(0, 0, 32, 128, 225, 90);
    final pixel = adjust(image, neutral).getPixel(0, 0);
    expect([pixel.r, pixel.g, pixel.b, pixel.a], [32, 128, 225, 90]);
  });

  test('brightness, contrast and exposure have independent effects', () {
    final image = pixels([(64, 64, 64), (160, 160, 160)]);
    final brighter =
        adjust(image, neutral.withBasic(Adjustment.brightness, .5));
    final contrast = adjust(image, neutral.withBasic(Adjustment.contrast, .5));
    final exposure = adjust(image, neutral.withBasic(Adjustment.exposure, .5));
    expect(brighter.getPixel(0, 0).r, greaterThan(64));
    expect(contrast.getPixel(0, 0).r, lessThan(64));
    expect(contrast.getPixel(1, 0).r, greaterThan(160));
    expect(exposure.getPixel(1, 0).r, greaterThan(brighter.getPixel(1, 0).r));
  });

  test('highlights and shadows target their own luminance ranges', () {
    final image = pixels([(40, 40, 40), (224, 224, 224)]);
    final highlights =
        adjust(image, neutral.withBasic(Adjustment.highlights, -.5));
    final shadows = adjust(image, neutral.withBasic(Adjustment.shadows, .5));
    expect(highlights.getPixel(0, 0).r, 40);
    expect(highlights.getPixel(1, 0).r, lessThan(224));
    expect(shadows.getPixel(0, 0).r, greaterThan(40));
    expect(shadows.getPixel(1, 0).r, 224);
  });

  test('temperature, tint, saturation and vibrance change color separately',
      () {
    final image = pixels([(120, 120, 120), (170, 105, 90)]);
    final warm = adjust(image, neutral.withBasic(Adjustment.temperature, .5));
    final tinted = adjust(image, neutral.withBasic(Adjustment.tint, .5));
    final desaturated =
        adjust(image, neutral.withBasic(Adjustment.saturation, -1));
    final vibrant = adjust(image, neutral.withBasic(Adjustment.vibrance, .5));
    expect(warm.getPixel(0, 0).r, greaterThan(warm.getPixel(0, 0).b));
    expect(tinted.getPixel(0, 0).g, lessThan(tinted.getPixel(0, 0).r));
    expect(desaturated.getPixel(1, 0).r, desaturated.getPixel(1, 0).b);
    expect(
        vibrant.getPixel(1, 0).r - vibrant.getPixel(1, 0).b, greaterThan(80));
  });

  test('HSL uses hue bands, with circular interpolation across red', () {
    final image = pixels([(204, 0, 0), (0, 0, 204), (204, 0, 10)]);
    final edited = adjust(
        image,
        neutral.withHsl(
          HueBand.red,
          (hue: .5, saturation: 0, lightness: 0),
        ));
    expect(edited.getPixel(0, 0).g, greaterThan(80));
    expect(edited.getPixel(1, 0).b, 204);
    expect(edited.getPixel(1, 0).g, 0);
    expect(edited.getPixel(2, 0).g, greaterThan(80));
  });

  test('RGB gains and composite and channel curves compose independently', () {
    final image = pixels([(128, 128, 128)]);
    final curve = ToneCurve([
      (input: 0, output: 0),
      (input: .5, output: .75),
      (input: 1, output: 1),
    ]);
    final edited = adjust(
        image,
        neutral
            .withRgb(Channel.red, .5)
            .withCurve(Channel.composite, curve)
            .withCurve(
                Channel.blue,
                ToneCurve([
                  (input: 0, output: 0),
                  (input: 1, output: .5),
                ])));
    final pixel = edited.getPixel(0, 0);
    expect(pixel.g, greaterThan(185));
    expect(pixel.r, greaterThan(pixel.g));
    expect(pixel.b, closeTo(pixel.g / 2, 1));
  });

  test('grading tints a tonal range without affecting an opposite extreme', () {
    final image = pixels([(30, 30, 30), (246, 246, 246)]);
    final edited = adjust(
        image,
        neutral.withGrade(
            ToneRange.shadows, (hue: 240, strength: .6, lightness: 0)));
    expect(edited.getPixel(0, 0).b, greaterThan(edited.getPixel(0, 0).r));
    expect(edited.getPixel(1, 0).b, 246);
  });

  test(
      'detail filters affect edges, grain is repeatable and vignette darkens corners',
      () {
    final image = img.Image(width: 24, height: 24, numChannels: 4)
      ..clear(img.ColorRgba8(100, 100, 100, 170));
    for (var x = 12; x < 24; x++) {
      for (var y = 0; y < 24; y++) {
        image.setPixelRgba(x, y, 150, 150, 150, 170);
      }
    }
    final sharp = adjust(image, neutral.withBasic(Adjustment.sharpness, 1));
    final clarity = adjust(image, neutral.withBasic(Adjustment.clarity, .8));
    final grain = neutral.withBasic(Adjustment.grain, .6);
    final grained = adjust(image, grain);
    final vignette = adjust(image, neutral.withBasic(Adjustment.vignette, 1));
    expect(sharp.getPixel(11, 10).r, lessThan(100));
    expect(clarity.getPixel(12, 10).r, greaterThan(150));
    expect(grained.getBytes(), orderedEquals(adjust(image, grain).getBytes()));
    expect(grained.getBytes(), isNot(orderedEquals(image.getBytes())));
    expect(vignette.getPixel(0, 0).r, lessThan(vignette.getPixel(10, 10).r));
    expect(vignette.getPixel(0, 0).a, 170);
  });

  test('preview and full render share the same color processing', () {
    final image = img.Image(width: 2, height: 2, numChannels: 4)
      ..clear(img.ColorRgba8(118, 130, 140, 200));
    final settings = neutral
        .withBasic(Adjustment.contrast, .3)
        .withBasic(Adjustment.exposure, .2)
        .withHsl(HueBand.blue, (hue: .2, saturation: .25, lightness: 0));
    final preview = img.decodePng(renderAdjustmentPreview(
      (bytes: img.encodePng(image), settings: settings, preset: null),
    ))!;
    expect(
        preview.getBytes(), orderedEquals(adjust(image, settings).getBytes()));
  });

  testWidgets(
      'adjustments panel keeps settings and supports interactive curves',
      (tester) async {
    var current = neutral;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 356,
            height: 166,
            child: StatefulBuilder(
              builder: (context, setState) => AdjustmentPanel(
                geometry: const Text('Cắt ảnh'),
                settings: current,
                onChanged: (settings) => setState(() => current = settings),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tapAt(
        tester.getCenter(find.byType(Slider).first) + const Offset(42, 0));
    await tester.pumpAndSettle();
    expect(current[Adjustment.brightness], greaterThan(0));

    await tester.tap(find.text('Cắt & xoay'));
    await tester.pumpAndSettle();
    expect(find.text('Cắt ảnh'), findsOneWidget);
    expect(current[Adjustment.brightness], greaterThan(0));
    final curveTab = find.widgetWithText(ChoiceChip, 'Curves');
    await Scrollable.ensureVisible(tester.element(curveTab), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(curveTab);
    await tester.pumpAndSettle();
    final graph = find.bySemanticsLabel('Đường cong RGB');
    expect(graph, findsOneWidget);
    await tester.tapAt(tester.getCenter(graph) + const Offset(0, -15));
    await tester.pumpAndSettle();
    expect(current.curves[Channel.composite]!.points.length, 3);
    await tester.dragFrom(
        tester.getCenter(graph) + const Offset(0, -15), const Offset(25, 30));
    await tester.pumpAndSettle();
    expect(current.curves[Channel.composite]!.points[1].input, greaterThan(.5));
    expect(current.curves[Channel.composite]!.points[1].output, lessThan(.5));
    await tester.tap(find.byTooltip('Đặt lại đường cong'));
    await tester.pumpAndSettle();
    expect(current.curves, isEmpty);
    expect(current[Adjustment.brightness], greaterThan(0));
    await tester.tap(find.byTooltip('Đặt lại điều chỉnh'));
    await tester.pumpAndSettle();
    expect(current.isNeutral, isTrue);
  });
}
