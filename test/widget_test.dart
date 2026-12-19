import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:way_to_ward/demo_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:way_to_ward/main.dart';

class _MissingSvg extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) {
    if (key.endsWith('.svg')) throw FlutterError('Missing SVG');
    return rootBundle.load(key);
  }
}

void main() {
  testWidgets('missing SVG shows an error', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: DemoMapScreen(bundle: _MissingSvg())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load the demo map.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('bundled floor renders and Reset view undoes pan and pinch', (
    tester,
  ) async {
    await tester.pumpWidget(const WayToWard());
    final viewer = find.byType(InteractiveViewer);
    await tester.pumpAndSettle();
    expect(viewer, findsOneWidget);
    expect(tester.takeException(), isNull);
    for (final label in [
      'Lecture room 1',
      'Lecture room 2',
      'Corridor',
      'Entrance',
    ]) {
      expect(
        find.descendant(of: viewer, matching: find.text(label)),
        findsOneWidget,
      );
    }

    final map = find.descendant(of: viewer, matching: find.byType(CustomPaint));
    final rect = tester.getRect(map);
    expect(rect.center, tester.getCenter(viewer));
    expect(rect.width / rect.height, closeTo(400 / 480, 0.001));
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.ancestor(of: viewer, matching: find.byType(RepaintBoundary)).first,
    );
    final origin = boundary.globalToLocal(rect.topLeft);
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      int pixel(int x, int y) {
        final dx = (origin.dx + x * rect.width / 400).round();
        final dy = (origin.dy + y * rect.height / 480).round();
        return bytes.getUint32(4 * (dy * image.width + dx));
      }

      expect(pixel(50, 60), 0xd4e7ffff);
      expect(pixel(330, 130), 0xffdf92ff);
      expect(pixel(150, 310), 0xb5efe3ff);
      image.dispose();
    });

    final controller = tester
        .widget<InteractiveViewer>(viewer)
        .transformationController!;
    final start = controller.value.clone();
    await tester.drag(viewer, const Offset(50, 30));
    await tester.pumpAndSettle();
    expect(controller.value.getTranslation(), isNot(start.getTranslation()));

    final center = tester.getCenter(viewer);
    final left = await tester.startGesture(center - const Offset(40, 0));
    final right = await tester.startGesture(center + const Offset(40, 0));
    for (var i = 0; i < 5; i++) {
      await left.moveBy(const Offset(-12, 0));
      await right.moveBy(const Offset(12, 0));
      await tester.pump();
    }
    await left.up();
    await right.up();
    await tester.pumpAndSettle();
    expect(controller.value.getMaxScaleOnAxis(), greaterThan(1));
    await tester.tap(find.text('Reset view'));
    await tester.pumpAndSettle();
    expect(controller.value, start);
    expect(tester.takeException(), isNull);
  });
}

