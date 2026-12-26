import 'dart:convert';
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

const blue = 0x0057d9ff;
const hall = 0xffdf92ff;

class _DisconnectedGraph extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);
  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    final source = await rootBundle.loadString(key);
    if (!key.endsWith('demo_graph.json')) return source;
    final data = jsonDecode(source);
    (data['edges'] as List).removeWhere((edge) => edge.contains('room_2_door'));
    return jsonEncode(data);
  }
}

Future<void> selectRoom(WidgetTester tester, int room) async {
  await tester.tap(find.byType(DropdownButtonFormField<String>));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Lecture Room $room').last);
  await tester.pumpAndSettle();
}

// Sample SVG coordinates using the transformed map bounds.
Future<void> checkPixels(WidgetTester tester, Map<Offset, int> expected) async {
  final viewer = find.byType(InteractiveViewer);
  final map = find.descendant(of: viewer, matching: find.byType(CustomPaint));
  expect(tester.getSize(map), const Size(400, 480));
  final rect = tester.getRect(map);
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.ancestor(of: viewer, matching: find.byType(RepaintBoundary)).first,
  );
  final origin = boundary.globalToLocal(rect.topLeft);
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    int pixel(double x, double y) {
      final dx = (origin.dx + x * rect.width / 400).round();
      final dy = (origin.dy + y * rect.height / 480).round();
      return bytes.getUint32(4 * (dy * image.width + dx));
    }

    try {
      expected.forEach((point, color) {
        expect(pixel(point.dx, point.dy), color, reason: point.toString());
      });
    } finally {
      image.dispose();
    }
  });
  expect(tester.takeException(), isNull);
}

void main() {
  setUp(() {
    // Avoid reusing asset futures from a previous widget test's fake clock.
    rootBundle.evict('assets/demo.json');
    rootBundle.evict('assets/demo_graph.json');
  });

  testWidgets('changing rooms replaces the route at the SVG door openings', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const WayToWard());
    await tester.pumpAndSettle();
    await selectRoom(tester, 1);
    await checkPixels(tester, {
      Offset(66, 426): blue,
      Offset(66, 300): blue,
      Offset(84.5, 208): blue,
      Offset(84.5, 188): 0xffffffff,
      Offset(93, 188): blue,
      Offset(200, 230): hall,
    });
    await selectRoom(tester, 2);
    await checkPixels(tester, {
      Offset(66, 426): blue,
      Offset(84.5, 188): hall,
      Offset(200, 230): blue,
      Offset(279.5, 250): blue,
      Offset(279.5, 272): 0xffffffff,
      Offset(288, 272): blue,
    });
  });

  testWidgets('unreachable room clears the old route and shows a message', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: DemoMapScreen(bundle: _DisconnectedGraph())),
    );
    await tester.pumpAndSettle();
    await selectRoom(tester, 1);
    await checkPixels(tester, {Offset(66, 300): blue});
    await selectRoom(tester, 2);
    expect(find.text('No route available.'), findsOneWidget);
    await checkPixels(tester, {Offset(66, 300): hall});
  });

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
    await checkPixels(tester, {
      Offset(50, 60): 0xd4e7ffff,
      Offset(330, 130): hall,
      Offset(150, 310): 0xb5efe3ff,
    });
    await selectRoom(tester, 2);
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
    await checkPixels(tester, {Offset(200, 230): blue});
    await tester.tap(find.text('Reset view'));
    await tester.pumpAndSettle();
    expect(controller.value, start);
    await checkPixels(tester, {
      Offset(66, 426): blue,
      Offset(279.5, 272): 0xffffffff,
    });
    expect(tester.takeException(), isNull);
  });
}
