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
    final data = jsonDecode(source);
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Invalid graph');
    }
    return RoutingGraph.fromData(data);
  }

  factory RoutingGraph.fromData(Map<String, dynamic> data) {
    final nodes = data['nodes'];
    final edges = data['edges'];
    if (nodes is! Map<String, dynamic> || edges is! List) {
      throw const FormatException('Expected nodes and edges');
    }
    final points = <String, Point<double>>{};
    final validId = RegExp(r'^[A-Za-z0-9_-]+$');
    for (final entry in nodes.entries) {
      if (entry.value case [
        num x,
        num y,
      ] when x.isFinite && y.isFinite && validId.hasMatch(entry.key)) {
        points[entry.key] = Point(x.toDouble(), y.toDouble());
      } else {
        throw FormatException('Invalid node: ${entry.key}');
      }
    }
    final neighbors = {for (final id in points.keys) id: <String>{}};
    for (final edge in edges) {
      if (edge case [String a, String b]
          when a != b &&
              points.containsKey(a) &&
              points.containsKey(b) &&
              !neighbors[a]!.contains(b)) {
        neighbors[a]!.add(b);
        neighbors[b]!.add(a);
      } else {
        throw FormatException('Invalid or duplicate edge: $edge');
      }
    }
    final destinations = data['destinations'] ?? <String, String>{};
    if (destinations is! Map<String, dynamic> ||
        !destinations.keys.every(points.containsKey) ||
        !destinations.values.every((v) => v is String && v.trim().isNotEmpty)) {
      throw const FormatException('Invalid destination');
    }
    return RoutingGraph._(
      points,
      neighbors,
      data['mapId'] as String?,
      Map<String, String>.unmodifiable(destinations),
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
