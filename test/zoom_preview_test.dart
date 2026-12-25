import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumie_editor/features/zoom_preview.dart';

void main() {
  for (final drawing in [true, false]) {
    testWidgets('Pinch, pan and tap with drawing=$drawing', (tester) async {
      Offset? tap;
      bool blocked = false;
      const key = Key('photo');
      await tester.pumpWidget(Center(
        child: SizedBox.square(
          dimension: 300,
          child: ZoomPreview(
            drawing: drawing,
            onGestureMode: (value) => blocked = value,
            child: GestureDetector(
              key: key,
              behavior: HitTestBehavior.opaque,
              onTapUp: (event) {
                if (!blocked) tap = event.localPosition;
              },
            ),
          ),
        ),
      ));
      final photo = find.byKey(key);
      final center = tester.getCenter(photo);
      final a = await tester.startGesture(center - const Offset(50, 0));
      final b = await tester.startGesture(center + const Offset(50, 0));
      expect(blocked, isTrue);
      await a.moveBy(const Offset(-50, 0));
      await b.moveBy(const Offset(50, 0));
      await tester.pump();
      expect(tester.getTopLeft(photo), center - const Offset(300, 300));
      await a.up();
      await b.up();
      expect(tap, isNull);
      await tester.tapAt(center + const Offset(40, 0));
      expect(tap, const Offset(170, 150));
      await tester.dragFrom(center, const Offset(50, 0));
      await tester.pump();
      expect(tester.getCenter(photo), center + Offset(drawing ? 0 : 50, 0));
      final c = await tester.startGesture(center - const Offset(80, 0));
      final d = await tester.startGesture(center + const Offset(80, 0));
      await c.moveBy(const Offset(60, 0));
      await d.moveBy(const Offset(-60, 0));
      await c.up();
      await d.up();
      await tester.pump();
      expect(tester.getTopLeft(photo), center - const Offset(150, 150));
    });
  }
}
