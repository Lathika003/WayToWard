import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'checkpoint_scanner.dart';
import 'map_registry.dart';
import 'routing.dart';

const _ink = Color(0xff123451);

class DemoMapScreen extends StatefulWidget {
  const DemoMapScreen({super.key, this.bundle, this.cameraBuilder});

  final AssetBundle? bundle;
  final CameraBuilder? cameraBuilder;

  @override
  State<DemoMapScreen> createState() => _DemoMapScreenState();
}

class _DemoMapScreenState extends State<DemoMapScreen> {
  late final _registry = _loadRegistry();
  BundledMap? _selected;

  Future<List<BundledMap>> _loadRegistry() async {
    final bundle = widget.bundle ?? rootBundle;
    return BundledMap.parseRegistry(
      await bundle.loadString('assets/maps.json', cache: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _registry,
      builder: (context, snapshot) {
        final maps = snapshot.data;
        if (maps == null) {
          return Scaffold(
            body: Center(
              child: snapshot.hasError
                  ? const Text('Could not load the map list.')
                  : const CircularProgressIndicator(),
            ),
          );
        }
        final current = _selected ?? maps.first;
        // A new floor owns its viewer, selection, checkpoint and assets.
        return _FloorScreen(
          key: ValueKey(current.id),
          current: current,
          maps: maps,
          onMapChanged: (map) => setState(() => _selected = map),
          bundle: widget.bundle,
          cameraBuilder: widget.cameraBuilder,
        );
      },
    );
  }
}

class _FloorScreen extends StatefulWidget {
  const _FloorScreen({
    super.key,
    required this.current,
    required this.maps,
    required this.onMapChanged,
    this.bundle,
    this.cameraBuilder,
  });

  final BundledMap current;
  final List<BundledMap> maps;
  final ValueChanged<BundledMap> onMapChanged;
  final AssetBundle? bundle;
  final CameraBuilder? cameraBuilder;

  @override
  State<_FloorScreen> createState() => _FloorScreenState();
}

class _FloorScreenState extends State<_FloorScreen> {
  final _view = TransformationController();
  Key _viewerKey = UniqueKey();

  void _reset() {
    // Recreate the viewer to cancel any ongoing fling.
    _view.value = Matrix4.identity();
    setState(() => _viewerKey = UniqueKey());
  }

  PictureInfo? _floor;
  List<MapLabel> _labels = [];
  late final Rect _bounds;
  RoutingGraph? _graph;
  String? _checkpoint;
  String get _start => _checkpoint ?? 'entrance';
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
    final map = widget.current;
    try {
      final svg = await bundle.loadString(map.svg, cache: false);
      _bounds = svgBounds(svg);
      final labels = parseLabels(
        await bundle.loadString(map.labels, cache: false),
        _bounds,
      );
      final floor = await vg.loadPicture(SvgStringLoader(svg), null);
      if (!mounted || floor.size != _bounds.size) {
        floor.picture.dispose();
        if (mounted) setState(() => _failed = true);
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
      final graph = map.parseGraph(
        await bundle.loadString(map.graph, cache: false),
        _bounds,
      );
      if (mounted) setState(() => _graph = graph);
    } catch (_) {
      // Keep the floor usable even if the graph is unavailable.
      if (mounted) setState(() => _graphFailed = true);
    }
  }

  Future<void> _scan() async {
    final id = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => CheckpointScanner(
          graph: _graph!,
          cameraBuilder: widget.cameraBuilder,
        ),
      ),
    );
    if (mounted && id != null) _setStart(id);
  }

  void _setStart(String? id) {
    setState(() {
      _checkpoint = id;
      _updateRoute();
    });
  }

  void _selectRoom(String? id) {
    setState(() {
      _destination = id;
      _updateRoute();
    });
  }

  Offset _position(String id) {
    final point = _graph!.pointFor(id);
    return Offset(point.x, point.y) - _bounds.topLeft;
  }

  void _updateRoute() {
    final graph = _graph!;
    final destination = _destination;
    _route = destination == null
        ? null
        : aStar(graph, _start, destination)?.map(_position).toList();
  }

  Widget _label(MapLabel label) {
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
    final rooms = _graph?.destinations ?? const <String, String>{};
    final location = rooms[_start] != null
        ? '${rooms[_start]} door'
        : _start[0].toUpperCase() + _start.substring(1).replaceAll('_', ' ');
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
              'Fictional demo floor plans',
              style: TextStyle(color: _ink, fontSize: 16),
            ),
            SingleChildScrollView(
              key: const PageStorageKey('map-selector'),
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<BundledMap>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                segments: [
                  for (final map in widget.maps)
                    ButtonSegment(value: map, label: Text(map.name)),
                ],
                selected: {widget.current},
                onSelectionChanged: (selection) =>
                    widget.onMapChanged(selection.single),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _checkpoint == null
                              ? 'Start'
                              : 'Last scanned location',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        Text(
                          location,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  if (_checkpoint != null)
                    TextButton(
                      onPressed: () => _setStart(null),
                      child: const Text('Reset to Entrance'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'Destination',
                border: const OutlineInputBorder(),
                filled: true,
                fillColor: Colors.white,
                errorText:
                    _graphFailed || (_destination != null && _route == null)
                    ? 'No route available.'
                    : null,
              ),
              items: [
                for (final room in rooms.entries)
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
                                  painter: _FloorPainter(
                                    floor,
                                    _route,
                                    _graph?.containsNode(_start) == true
                                        ? _position(_start)
                                        : null,
                                  ),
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
            Wrap(
              spacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _graph == null ? null : _scan,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan QR'),
                ),
                OutlinedButton.icon(
                  onPressed: floor == null ? null : _reset,
                  icon: const Icon(Icons.center_focus_strong),
                  label: const Text('Reset view'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FloorPainter extends CustomPainter {
  const _FloorPainter(this.floor, this.route, this.start);
  final Offset? start;
  final PictureInfo floor;
  final List<Offset>? route;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPicture(floor.picture);
    final points = route;
    final origin = start;
    if (origin == null) return;

    const blue = Color(0xff0057d9);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 8
      ..color = blue;
    if (points != null && points.length > 1) {
      canvas.drawPath(Path()..addPolygon(points, false), line);
    }

    final white = Paint()..color = Colors.white;
    final marker = Paint()..color = blue;
    canvas.drawCircle(origin, 11, white);
    canvas.drawCircle(origin, 8, marker);
    if (points == null) return;

    // Anchor the tip at the door. The body sits above a coincident start dot.
    canvas.save();
    canvas.translate(points.last.dx, points.last.dy);
    final pin = Path()
      ..moveTo(0, 0)
      ..cubicTo(-4, -5, -13, -13, -13, -21)
      ..arcToPoint(const Offset(13, -21), radius: const Radius.circular(13))
      ..cubicTo(13, -13, 4, -5, 0, 0)
      ..close();
    canvas.drawPath(
      pin,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 3,
    );
    canvas.drawPath(pin, Paint()..color = const Color(0xffcf142b));
    canvas.drawCircle(const Offset(0, -21), 5, white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FloorPainter oldDelegate) =>
      oldDelegate.floor != floor ||
      oldDelegate.route != route ||
      oldDelegate.start != start;
}
