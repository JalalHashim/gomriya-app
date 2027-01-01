import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Native Apple MapKit view (iOS only). Tile providers were failing on
/// device, so iOS uses Apple's own map: cities/streets, the blue current
/// location dot, pinch zoom and drag — no third-party tiles involved.
/// The delivery pin is the fixed centre overlay in AddressPage; this view
/// reports its centre coordinate whenever the map moves.
class AppleMapController {
  MethodChannel? _channel;

  void _attach(MethodChannel channel) => _channel = channel;

  Future<void> move(double lat, double lng, double zoom) async {
    try {
      await _channel?.invokeMethod('move', {
        'lat': lat,
        'lng': lng,
        'spanMeters': spanMetersForZoom(zoom),
      });
    } catch (_) {}
  }

  Future<void> zoomBy(double delta) async {
    try {
      await _channel?.invokeMethod('zoomBy', {'factor': delta > 0 ? 0.5 : 2.0});
    } catch (_) {}
  }

  /// Approximate visible height in metres for a web-map zoom level.
  static double spanMetersForZoom(double zoom) =>
      (40075016.0 / math.pow(2, zoom)).clamp(120.0, 8000000.0);
}

class AppleMapView extends StatelessWidget {
  const AppleMapView({
    super.key,
    required this.controller,
    required this.lat,
    required this.lng,
    required this.zoom,
    required this.onCenterChanged,
  });

  final AppleMapController controller;
  final double lat;
  final double lng;
  final double zoom;
  final void Function(double lat, double lng) onCenterChanged;

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS) {
      return const SizedBox.shrink();
    }
    return UiKitView(
      viewType: 'gomriya/apple_map',
      creationParams: {
        'lat': lat,
        'lng': lng,
        'spanMeters': AppleMapController.spanMetersForZoom(zoom),
      },
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: (id) {
        final channel = MethodChannel('gomriya/apple_map_$id');
        controller._attach(channel);
        channel.setMethodCallHandler((call) async {
          if (call.method == 'centerChanged') {
            final args = Map<Object?, Object?>.from(call.arguments as Map);
            final la = (args['lat'] as num?)?.toDouble();
            final ln = (args['lng'] as num?)?.toDouble();
            if (la != null && ln != null && la.isFinite && ln.isFinite) {
              onCenterChanged(la, ln);
            }
          }
          return null;
        });
      },
    );
  }
}
