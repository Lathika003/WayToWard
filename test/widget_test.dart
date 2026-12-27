import 'dart:convert';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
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

class _BadAsset extends CachingAssetBundle {
  _BadAsset(this.path);
  final String path;
  @override
  Future<ByteData> load(String key) => rootBundle.load(key);
  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    if (key == path) return '{}';
    return rootBundle.loadString(key, cache: false);
  }
}

const blue = 0x0057d9ff;
const red = 0xcf142bff;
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
Future<void> checkPixels(
  WidgetTester tester,
  Map<Offset, int> expected, {
  Size size = const Size(400, 480),
}) async {
  final viewer = find.byType(InteractiveViewer);
  final map = find.descendant(of: viewer, matching: find.byType(CustomPaint));
  expect(tester.getSize(map), size);
  final rect = tester.getRect(map);
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.ancestor(of: viewer, matching: find.byType(RepaintBoundary)).first,
  );
  final origin = boundary.globalToLocal(rect.topLeft);
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    int pixel(double x, double y) {
      final dx = (origin.dx + x * rect.width / size.width).round();
      final dy = (origin.dy + y * rect.height / size.height).round();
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
    rootBundle.evict('assets/demo-large.json');
    rootBundle.evict('assets/demo-large_graph.json');
  });

  testWidgets(
    'bad registry or floor data is contained and valid maps still work',
    (tester) async {
      for (final path in [
        'assets/maps.json',
        'assets/demo.json',
        'assets/demo_graph.json',
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            home: DemoMapScreen(key: ValueKey(path), bundle: _BadAsset(path)),
          ),
        );
        await tester.pumpAndSettle();
        if (path == 'assets/maps.json') {
          expect(find.text('Could not load the map list.'), findsOneWidget);
        } else {
          expect(
            find.text(
              path == 'assets/demo.json'
                  ? 'Could not load the demo map.'
                  : 'No route available.',
            ),
            findsOneWidget,
          );
          await tester.tap(find.text('Large Demo'));
          await tester.pumpAndSettle();
          expect(find.byType(InteractiveViewer), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('Clinic Demo renders both routes from the manifest', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const WayToWard());
    await tester.pumpAndSettle();
    final clinic = find.text('Clinic Demo');
    await tester.ensureVisible(clinic);
    await tester.tap(clinic);
    await tester.pumpAndSettle();
    expect(clinic.hitTestable(), findsOneWidget);
    for (final room in ['Lab', 'Pharmacy']) {
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(room).last);
      await tester.pumpAndSettle();
      final x = room == 'Lab' ? 110.0 : 370.0;
      await checkPixels(tester, {
        Offset(240, 424): blue,
        Offset(240, 315): blue,
        Offset((x + 240) / 2, 234): blue,
        Offset(x, 210): blue,
        Offset(x, 171): 0xffffffff,
        Offset(x + 9, 171): red,
      }, size: const Size(480, 480));
    }
  });

  testWidgets('switching floors resets selection, QR start and view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late ValueChanged<BarcodeCapture> detect;
    await tester.pumpWidget(
      MaterialApp(
        home: DemoMapScreen(
          cameraBuilder: (callback) {
            detect = callback;
            return const SizedBox.expand();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String text) async {
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    void scan(String payload) => detect(
      BarcodeCapture(
        barcodes: [Barcode(format: BarcodeFormat.qrCode, rawValue: payload)],
      ),
    );
    final viewer = find.byType(InteractiveViewer);
    final menu = find.byType(DropdownButtonFormField<String>);
    await selectRoom(tester, 1);
    await tap('Large Demo');
    expect(tester.state<FormFieldState<String>>(menu).value, isNull);
    for (final label in [
      'Reception',
      'Central corridor',
      for (var i = 1; i <= 6; i++) 'Ward $i',
    ]) {
      expect(
        find.descendant(of: viewer, matching: find.text(label)),
        findsOneWidget,
      );
    }
    await tap('Scan QR');
    scan('waytoward:v1:demo:entrance');
    await tester.pumpAndSettle();
    expect(find.textContaining('Invalid checkpoint'), findsOneWidget);
    scan('waytoward:v1:demo-large:ward_1_door');
    await tester.pumpAndSettle();
    expect(find.text('Ward 1 door'), findsOneWidget);
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tap('Ward 6');
    await checkPixels(tester, {
      Offset(160, 156): blue,
      Offset(200, 280): blue,
      Offset(300, 360): blue,
      Offset(400, 490): blue,
      Offset(440, 543): 0xffffffff,
      Offset(449, 543): red,
    }, size: const Size(600, 800));
    await tester.drag(viewer, const Offset(35, 25));
    await tester.pumpAndSettle();
    expect(
      tester.widget<InteractiveViewer>(viewer).transformationController!.value,
      isNot(Matrix4.identity()),
    );
    await tap('Small Demo');
    expect(
      tester.widget<InteractiveViewer>(viewer).transformationController!.value,
      Matrix4.identity(),
    );
    expect(tester.state<FormFieldState<String>>(menu).value, isNull);
    expect(find.text('Last scanned location'), findsNothing);
    await checkPixels(tester, {Offset(66, 426): blue, Offset(66, 300): hall});
    await selectRoom(tester, 2);
  });

  testWidgets(
    'checkpoint reroutes once, preserves view and resets independently',
    (tester) async {
      late ValueChanged<BarcodeCapture> detect;
      await tester.pumpWidget(
        MaterialApp(
          home: DemoMapScreen(
            cameraBuilder: (callback) {
              detect = callback;
              return const SizedBox.expand();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> openScanner() async {
        await tester.tap(find.text('Scan QR'));
        await tester.pumpAndSettle();
      }

      void scan(String value, [BarcodeFormat format = BarcodeFormat.qrCode]) {
        detect(
          BarcodeCapture(
            barcodes: [Barcode(format: format, rawValue: value)],
          ),
        );
      }

      await openScanner();
      scan('waytoward:v1:demo:west_turn');
      scan('waytoward:v1:demo:east_turn');
      await tester.pumpAndSettle();
      expect(find.text('Last scanned location'), findsOneWidget);
      expect(find.text('West turn'), findsOneWidget);
      await checkPixels(tester, {Offset(66, 230): blue, Offset(66, 300): hall});
      await selectRoom(tester, 1);
      final viewer = find.byType(InteractiveViewer);
      await tester.drag(viewer, const Offset(30, 20));
      await tester.pumpAndSettle();
      final view = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      final panned = view.value.clone();
      await openScanner();
      scan('waytoward:v1:demo:east_turn');
      await tester.pumpAndSettle();
      expect(find.text('East turn'), findsOneWidget);
      expect(view.value, panned);
      await tester.tap(find.text('Reset view'));
      await tester.pumpAndSettle();
      await checkPixels(tester, {
        Offset(334, 230): blue,
        Offset(200, 230): blue,
        Offset(84.5, 208): blue,
        Offset(66, 300): hall,
      });

      await openScanner();
      scan('https://example.org');
      scan('waytoward:v1:demo:entrance', BarcodeFormat.code128);
      await tester.pumpAndSettle();
      expect(find.textContaining('Invalid checkpoint'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      scan('waytoward:v1:demo:entrance');
      await tester.pumpAndSettle();
      expect(find.text('East turn'), findsOneWidget);
      await openScanner();
      scan('waytoward:v1:demo:room_1_door');
      await tester.pumpAndSettle();
      await checkPixels(tester, {
        Offset(84.5, 193): blue,
        Offset(84.5, 181): red,
        Offset(84.5, 167): 0xffffffff,
      });
      await tester.tap(find.text('Reset to Entrance'));
      await tester.pumpAndSettle();
      expect(find.text('Last scanned location'), findsNothing);
      await checkPixels(tester, {
        Offset(66, 300): blue,
        Offset(200, 230): hall,
      });
    },
  );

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
      Offset(84.5, 167): 0xffffffff,
      Offset(93, 167): red,
      Offset(84.5, 181): red,
      Offset(200, 230): hall,
    });
    await selectRoom(tester, 2);
    await checkPixels(tester, {
      Offset(66, 426): blue,
      Offset(84.5, 188): hall,
      Offset(200, 230): blue,
      Offset(279.5, 251): 0xffffffff,
      Offset(288, 251): red,
      Offset(279.5, 265): red,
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
    expect((rect.center - tester.getCenter(viewer)).distance, lessThan(0.001));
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
    await checkPixels(tester, {
      Offset(200, 230): blue,
      Offset(279.5, 251): 0xffffffff,
      Offset(288, 251): red,
    });
    await tester.tap(find.text('Reset view'));
    await tester.pumpAndSettle();
    expect(controller.value, start);
    await checkPixels(tester, {
      Offset(66, 426): blue,
      Offset(279.5, 251): 0xffffffff,
      Offset(288, 251): red,
    });
    expect(tester.takeException(), isNull);
  });
}
