import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';

import '../../constants/app_colors.dart';
import '../../services/hospital_service.dart';
import '../../utils/location_helper.dart';
import '../../widgets/osm_map.dart';
import '../../l10n/app_localizations.dart';

/// What [HospitalLocationPickerScreen] returns via `Navigator.pop`.
class HospitalLocation {
  const HospitalLocation({
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    this.hospitalId,
  });

  final String name;
  final String address;
  final double lat;
  final double lng;

  /// Set when the user picked a listed `hospitals/{id}` entry.
  final String? hospitalId;

  LatLng get latLng => LatLng(lat, lng);
}

/// Pick a hospital / meeting point. Search looks in the `hospitals`
/// directory first (prefix on `nameLower`, as you type), then places:
/// the platform geocoder on Android, Nominatim (OpenStreetMap) on Web or when
/// the geocoder fails. The user can also tap the map or use the current
/// location. A place that is not in the directory can be suggested to admins.
/// Returns a [HospitalLocation] or null.
class HospitalLocationPickerScreen extends StatefulWidget {
  const HospitalLocationPickerScreen({
    super.key,
    this.initial,
    this.title,
    this.nameLabel,
    this.allowSuggest = true,
  });

  final HospitalLocation? initial;

  /// Offer "Suggest this hospital" for places not in the directory.
  final bool allowSuggest;

  /// Defaults to the localised "Choose hospital location".
  final String? title;

  /// Defaults to the localised "Hospital name".
  final String? nameLabel;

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

  final _hospitals = HospitalService();
  static final _nominatim = NominatimClient();

  LatLng? _pin;
  String? _hospitalId;
  String? _listedName;
  List<HospitalModel> _listed = const [];
  List<PlaceResult> _places = const [];
  Timer? _debounce;
  int _listedLookupId = 0;
  bool _suggesting = false;
  bool _suggested = false;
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
      _hospitalId = i.hospitalId;
      _listedName = i.hospitalId == null ? null : i.name;
    }
    _nameCtrl.addListener(_onNameEdited);
  }

  /// Editing the name of a listed hospital turns it into a custom place.
  void _onNameEdited() {
    if (_hospitalId != null && _nameCtrl.text.trim() != _listedName) {
      setState(() {
        _hospitalId = null;
        _listedName = null;
      });
    }
  }

  void _onQueryChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _searchListed(q),
    );
  }

  Future<void> _searchListed(String q) async {
    final id = ++_listedLookupId;
    try {
      final found = await _hospitals.searchListed(q);
      if (!mounted || id != _listedLookupId) return;
      setState(() => _listed = found);
    } catch (_) {
      // Directory search is best-effort; place search still works.
    }
  }

  /// Places for [query]: Nominatim on Web (no geocoding plugin there) and as
  /// a fallback when the platform geocoder fails or finds nothing.
  Future<List<PlaceResult>> _findPlaces(String q) async {
    final query = q.toLowerCase().contains('pakistan') ? q : '$q, Pakistan';
    if (!kIsWeb) {
      try {
        final r = await locationFromAddress(query);
        if (r.isNotEmpty) {
          return [
            PlaceResult(
              name: q,
              address: '',
              lat: r.first.latitude,
              lng: r.first.longitude,
            ),
          ];
        }
      } catch (_) {
        // Fall through to Nominatim.
      }
    }
    return _nominatim.search(q);
  }

  void _pickListed(HospitalModel h) {
    FocusScope.of(context).unfocus();
    final name = h.displayName(urdu: context.l10n.isUrdu);
    _nameCtrl.text = name;
    _addressCtrl.text = [
      h.address,
      h.city,
    ].where((s) => s.trim().isNotEmpty).join(', ');
    setState(() {
      _hospitalId = h.id;
      _listedName = name;
      _listed = const [];
      _places = const [];
      _error = null;
      _pin = LatLng(h.lat, h.lng);
    });
    _mapController.move(LatLng(h.lat, h.lng), 16);
  }

  void _pickPlace(PlaceResult p) {
    FocusScope.of(context).unfocus();
    setState(() {
      _places = const [];
      _listed = const [];
    });
    _nameCtrl.text = p.name;
    if (p.address.isNotEmpty) _addressCtrl.text = p.address;
    _setPin(LatLng(p.lat, p.lng), move: true, lookupAddress: p.address.isEmpty);
  }

  Future<void> _suggest() async {
    final pin = _pin;
    final name = _nameCtrl.text.trim();
    final l = context.l10n;
    if (pin == null || name.length < 2) {
      setState(() => _error = l.t('maps.enterHospitalName'));
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _suggesting = true);
    try {
      await _hospitals.suggestHospital(
        name: name,
        address: _addressCtrl.text,
        lat: pin.latitude,
        lng: pin.longitude,
      );
      if (!mounted) return;
      setState(() => _suggested = true);
      messenger.showSnackBar(
        SnackBar(content: Text(l.t('hospitals.suggest.sent'))),
      );
    } on ServerActionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.m(e.message))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.t('common.error'))));
    } finally {
      if (mounted) setState(() => _suggesting = false);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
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
    _debounce?.cancel();
    setState(() {
      _searching = true;
      _error = null;
      _places = const [];
    });
    await _searchListed(q);
    try {
      final results = await _findPlaces(q);
      if (!mounted) return;
      if (results.isEmpty && _listed.isEmpty) {
        setState(() => _error = context.l10n.t('maps.noPlace', {'query': q}));
        return;
      }
      if (results.length == 1 && _listed.isEmpty) {
        _pickPlace(results.first);
        return;
      }
      setState(() => _places = results);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = context.l10n.t('maps.searchUnavailable'));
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
        setState(() => _error = context.l10n.t('maps.locationFailed'));
        return;
      }
      _setPin(LatLng(p.latitude, p.longitude), move: true);
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = context.l10n.m(
          e.toString().replaceFirst('Exception: ', ''),
        ),
      );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _setPin(LatLng p, {bool move = false, bool lookupAddress = true}) {
    setState(() {
      _pin = p;
      _hospitalId = null;
      _listedName = null;
      _suggested = false;
    });
    if (move) _mapController.move(p, 16);
    if (lookupAddress) _reverseGeocode(p);
  }

  Future<void> _reverseGeocode(LatLng p) async {
    final id = ++_addressLookupId;
    setState(() => _resolvingAddress = true);
    final address = await LocationHelper.getAddressFromCoordinates(
      p.latitude,
      p.longitude,
    );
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
      setState(() => _error = context.l10n.t('maps.dropPinFirst'));
      return;
    }
    if (name.isEmpty) {
      setState(
        () => _error = widget.nameLabel == null
            ? context.l10n.t('maps.enterHospitalName')
            : context.l10n.t('maps.enterField', {'field': widget.nameLabel}),
      );
      return;
    }
    Navigator.of(context).pop(
      HospitalLocation(
        name: name,
        address: _addressCtrl.text.trim(),
        lat: pin.latitude,
        lng: pin.longitude,
        hospitalId: _hospitalId,
      ),
    );
  }

  Widget _results(BuildContext context) {
    final l = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 260),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            if (_listed.isNotEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
                child: Text(
                  l.t('hospitals.picker.listed'),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            for (final h in _listed)
              ListTile(
                dense: true,
                leading: Icon(
                  h.verified ? Icons.verified : Icons.local_hospital_outlined,
                  color: h.verified
                      ? AppColors.success
                      : scheme.onSurfaceVariant,
                ),
                title: Text(h.displayName(urdu: l.isUrdu)),
                subtitle: Text(
                  h.verified
                      ? l.t('hospitals.verifiedIn', {'city': h.city})
                      : h.city,
                ),
                onTap: () => _pickListed(h),
              ),
            if (_places.isNotEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
                child: Text(
                  l.t('hospitals.picker.places'),
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            for (final p in _places)
              ListTile(
                dense: true,
                leading: const Icon(Icons.place_outlined),
                title: Text(p.name),
                subtitle: p.address.isEmpty
                    ? null
                    : Text(
                        p.address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                onTap: () => _pickPlace(p),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pin = _pin;
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? l.t('maps.pickerTitle'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 4),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              onChanged: _onQueryChanged,
              decoration: InputDecoration(
                labelText: l.t('maps.searchLabel'),
                hintText: l.t('maps.searchHint'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        tooltip: l.t('common.search'),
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
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: pin,
                            width: 48,
                            height: 48,
                            alignment: Alignment.topCenter,
                            child: const MapPin(size: 48),
                          ),
                        ],
                      ),
                    OsmMap.attribution(),
                  ],
                ),
                PositionedDirectional(
                  end: 12,
                  top: 12,
                  child: FloatingActionButton.small(
                    heroTag: 'picker-my-location',
                    tooltip: l.t('maps.useMyLocation'),
                    onPressed: _locating ? null : _useCurrentLocation,
                    child: _locating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location),
                  ),
                ),
                if (_listed.isNotEmpty || _places.isNotEmpty)
                  PositionedDirectional(
                    start: 12,
                    end: 64,
                    top: 12,
                    child: _results(context),
                  )
                else if (pin == null)
                  PositionedDirectional(
                    start: 12,
                    end: 64,
                    top: 12,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text(
                          l.t('maps.tapToPin'),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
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
                      padding: const EdgeInsetsDirectional.only(bottom: 8),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AppColors.error),
                      ),
                    ),
                  TextField(
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: widget.nameLabel ?? l.t('maps.hospitalName'),
                      prefixIcon: const Icon(Icons.local_hospital_outlined),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _addressCtrl,
                    decoration: InputDecoration(
                      labelText: l.t('maps.address'),
                      prefixIcon: const Icon(Icons.place_outlined),
                      isDense: true,
                      suffixIcon: _resolvingAddress
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),
                  if (_hospitalId != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: 6),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.verified_outlined,
                            size: 16,
                            color: AppColors.success,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              l.t('hospitals.picker.fromDirectory'),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: pin == null ? null : _confirm,
                    icon: const Icon(Icons.check),
                    label: Text(l.t('maps.useThisLocation')),
                  ),
                  if (widget.allowSuggest && pin != null && _hospitalId == null)
                    TextButton.icon(
                      onPressed: _suggesting || _suggested ? null : _suggest,
                      icon: Icon(
                        _suggested ? Icons.check : Icons.add_business_outlined,
                      ),
                      label: Text(
                        l.t(
                          _suggested
                              ? 'hospitals.suggest.done'
                              : 'hospitals.suggest.action',
                        ),
                      ),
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
