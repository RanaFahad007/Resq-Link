import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../theme/app_theme.dart';

class MapPin {
  const MapPin(this.lat, this.lng, this.label, this.icon, [this.color = AppColors.blue]);
  final double lat;
  final double lng;
  final String label;
  final IconData icon;
  final Color color;
  LatLng get point => LatLng(lat, lng);
}

/// OpenStreetMap with pins and a route. With [onTap] it picks a place.
class LiveMap extends StatefulWidget {
  const LiveMap({required this.pins, this.route = const [], this.onTap, this.height = 260, super.key});

  final List<MapPin> pins;
  final List<(double, double)> route;
  final void Function(double lat, double lng)? onTap;
  final double height;

  /// Widget tests have no network, so they switch the map pictures off.
  @visibleForTesting
  static bool showTiles = true;

  @override
  State<LiveMap> createState() => _LiveMapState();
}

class _LiveMapState extends State<LiveMap> {
  static const _lahore = LatLng(31.5204, 74.3587);

  final _map = MapController();
  bool _ready = false;

  List<LatLng> get _points => [
    for (final p in widget.pins) p.point,
    for (final (lat, lng) in widget.route) LatLng(lat, lng),
  ];

  CameraFit? get _fit => _points.length < 2
      ? null
      : CameraFit.coordinates(coordinates: _points, padding: const EdgeInsets.all(42), maxZoom: 16);

  /// Brings a vehicle or a newly chosen place back into view, and otherwise
  /// leaves the map where the person put it.
  @override
  void didUpdateWidget(LiveMap old) {
    super.didUpdateWidget(old);
    if (!_ready || _points.every(_map.camera.visibleBounds.contains)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final fit = _fit;
      fit == null ? _map.move(_points.first, 15) : _map.fitCamera(fit);
    });
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Map. ${widget.pins.map((p) => p.label).join('. ')}',
    child: ClipRRect(
      borderRadius: appRadius(),
      child: SizedBox(
        height: widget.height,
        child: FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: widget.pins.firstOrNull?.point ?? _lahore,
            initialZoom: 14,
            initialCameraFit: _fit,
            onMapReady: () => _ready = true,
            minZoom: 3,
            maxZoom: 18,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onTap: widget.onTap == null ? null : (_, at) => widget.onTap!(at.latitude, at.longitude),
          ),
          children: [
            if (LiveMap.showTiles)
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'pk.edu.resqlink.resqlink',
              ),
            if (widget.route.length > 1)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: [for (final (lat, lng) in widget.route) LatLng(lat, lng)],
                    strokeWidth: 5,
                    color: AppColors.blue.withValues(alpha: .75),
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                for (final p in widget.pins)
                  Marker(
                    point: p.point,
                    width: 40,
                    height: 40,
                    child: Tooltip(
                      message: p.label,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: p.color,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2.5),
                          boxShadow: const [BoxShadow(blurRadius: 6, color: Color(0x55000000))],
                        ),
                        child: Icon(p.icon, color: Colors.white, size: 21),
                      ),
                    ),
                  ),
              ],
            ),
            SimpleAttributionLayer(
              backgroundColor: const Color(0xddffffff),
              foregroundColor: AppColors.ink,
              builder: (_) => const Text('© OpenStreetMap contributors'),
            ),
          ],
        ),
      ),
    ),
  );
}
