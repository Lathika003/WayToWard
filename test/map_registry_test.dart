import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:way_to_ward/checkpoint_scanner.dart';
import 'package:way_to_ward/map_registry.dart';
import 'package:way_to_ward/routing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const entry = {
    'id': 'annex',
    'name': 'Annex',
    'svg': 'assets/plan.svg',
    'labels': 'assets/titles.json',
    'graph': 'assets/paths.json',
  };
  String registry(List entries) => jsonEncode({'version': 1, 'maps': entries});
  final annex = BundledMap.parseRegistry(registry([entry])).single;

  test('manifest references are explicit and retain display order', () {
    expect(annex.id, 'annex');
    expect(annex.name, 'Annex');
    expect(annex.svg, 'assets/plan.svg');
    expect(annex.labels, 'assets/titles.json');
    expect(annex.graph, 'assets/paths.json');
  });

  test(
    'rejects unknown schema, empty lists, duplicate IDs and unsafe paths',
    () {
      for (final source in [
        'not json',
        '{}',
        jsonEncode({
          'version': 2,
          'maps': [entry],
        }),
        registry([]),
        registry([entry, entry]),
        for (final change in [
          {'name': ' '},
          {'id': 'bad:id'},
          {'graph': null},
          {'svg': 'https://example.org/plan.svg'},
          {'svg': 'assets/../plan.svg'},
          {'svg': 'assets/plan.json'},
          {'labels': 'assets/maps.json'},
          {'labels': 'assets/paths.json'},
          {'graph': 'file:///paths.json'},
        ])
          registry([
            {...entry, ...change},
          ]),
      ]) {
        expect(
          () => BundledMap.parseRegistry(source),
          throwsFormatException,
          reason: source,
        );
      }
    },
  );

  test('validates viewBox, local SVG references and label coordinates', () {
    for (final svg in [
      '<svg/>',
      '<svg viewBox="0 0 -1 2"/>',
      '<svg viewBox="0 0 5 4"><image href="https://example.org/a"/></svg>',
    ]) {
      expect(() => svgBounds(svg), throwsFormatException);
    }
    final bounds = svgBounds('<svg viewBox="-10 20 100 50"/>');
    expect(
      parseLabels('{"labels":[{"text":"Hall","x":0,"y":70}]}', bounds).single,
      (text: 'Hall', x: 10.0, y: 50.0),
    );
    for (final label in [
      {'x': 91, 'y': 21, 'text': 'Hall'},
      {'x': 0, 'y': 19, 'text': 'Hall'},
      {'x': 0, 'y': 22, 'text': ' '},
      {'x': '0', 'y': 22, 'text': 'Hall'},
    ]) {
      expect(
        () => parseLabels(
          jsonEncode({
            'labels': [label],
          }),
          bounds,
        ),
        throwsFormatException,
      );
    }
  });

  test('rejects mismatched or malformed graph data', () {
    const bounds = ui.Rect.fromLTWH(0, 0, 40, 50);
    const edge = ['entrance', 'door'];
    const data = {
      'mapId': 'annex',
      'viewBox': [0, 0, 40, 50],
      'nodes': {
        'entrance': [0, 0],
        'door': [20, 30],
      },
      'edges': [edge],
      'destinations': {'door': 'Hall'},
    };
    for (final change in [
      {'mapId': 'other'},
      {
        'viewBox': [1, 0, 40, 50],
      },
      {
        'viewBox': [0, 0, 40, 51],
      },
      {
        'nodes': {
          'door': [20, 30],
        },
        'edges': [],
      },
      {
        'nodes': {
          'entrance': [0, 0],
          'door': [41, 10],
        },
      },
      {
        'nodes': {
          'entrance': [0, 0],
          'door': [41],
        },
      },
      {'destinations': {}},
      {
        'destinations': {'ghost': 'Exit'},
      },
      {
        'destinations': {'door': ' '},
      },
      {
        'edges': [
          ['door', 'unknown'],
        ],
      },
      {
        'edges': [
          ['door', 'door'],
        ],
      },
      {
        'edges': [edge, edge.reversed.toList()],
      },
      {
        'edges': [
          ['door'],
        ],
      },
    ]) {
      expect(
        () => annex.parseGraph(jsonEncode({...data, ...change}), bounds),
        throwsFormatException,
        reason: change.toString(),
      );
    }
  });

  test(
    'every registered map loads from the bundle and routes to each destination',
    () async {
      final maps = BundledMap.parseRegistry(
        await rootBundle.loadString('assets/maps.json'),
      );
      expect(maps.first.id, 'demo');
      for (final map in maps) {
        final svg = await rootBundle.loadString(map.svg);
        final bounds = svgBounds(svg);
        final floor = await vg.loadPicture(SvgStringLoader(svg), null);
        try {
          expect(floor.size, bounds.size, reason: map.id);
          parseLabels(await rootBundle.loadString(map.labels), bounds);
          final graph = map.parseGraph(
            await rootBundle.loadString(map.graph),
            bounds,
          );
          for (final id in graph.destinations.keys) {
            expect(
              aStar(graph, 'entrance', id)?.last,
              id,
              reason: '${map.id} / $id',
            );
          }
          for (final other in maps) {
            expect(
              checkpointNode('waytoward:v1:${other.id}:entrance', graph),
              other == map ? 'entrance' : null,
            );
          }
        } finally {
          floor.picture.dispose();
        }
      }
    },
  );

  test(
    'Clinic routes and checkpoint IDs follow the rendered corridor',
    () async {
      final maps = BundledMap.parseRegistry(
        await rootBundle.loadString('assets/maps.json'),
      );
      final clinic = maps.singleWhere((m) => m.id == 'demo-clinic');
      final svg = await rootBundle.loadString(clinic.svg);
      final source = await rootBundle.loadString(clinic.graph);
      final graph = clinic.parseGraph(source, svgBounds(svg));
      expect(aStar(graph, 'lab_door', 'pharmacy_door'), [
        'lab_door',
        'lab_turn',
        'junction',
        'pharmacy_turn',
        'pharmacy_door',
      ]);
      final data = jsonDecode(source);
      for (final id in (data['nodes'] as Map).keys) {
        expect(checkpointNode('waytoward:v1:demo-clinic:$id', graph), id);
      }
      expect(
        checkpointNode('waytoward:v1:demo-clinic:west_turn', graph),
        isNull,
      );
      final floor = await vg.loadPicture(SvgStringLoader(svg), null);
      final image = await floor.picture.toImage(480, 480);
      try {
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        for (final edge in data['edges']) {
          final a = graph.pointFor(edge[0]);
          final b = graph.pointFor(edge[1]);
          final steps = a.distanceTo(b).ceil();
          for (var i = 0; i <= steps; i++) {
            final p = a + (b - a) * (i / steps);
            expect(
              bytes.getUint32(4 * (p.y.round() * image.width + p.x.round())),
              0xffdf92ff,
              reason: 'Walkway at $p',
            );
          }
        }
      } finally {
        image.dispose();
        floor.picture.dispose();
      }
    },
  );
}
