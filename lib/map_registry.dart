import 'dart:convert';
import 'dart:ui';

import 'routing.dart';

typedef MapLabel = ({String text, double x, double y});

class BundledMap {
  const BundledMap._(this.id, this.name, this.svg, this.labels, this.graph);

  final String id;
  final String name;
  final String svg;
  final String labels;
  final String graph;

  static List<BundledMap> parseRegistry(String source) {
    final data = jsonDecode(source);
    if (data is! Map || data['version'] is! int || data['version'] != 1) {
      throw const FormatException('Unsupported map registry version');
    }
    final entries = data['maps'];
    if (entries is! List || entries.isEmpty) {
      throw const FormatException('Expected at least one map');
    }
    final ids = <String>{};
    final paths = <String>{'assets/maps.json'};
    String asset(Object? path, String extension) {
      if (path is! String ||
          !RegExp(r'^assets/[A-Za-z0-9_-]+\.(svg|json)$').hasMatch(path) ||
          !path.endsWith(extension) ||
          !paths.add(path)) {
        throw FormatException('Invalid or reused map asset: $path');
      }
      return path;
    }

    return List.unmodifiable(
      entries.map((entry) {
        if (entry is! Map) throw const FormatException('Expected a map entry');
        final id = entry['id'];
        final name = entry['name'];
        if (id is! String ||
            !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id) ||
            !ids.add(id)) {
          throw FormatException('Invalid or duplicate map ID: $id');
        }
        if (name is! String || name.trim().isEmpty) {
          throw FormatException('Missing display name for $id');
        }
        return BundledMap._(
          id,
          name.trim(),
          asset(entry['svg'], '.svg'),
          asset(entry['labels'], '.json'),
          asset(entry['graph'], '.json'),
        );
      }),
    );
  }

  RoutingGraph parseGraph(String source, Rect bounds) {
    final data = jsonDecode(source);
    if (data is! Map<String, dynamic> || data['mapId'] != id) {
      throw const FormatException('Graph does not match the map');
    }
    final box = data['viewBox'];
    if (box is! List ||
        box.length != 4 ||
        box[0] != bounds.left ||
        box[1] != bounds.top ||
        box[2] != bounds.width ||
        box[3] != bounds.height) {
      throw const FormatException('Graph and SVG viewBox differ');
    }
    final result = RoutingGraph.fromData(data);
    if (!result.containsNode('entrance') || result.destinations.isEmpty) {
      throw const FormatException('Missing entrance or destinations');
    }
    for (final id in (data['nodes'] as Map).keys) {
      final point = result.pointFor(id);
      _checkPosition(bounds, point.x, point.y);
    }
    return result;
  }
}

// PictureInfo exposes the rendered size but not the SVG coordinate origin.
Rect svgBounds(String source) {
  // Floor plans are self-contained. Only local fragment references are valid.
  if (RegExp(
    r'''\bhref\s*=\s*["'](?!#)''',
    caseSensitive: false,
  ).hasMatch(source)) {
    throw const FormatException('External SVG reference');
  }
  final root = RegExp(r'<svg\s[^>]*>').firstMatch(source)?.group(0);
  final raw = RegExp(
    r'''[\s]viewBox\s*=\s*["']([^"']+)["']''',
  ).firstMatch(root ?? '')?.group(1);
  if (raw == null) throw const FormatException('Missing SVG viewBox');
  final box = raw.trim().split(RegExp(r'[\s,]+')).map(double.parse).toList();
  if (box.length != 4 ||
      !box.every((n) => n.isFinite) ||
      box[2] <= 0 ||
      box[3] <= 0) {
    throw const FormatException('Invalid SVG viewBox');
  }
  return Rect.fromLTWH(box[0], box[1], box[2], box[3]);
}

void _checkPosition(Rect bounds, double x, double y) {
  // Doors and entrances can sit exactly on the outer boundary.
  if (!x.isFinite ||
      !y.isFinite ||
      x < bounds.left ||
      x > bounds.right ||
      y < bounds.top ||
      y > bounds.bottom) {
    throw const FormatException('Position outside the SVG viewBox');
  }
}

List<MapLabel> parseLabels(String source, Rect bounds) {
  final data = jsonDecode(source);
  if (data is! Map || data['labels'] is! List) {
    throw const FormatException('Expected a labels array');
  }
  return (data['labels'] as List).map((label) {
    if (label case {
      'text': String text,
      'x': num x,
      'y': num y,
    } when text.trim().isNotEmpty) {
      _checkPosition(bounds, x.toDouble(), y.toDouble());
      return (
        text: text,
        x: x.toDouble() - bounds.left,
        y: y.toDouble() - bounds.top,
      );
    }
    throw const FormatException('Invalid map label');
  }).toList();
}
