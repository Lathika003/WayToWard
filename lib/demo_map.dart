import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'routing.dart';

const _ink = Color(0xff123451);
const _rooms = {
  'room_1_door': 'Lecture Room 1',
  'room_2_door': 'Lecture Room 2',
};

typedef _MapLabel = ({String text, double x, double y});

class DemoMapScreen extends StatefulWidget {
  const DemoMapScreen({super.key, this.bundle});

  final AssetBundle? bundle;

  @override
  State<DemoMapScreen> createState() => _DemoMapScreenState();
}

class _DemoMapScreenState extends State<DemoMapScreen> {
  final _view = TransformationController();
  Key _viewerKey = UniqueKey();

  void _reset() {
    // Recreate the viewer to cancel any ongoing fling.
    _view.value = Matrix4.identity();
    setState(() => _viewerKey = UniqueKey());
  }

  PictureInfo? _floor;
  List<_MapLabel> _labels = [];
  RoutingGraph? _graph;
  String? _destination;
  List<Offset>? _route;
  bool _failed = false;
  bool _graphFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bundle = widget.bundle ?? rootBundle;
    try {
      final data = jsonDecode(await bundle.loadString('assets/demo.json'));
      final labels = [
        for (final label in data['labels'] as List)
          (
            text: label['text'] as String,
            x: (label['x'] as num).toDouble(),
            y: (label['y'] as num).toDouble(),
          ),
      ];
      final floor = await vg.loadPicture(
        SvgAssetLoader('assets/demo.svg', assetBundle: widget.bundle),
        null,
      );
      if (!mounted) {
        floor.picture.dispose();
        return;
      }
      setState(() {
        _floor = floor;
        _labels = labels;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
      return;
    }
    try {
      final graph = RoutingGraph.fromJson(
        await bundle.loadString('assets/demo_graph.json'),
      );
      if (mounted) setState(() => _graph = graph);
    } catch (_) {
      // Keep the floor usable even if the graph is unavailable.
      if (mounted) setState(() => _graphFailed = true);
    }
  }

  void _selectRoom(String? id) {
    if (id == null) return;
    final graph = _graph!;
    final path = aStar(graph, 'entrance', id);
    setState(() {
      _destination = id;
      _route = path?.map((node) {
        final point = graph.pointFor(node);
        return Offset(point.x, point.y);
      }).toList();
    });
  }

  Widget _label(_MapLabel label) {
    // Leave room for the route along the corridor centerline.
    final lift = _route != null && label.text == 'Corridor' ? 20.0 : 0.0;
    return Positioned(
      left: label.x,
      top: label.y - lift,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: Text(
          label.text,
          textScaler: TextScaler.noScaling,
          style: const TextStyle(
            color: _ink,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _floor?.picture.dispose();
    _view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final floor = _floor;
    return Scaffold(
      body: SafeArea(
        minimum: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text(
              'WayToWard',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            const Text(
              'Demo — not a real building',
              style: TextStyle(color: _ink, fontSize: 16),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Destination from Entrance',
                border: const OutlineInputBorder(),
                filled: true,
                fillColor: Colors.white,
                errorText:
                    _graphFailed || (_destination != null && _route == null)
                    ? 'No route available.'
                    : null,
              ),
              items: [
                for (final room in _rooms.entries)
                  DropdownMenuItem(value: room.key, child: Text(room.value)),
              ],
              onChanged: _graph == null ? null : _selectRoom,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: Center(
                  child: _failed
                      ? const Text('Could not load the demo map.')
                      : floor == null
                      ? const CircularProgressIndicator()
                      : InteractiveViewer(
                          key: _viewerKey,
                          transformationController: _view,
                          boundaryMargin: const EdgeInsets.all(100),
                          maxScale: 6,
                          child: SizedBox.expand(
                            child: FittedBox(
                              child: SizedBox.fromSize(
                                size: floor.size,
                                child: CustomPaint(
                                  painter: _FloorPainter(floor, _route),
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      for (final label in _labels)
                                        _label(label),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: floor == null ? null : _reset,
              icon: const Icon(Icons.center_focus_strong),
              label: const Text('Reset view'),
              style: FilledButton.styleFrom(minimumSize: const Size(180, 48)),
            ),
          ],
        ),
      ),
    );
  }
}

class _FloorPainter extends CustomPainter {
  const _FloorPainter(this.floor, this.route);
  final PictureInfo floor;
  final List<Offset>? route;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPicture(floor.picture);
    final points = route;
    if (points == null) return;

    const blue = Color(0xff0057d9);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 8
      ..color = blue;
    canvas.drawPath(Path()..addPolygon(points, false), line);

    final white = Paint()..color = Colors.white;
    final marker = Paint()..color = blue;
    canvas.drawCircle(points.first, 11, white);
    canvas.drawCircle(points.first, 8, marker);
    canvas.drawCircle(points.last, 15, white);
    canvas.drawCircle(points.last, 12, marker);
    canvas.drawCircle(points.last, 5, white);
  }

  @override
  bool shouldRepaint(_FloorPainter oldDelegate) =>
      oldDelegate.floor != floor || oldDelegate.route != route;
}
