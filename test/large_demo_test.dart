import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:way_to_ward/checkpoint_scanner.dart';
import 'package:way_to_ward/routing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final source = File('assets/demo-large_graph.json').readAsStringSync();
  final graph = RoutingGraph.fromJson(source);

  test('QR codes must match both the active map and its nodes', () {
    final small = RoutingGraph.fromJson(
      File('assets/demo_graph.json').readAsStringSync(),
    );
    const largeEntrance = 'waytoward:v1:demo-large:entrance';
    expect(checkpointNode(largeEntrance, small), isNull);
    expect(checkpointNode(largeEntrance, graph), 'entrance');
    expect(checkpointNode('waytoward:v1:demo:entrance', graph), isNull);
    expect(checkpointNode('waytoward:v1:demo-large:west_turn', graph), isNull);
    expect(
      checkpointNode('waytoward:v1:demo-large:ward_6_door', graph),
      'ward_6_door',
    );
  });

  test(
    'all wards and reception are reachable and distant wards use the central corridor',
    () {
      expect(graph.destinations.length, 7);
      for (final id in graph.destinations.keys) {
        expect(aStar(graph, 'entrance', id)?.last, id);
      }
      expect(aStar(graph, 'ward_1_door', 'ward_6_door'), [
        'ward_1_door',
        'west_upper',
        'west_middle',
        'east_middle',
        'east_lower',
        'ward_6_door',
      ]);
    },
  );

  test(
    'the shorter north loop wins, with a walkable alternative if closed',
    () {
      expect(aStar(graph, 'ward_1_door', 'ward_2_door'), [
        'ward_1_door',
        'west_upper',
        'west_north',
        'east_north',
        'east_upper',
        'ward_2_door',
      ]);
      final data = jsonDecode(source);
      (data['edges'] as List).removeWhere(
        (edge) => edge.contains('west_north') && edge.contains('east_north'),
      );
      final closed = RoutingGraph.fromJson(jsonEncode(data));
      expect(aStar(closed, 'ward_1_door', 'ward_2_door'), [
        'ward_1_door',
        'west_upper',
        'west_middle',
        'east_middle',
        'east_upper',
        'ward_2_door',
      ]);
    },
  );

  test(
    'every node and every pixel along each edge is on the SVG walkway',
    () async {
      final data = jsonDecode(source);
      final svg = File('assets/demo-large.svg').readAsStringSync();
      final floor = await vg.loadPicture(SvgStringLoader(svg), null);
      expect(data['viewBox'], [0, 0, 600, 800]);
      expect(floor.size, const ui.Size(600, 800));
      final image = await floor.picture.toImage(600, 800);
      try {
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        void check(int x, int y) {
          expect(
            bytes.getUint32(4 * (y * image.width + x)),
            0xffdf92ff,
            reason: 'Walkway at ($x, $y)',
          );
        }

        for (final point in (data['nodes'] as Map).values) {
          check(point[0], point[1]);
        }
        for (final edge in data['edges']) {
          final a = graph.pointFor(edge[0]);
          final b = graph.pointFor(edge[1]);
          final steps = a.distanceTo(b).ceil();
          for (var i = 0; i <= steps; i++) {
            final p = a + (b - a) * (i / steps);
            check(p.x.round(), p.y.round());
          }
        }
      } finally {
        image.dispose();
        floor.picture.dispose();
      }
    },
  );
}
