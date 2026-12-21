import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumie_editor/features/adjustments/adjustment_panel.dart';
import 'package:lumie_editor/features/adjustments/adjustment_settings.dart';
import 'package:lumie_editor/features/editor_history/edit_history.dart';
import 'package:lumie_editor/features/editor_history/preview_actions.dart';

void main() {
  test('undo and redo restore a whole gesture and a later discrete edit', () {
    final history = EditHistory<String>();
    history.record(() => 'original');
    history.beginGesture();
    history.record(() => 'preset', continuous: true);
    history.record(() => 'preset and intermediate adjustment',
        continuous: true);
    history.endGesture();
    history.record(() => 'preset and final adjustment');

    const edited = 'preset and final adjustment with sticker';
    expect(history.canRedo, isFalse);
    expect(history.undo(() => edited), 'preset and final adjustment');
    expect(history.undo(() => 'preset and final adjustment'), 'preset');
    expect(history.undo(() => 'preset'), 'original');
    expect(history.undo(() => 'original'), isNull);

    expect(history.redo(() => 'original'), 'preset');
    expect(history.redo(() => 'preset'), 'preset and final adjustment');
    expect(history.redo(() => 'preset and final adjustment'), edited);
    expect(history.canRedo, isFalse);
    expect(history.undo(() => edited), 'preset and final adjustment');
  });

  test('a new edit after undo clears the previous redo sequence', () {
    final history = EditHistory<int>();
    history.record(() => 0);
    expect(history.undo(() => 1), 0);
    expect(history.canRedo, isTrue);
    history.record(() => 0);
    expect(history.canRedo, isFalse);
    expect(history.redo(() => 2), isNull);
  });

  test('opening a new photo clears entries and ends the previous gesture', () {
    final history = EditHistory<int>(limit: 2);
    for (var i = 0; i < 3; i++) {
      history.record(() => i);
    }
    expect(history.undo(() => 3), 2);
    expect(history.undo(() => 2), 1);
    expect(history.canRedo, isTrue);
    history.beginGesture();
    history.clear();

    expect(history.canUndo, isFalse);
    expect(history.canRedo, isFalse);
    history.record(() => 8, continuous: true);
    expect(history.undo(() => 9), 8);
  });

  testWidgets('a drag on an adjustment slider creates one undo step',
      (tester) async {
    final history = EditHistory<AdjustmentSettings>();
    var settings = const AdjustmentSettings();
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 380,
            height: 228,
            child: StatefulBuilder(builder: (context, setState) {
              return AdjustmentPanel(
                settings: settings,
                onGestureStart: history.beginGesture,
                onGestureEnd: history.endGesture,
                onChanged: (value) {
                  history.record(() => settings, continuous: true);
                  setState(() => settings = value);
                },
              );
            }),
          ),
        ),
      ),
    ));

    final gesture =
        await tester.startGesture(tester.getCenter(find.byType(Slider).first));
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(15, 0));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(settings[Adjustment.brightness], greaterThan(0));
    final edited = settings;
    expect(history.undo(() => edited)?.isNeutral, isTrue);
    expect(history.canUndo, isFalse);
    expect(history.redo(() => const AdjustmentSettings()), same(edited));
  });

  testWidgets('redo sits next to undo and is enabled after undo',
      (tester) async {
    var showingOriginal = false;
    var undoCount = 0;
    var redoCount = 0;
    var canRedo = false;
    var imageTaps = 0;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(splashFactory: NoSplash.splashFactory),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 320,
            height: 300,
            child: StatefulBuilder(builder: (context, setState) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => imageTaps++,
                  ),
                  PreviewActions(
                    imageBounds: const Rect.fromLTRB(20, 55, 300, 245),
                    showingOriginal: showingOriginal,
                    onCompare: () =>
                        setState(() => showingOriginal = !showingOriginal),
                    onUndo: () => setState(() {
                      undoCount++;
                      canRedo = true;
                    }),
                    onRedo: canRedo
                        ? () => setState(() {
                              redoCount++;
                              canRedo = false;
                            })
                        : null,
                  ),
                ],
              );
            }),
          ),
        ),
      ),
    ));

    final undo = find.byTooltip('Hoàn tác');
    final redo = find.byTooltip('Làm lại');
    final redoButton = find.widgetWithIcon(IconButton, Icons.redo_rounded);
    final compare = find.byTooltip('So sánh với ảnh gốc');
    final undoCenter = tester.getCenter(undo);
    final redoCenter = tester.getCenter(redo);
    final compareCenter = tester.getCenter(compare);
    expect(undoCenter.dx, lessThan(70));
    expect(compareCenter.dx, greaterThan(250));
    expect(undoCenter.dy, compareCenter.dy);
    expect(redoCenter.dy, undoCenter.dy);
    expect(redoCenter.dx,
        inInclusiveRange(undoCenter.dx + 40, undoCenter.dx + 60));
    expect(compareCenter.dy, inInclusiveRange(200, 245));
    expect(tester.widget<IconButton>(redoButton).onPressed, isNull);

    await tester.tap(compare);
    await tester.pumpAndSettle();
    expect(showingOriginal, isTrue);
    final edited = find.byTooltip('Xem ảnh đã chỉnh sửa');
    expect(tester.getCenter(edited), compareCenter);
    await tester.tap(edited);
    await tester.pumpAndSettle();
    expect(showingOriginal, isFalse);
    await tester.tap(undo);
    await tester.pumpAndSettle();
    expect(undoCount, 1);
    await tester.tap(redo);
    await tester.pumpAndSettle();
    expect(redoCount, 1);
    expect(tester.widget<IconButton>(redoButton).onPressed, isNull);

    await tester.tapAt(const Offset(160, 120));
    expect(imageTaps, 1);
  });
}
