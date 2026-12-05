import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';

import '../../constants/app_colors.dart';
import '../../utils/location_helper.dart';
import '../../widgets/osm_map.dart';

/// What [HospitalLocationPickerScreen] returns via `Navigator.pop`.
class HospitalLocation {
  const HospitalLocation({
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
  });

  final String name;
  final String address;
  final double lat;
  final double lng;

  LatLng get latLng => LatLng(lat, lng);
}

/// Pick a hospital / meeting point: search (geocoding), tap the map, or use
/// the current location. Returns a [HospitalLocation] or null.
class HospitalLocationPickerScreen extends StatefulWidget {
  const HospitalLocationPickerScreen({
    super.key,
    this.initial,
    this.title = 'Choose hospital location',
    this.nameLabel = 'Hospital name',
  });

  final HospitalLocation? initial;
  final String title;
  final String nameLabel;

  @override
  State<HospitalLocationPickerScreen> createState() =>
      _HospitalLocationPickerScreenState();
}

class _HospitalLocationPickerScreenState
    extends State<HospitalLocationPickerScreen> {
  final _mapController = MapController();
  final _searchCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  LatLng? _pin;
  bool _searching = false;
  bool _locating = false;
  bool _resolvingAddress = false;
  String? _error;
  int _addressLookupId = 0;

  @override
  void initState() {
    super.initState();
    final i = widget.initial;
    if (i != null) {
      _pin = i.latLng;
      _nameCtrl.text = i.name;
      _addressCtrl.text = i.address;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _searchCtrl.text.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final query = q.toLowerCase().contains('pakistan') ? q : '$q, Pakistan';
      final results = await locationFromAddress(query);
      if (!mounted) return;
      if (results.isEmpty) {
        setState(() => _error = 'No place found for "$q". Try another name or tap the map.');
        return;
      }
      final r = results.first;
      if (_nameCtrl.text.trim().isEmpty) _nameCtrl.text = q;
      _setPin(LatLng(r.latitude, r.longitude), move: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error =
          'Search is unavailable right now. Tap the map to drop a pin instead.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _useCurrentLocation() async {
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      final p = await LocationHelper.getCurrentLocation();
      if (!mounted) return;
      if (p == null) {
        setState(() => _error = 'Could not get your location.');
        return;
      }
      _setPin(LatLng(p.latitude, p.longitude), move: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _setPin(LatLng p, {bool move = false}) {
    setState(() => _pin = p);
    if (move) _mapController.move(p, 16);
    _reverseGeocode(p);
  }

  Future<void> _reverseGeocode(LatLng p) async {
    final id = ++_addressLookupId;
    setState(() => _resolvingAddress = true);
    final address =
        await LocationHelper.getAddressFromCoordinates(p.latitude, p.longitude);
    if (!mounted || id != _addressLookupId) return;
    setState(() {
      _resolvingAddress = false;
      if (address != null && address.isNotEmpty) _addressCtrl.text = address;
    });
  }

  void _confirm() {
    final pin = _pin;
    final name = _nameCtrl.text.trim();
    if (pin == null) {
      setState(() => _error = 'Drop a pin on the map first.');
      return;
    }
    if (name.isEmpty) {
      setState(() => _error = 'Enter the ${widget.nameLabel.toLowerCase()}.');
      return;
    }
    Navigator.of(context).pop(HospitalLocation(
      name: name,
      address: _addressCtrl.text.trim(),
      lat: pin.latitude,
      lng: pin.longitude,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final pin = _pin;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                labelText: 'Search hospital or area',
                hintText: 'e.g. Mayo Hospital Lahore',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2)),
                      )
                    : IconButton(
                        tooltip: 'Search',
                        icon: const Icon(Icons.arrow_forward),
                        onPressed: _search,
                      ),
              ),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: pin ?? OsmMap.defaultCenter,
                    initialZoom: pin != null ? 16 : 12,
                    onTap: (_, p) => _setPin(p),
                  ),
                  children: [
                    OsmMap.tileLayer(),
                    if (pin != null)
                      MarkerLayer(markers: [
                        Marker(
                          point: pin,
                          width: 48,
                          height: 48,
                          alignment: Alignment.topCenter,
                          child: const MapPin(size: 48),
                        ),
                      ]),
                    OsmMap.attribution(),
                  ],
                ),
                Positioned(
                  right: 12,
                  top: 12,
                  child: FloatingActionButton.small(
                    heroTag: 'picker-my-location',
                    tooltip: 'Use my current location',
                    onPressed: _locating ? null : _useCurrentLocation,
                    child: _locating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.my_location),
                  ),
                ),
                if (pin == null)
                  Positioned(
                    left: 12,
                    right: 64,
                    top: 12,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text('Tap the map to place the pin',
                            style: Theme.of(context).textTheme.bodySmall),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(_error!,
                          style: const TextStyle(color: AppColors.error)),
                    ),
                  TextField(
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: widget.nameLabel,
                      prefixIcon: const Icon(Icons.local_hospital_outlined),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _addressCtrl,
                    decoration: InputDecoration(
                      labelText: 'Address',
                      prefixIcon: const Icon(Icons.place_outlined),
                      isDense: true,
                      suffixIcon: _resolvingAddress
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2)),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: pin == null ? null : _confirm,
                    icon: const Icon(Icons.check),
                    label: const Text('Use this location'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
