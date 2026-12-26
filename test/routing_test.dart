import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:way_to_ward/routing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final graph = RoutingGraph.fromJson('''
    {
      "nodes": {
        "start": [0, 0], "detour": [8, 5], "a": [2, 0], "b": [6, 0],
        "end": [10, 0], "isolated": [5, 0]
      },
      "edges": [
        ["start", "detour"], ["detour", "end"],
        ["start", "a"], ["a", "b"], ["b", "end"]
      ]
    }
  ''');

  test('chooses the shorter distance even when it takes more edges', () {
    expect(aStar(graph, 'start', 'end'), ['start', 'a', 'b', 'end']);
  });

  test('returns null for a disconnected destination', () {
    expect(aStar(graph, 'start', 'isolated'), isNull);
  });

  test('bundled graph connects the entrance to both doorways', () async {
    final source = await rootBundle.loadString('assets/demo_graph.json');
    final demo = RoutingGraph.fromJson(source);
    const approach = ['entrance', 'west_turn', 'room_1_junction'];
    expect(aStar(demo, 'entrance', 'room_1_door'), [
      ...approach,
      'room_1_door',
    ]);
    expect(aStar(demo, 'entrance', 'room_2_door'), [
      ...approach,
      'room_2_junction',
      'room_2_door',
    ]);
  });
}
