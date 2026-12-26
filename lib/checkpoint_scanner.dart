import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'routing.dart';

String? checkpointNode(String? raw, RoutingGraph graph) {
  if (graph.mapId == null) return null;
  final prefix = 'waytoward:v1:${graph.mapId}:';
  if (raw == null || !raw.startsWith(prefix)) return null;
  final id = raw.substring(prefix.length);
  return graph.containsNode(id) ? id : null;
}

typedef CameraBuilder = Widget Function(ValueChanged<BarcodeCapture> onDetect);

class CheckpointScanner extends StatefulWidget {
  const CheckpointScanner({super.key, required this.graph, this.cameraBuilder});

  final RoutingGraph graph;
  final CameraBuilder? cameraBuilder;

  @override
  State<CheckpointScanner> createState() => _CheckpointScannerState();
}

class _CheckpointScannerState extends State<CheckpointScanner> {
  bool _finished = false;
  String _message = 'Point the camera at a WayToWard checkpoint.';

  bool get _active =>
      mounted && !_finished && ModalRoute.of(context)?.isCurrent == true;

  void _finish([String? id]) {
    if (!_active) return;
    _finished = true;
    Navigator.pop(context, id);
  }

  void _showMessage(String message) {
    if (_active && message != _message) setState(() => _message = message);
  }

  void _detect(BarcodeCapture capture) {
    if (!_active) return;
    for (final code in capture.barcodes) {
      if (code.format != BarcodeFormat.qrCode) continue;
      final id = checkpointNode(code.rawValue, widget.graph);
      if (id != null) {
        _finish(id);
        return;
      }
    }
    _showMessage('Invalid checkpoint. Try another WayToWard QR code.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Scan QR'),
        actions: [TextButton(onPressed: _finish, child: const Text('Cancel'))],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              // The internal controller follows app lifecycle and is disposed
              // by MobileScanner when this route closes.
              child:
                  widget.cameraBuilder?.call(_detect) ??
                  MobileScanner(
                    onDetect: _detect,
                    onDetectError: (_, _) => _showMessage(
                      'Could not read the code. Try again or cancel.',
                    ),
                    errorBuilder: (_, error) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          error.errorCode ==
                                  MobileScannerErrorCode.permissionDenied
                              ? 'Camera access denied. Allow camera access in Android settings, then reopen the scanner.'
                              : 'Camera unavailable. Cancel and try again.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Semantics(liveRegion: true, child: Text(_message)),
            ),
          ],
        ),
      ),
    );
  }
}
