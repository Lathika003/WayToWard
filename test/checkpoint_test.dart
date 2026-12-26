import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:way_to_ward/checkpoint_scanner.dart';
import 'package:way_to_ward/routing.dart';

void main() {
  final graph = RoutingGraph.fromJson(
    File('assets/demo_graph.json').readAsStringSync(),
  );

  test('accepts exact demo checkpoint payloads', () {
    for (final id in ['entrance', 'west_turn', 'east_turn', 'room_1_door']) {
      expect(checkpointNode('waytoward:v1:demo:$id', graph), id);
    }
  });

  test('rejects links, unknown nodes and malformed payloads', () {
    for (final raw in [
      null,
      '',
      'entrance',
      'https://example.org/waytoward:v1:demo:entrance',
      'waytoward:v1:demo:https://example.org',
      'waytoward:v2:demo:entrance',
      'waytoward:v1:other:entrance',
      'waytoward:v1:demo:',
      'waytoward:v1:demo:unknown',
      'waytoward:v1:demo:Entrance',
      'waytoward:v1:demo:entrance:extra',
      'waytoward:v1:demo:entrance\n',
      ' waytoward:v1:demo:entrance',
    ]) {
      expect(checkpointNode(raw, graph), isNull, reason: raw);
    }
  });
}
