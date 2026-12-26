import 'dart:convert';
import 'dart:math';

/// Undirected walkable segments in SVG coordinates.
class RoutingGraph {
  final String? mapId;
  final Map<String, String> destinations;
  final Map<String, Point<double>> _points;
  final Map<String, Set<String>> _neighbors;

  RoutingGraph._(this._points, this._neighbors, this.mapId, this.destinations);

  Point<double> pointFor(String nodeId) => _points[nodeId]!;

  bool containsNode(String nodeId) => _points.containsKey(nodeId);

  factory RoutingGraph.fromJson(String source) {
    final data = jsonDecode(source) as Map<String, dynamic>;
    final nodes = data['nodes'] as Map<String, dynamic>;
    final points = <String, Point<double>>{};
    for (final entry in nodes.entries) {
      final coords = entry.value as List;
      points[entry.key] = Point(
        (coords[0] as num).toDouble(),
        (coords[1] as num).toDouble(),
      );
    }
    final neighbors = {for (final id in points.keys) id: <String>{}};
    for (final edge in data['edges'] as List) {
      final a = edge[0] as String;
      final b = edge[1] as String;
      if (!points.containsKey(a) || !points.containsKey(b)) {
        throw FormatException('Unknown node in edge $a — $b');
      }
      neighbors[a]!.add(b);
      neighbors[b]!.add(a);
    }
    final destinations = Map<String, String>.from(data['destinations'] ?? {});
    if (!destinations.keys.every(points.containsKey)) {
      throw const FormatException('Unknown destination node');
    }
    return RoutingGraph._(
      points,
      neighbors,
      data['mapId'] as String?,
      Map.unmodifiable(destinations),
    );
  }

  double _distance(String a, String b) => _points[a]!.distanceTo(_points[b]!);
}

/// Returns the shortest path including both endpoints, or null if either
/// endpoint is unknown or no walkable route connects them.
List<String>? aStar(RoutingGraph graph, String start, String destination) {
  if (!graph._points.containsKey(start) ||
      !graph._points.containsKey(destination)) {
    return null;
  }

  final open = {start};
  final cost = {start: 0.0};
  final previous = <String, String>{};
  // Straight-line distance never exceeds the remaining walkable distance.
  double estimate(String id) => cost[id]! + graph._distance(id, destination);

  while (open.isNotEmpty) {
    final current = open.reduce((a, b) => estimate(a) <= estimate(b) ? a : b);
    if (current == destination) {
      final path = [current];
      while (path.last != start) {
        path.add(previous[path.last]!);
      }
      return path.reversed.toList();
    }
    open.remove(current);
    for (final next in graph._neighbors[current]!) {
      final candidate = cost[current]! + graph._distance(current, next);
      if (candidate < (cost[next] ?? double.infinity)) {
        cost[next] = candidate;
        previous[next] = current;
        open.add(next);
      }
    }
  }
  return null;
}
