import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'ui.dart';

// Map centres only; they never become a property's location by themselves.
const _cities = [('dammam', LatLng(26.434, 50.104)), ('khobar', LatLng(26.284, 50.208)), ('dhahran', LatLng(26.29, 50.114))];

TileLayer _tiles() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', maxZoom: 19, userAgentPackageName: 'sa.khazzan.customer',
    );

MarkerLayer _pin(LatLng at) => MarkerLayer(markers: [
      Marker(point: at, width: 44, height: 44, alignment: Alignment.topCenter, child: const Icon(Icons.location_on, size: 44, color: Color(0xFFC2410C))),
    ]);

class _Credit extends StatelessWidget {
  const _Credit();
  @override
  Widget build(BuildContext context) => const Align(
        alignment: Alignment.bottomRight,
        child: ColoredBox(
          color: Color(0xDDFFFFFF),
          child: Padding(padding: EdgeInsets.symmetric(horizontal: 6, vertical: 1), child: Text('© OpenStreetMap', textDirection: TextDirection.ltr, style: TextStyle(fontSize: 11))),
        ),
      );
}

/// A small still map with the chosen place.
class MapPreview extends StatelessWidget {
  const MapPreview(this.at, {super.key, required this.onTap});
  final LatLng at;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true, label: context.t('map_open'),
        child: GestureDetector(
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              height: 170,
              child: AbsorbPointer(
                child: FlutterMap(
                  key: ValueKey(at),
                  options: MapOptions(
                    initialCenter: at, initialZoom: 17, backgroundColor: pale,
                    interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
                  ),
                  children: [_tiles(), _pin(at), const _Credit()],
                ),
              ),
            ),
          ),
        ),
      );
}

/// Tap anywhere to place the pin. Returns the place, or nothing.
class MapPage extends StatefulWidget {
  const MapPage({super.key, this.start});
  final LatLng? start;
  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  final map = MapController();
  late LatLng? at = widget.start;

  @override
  void dispose() {
    map.dispose();
    super.dispose();
  }

  void _zoom(double by) => map.move(map.camera.center, (map.camera.zoom + by).clamp(5, 19));

  void _place(LatLng p) {
    setState(() => at = LatLng(double.parse(p.latitude.toStringAsFixed(6)), double.parse(p.longitude.toStringAsFixed(6))));
    // Come close enough to see the building, so a rough first tap is easy to correct.
    if (map.camera.zoom < 17) map.move(p, 17);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.t('location'), style: Theme.of(context).textTheme.titleMedium)),
        body: SafeArea(
          top: false,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 10, children: [
                Text(context.t('map_hint')),
                Row(spacing: 8, children: [
                  for (final (key, centre) in _cities)
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: wash, foregroundColor: ink, minimumSize: const Size.fromHeight(48), padding: EdgeInsets.zero,
                        ),
                        onPressed: () => map.move(centre, 14), child: FittedBox(child: Text(context.t(key))),
                      ),
                    ),
                ]),
              ]),
            ),
            Expanded(
              child: Stack(children: [
                FlutterMap(
                  mapController: map,
                  options: MapOptions(
                    initialCenter: at ?? const LatLng(26.35, 50.13), initialZoom: at == null ? 11 : 17, minZoom: 5, maxZoom: 19,
                    backgroundColor: pale, onTap: (_, p) => _place(p),
                    interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                  ),
                  children: [_tiles(), if (at != null) _pin(at!), const _Credit()],
                ),
                PositionedDirectional(
                  top: 12, end: 12,
                  child: Column(spacing: 8, children: [
                    for (final (icon, key, by) in const [(Icons.add, 'zoom_in', 1.0), (Icons.remove, 'zoom_out', -1.0)])
                      IconButton.filled(
                        style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: ink, minimumSize: const Size(48, 48)),
                        onPressed: () => _zoom(by), icon: Icon(icon), tooltip: context.t(key),
                      ),
                  ]),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(onPressed: at == null ? null : () => Navigator.pop(context, at), child: Text(context.t('map_use'))),
            ),
          ]),
        ),
      );
}
