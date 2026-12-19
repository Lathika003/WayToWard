import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

const _ink = Color(0xff123451);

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
  List<Widget> _labels = [];
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = jsonDecode(
        await (widget.bundle ?? rootBundle).loadString('assets/demo.json'),
      );
      final labels = [
        for (final label in data['labels'] as List)
          Positioned(
            left: (label['x'] as num).toDouble(),
            top: (label['y'] as num).toDouble(),
            child: FractionalTranslation(
              translation: const Offset(-0.5, -0.5),
              child: Text(
                label['text'],
                textScaler: TextScaler.noScaling,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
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
    }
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
                                  painter: _FloorPainter(floor),
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: _labels,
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
  const _FloorPainter(this.floor);
  final PictureInfo floor;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPicture(floor.picture);

  @override
  bool shouldRepaint(_FloorPainter oldDelegate) => oldDelegate.floor != floor;
}

