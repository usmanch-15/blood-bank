import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

/// Shared OpenStreetMap helpers (flutter_map). No API key is needed.
///
/// OSM tile usage policy: send a real user agent and show attribution.
class OsmMap {
  OsmMap._();

  /// Identifies the app to the OSM tile servers (Android applicationId).
  static const String userAgentPackageName = 'com.example.bloodbank';

  static const String tileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Fallback centre (Lahore) when no location is known.
  static const LatLng defaultCenter = LatLng(31.5204, 74.3587);

  static TileLayer tileLayer() => TileLayer(
        urlTemplate: tileUrl,
        userAgentPackageName: userAgentPackageName,
        maxNativeZoom: 19,
      );

  /// Required "© OpenStreetMap contributors" credit.
  static Widget attribution() => SimpleAttributionLayer(
        // Licence credit stays in English (OSM attribution requirement).
        builder: (context) => Semantics(
          link: true,
          child: GestureDetector(
            onTap: () => launchUrl(
              Uri.parse('https://www.openstreetmap.org/copyright'),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('© OpenStreetMap contributors',
                textDirection: TextDirection.ltr,
                style: TextStyle(fontSize: 11)),
          ),
        ),
      );

  /// Opens turn-by-turn directions to [lat],[lng] in an installed maps app
  /// (geo: URI), falling back to openstreetmap.org in the browser.
  static Future<bool> openDirections(double lat, double lng,
      {String label = ''}) async {
    final q = label.isEmpty ? '$lat,$lng' : '$lat,$lng(${Uri.encodeComponent(label)})';
    final geo = Uri.parse('geo:$lat,$lng?q=$q');
    try {
      if (await launchUrl(geo, mode: LaunchMode.externalApplication)) {
        return true;
      }
    } catch (_) {
      // No app handles geo: — fall through to the web.
    }
    final web = Uri.parse(
        'https://www.openstreetmap.org/directions?route=%3B$lat%2C$lng#map=15/$lat/$lng');
    return launchUrl(web, mode: LaunchMode.externalApplication);
  }
}

/// Classic map pin.
class MapPin extends StatelessWidget {
  const MapPin({super.key, this.color = Colors.red, this.icon = Icons.location_on, this.size = 44});
  final Color color;
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Icon(icon, color: color, size: size, shadows: const [Shadow(blurRadius: 4, color: Colors.black26)]);
}

/// Round badge with a blood group, used as a donor marker.
class BloodGroupBadge extends StatelessWidget {
  const BloodGroupBadge({super.key, required this.bloodGroup, this.color = const Color(0xFFDC143C), this.size = 40});
  final String bloodGroup;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black26)],
      ),
      child: FittedBox(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Text(
            bloodGroup.isEmpty ? '?' : bloodGroup,
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}

/// A small, non-interactive map preview with a single pin.
class StaticPinMap extends StatelessWidget {
  const StaticPinMap({super.key, required this.point, this.height = 160, this.zoom = 15});
  final LatLng point;
  final double height;
  final double zoom;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: height,
        child: FlutterMap(
          options: MapOptions(
            initialCenter: point,
            initialZoom: zoom,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
          ),
          children: [
            OsmMap.tileLayer(),
            MarkerLayer(markers: [
              Marker(point: point, width: 44, height: 44, alignment: Alignment.topCenter, child: const MapPin()),
            ]),
            OsmMap.attribution(),
          ],
        ),
      ),
    );
  }
}
