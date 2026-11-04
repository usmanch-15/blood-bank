import 'dart:async';
import '../../l10n/app_localizations.dart';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import '../../models/hospital_model.dart';
import '../../utils/location_helper.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/responsive_page_content.dart';

class LocationSelection {
  final LatLng point;
  final String address, hospitalName, hospitalId;
  const LocationSelection({
    required this.point,
    required this.address,
    required this.hospitalName,
    required this.hospitalId,
  });
}

class HospitalLocationScreen extends StatefulWidget {
  final LatLng? initial;
  const HospitalLocationScreen({super.key, this.initial});
  @override
  State<HospitalLocationScreen> createState() => _HospitalLocationScreenState();
}

class _Place {
  final String name;
  final LatLng point;
  final String id;
  const _Place(this.name, this.point, [this.id = '']);
}

class _HospitalLocationScreenState extends State<HospitalLocationScreen> {
  final _map = MapController(),
      _search = TextEditingController(),
      _mapKey = GlobalKey();
  LatLng? _point;
  String _address = '', _name = '', _hospitalId = '';
  List<_Place> _results = const [];
  String? _error;
  bool _locating = false, _searching = false;
  bool _catalogLoading = true;
  String? _catalogError;
  bool _resolvingAddress = false;
  bool _retryLocation = false;
  String? _retrySearchQuery;
  int _selectionVersion = 0;
  Timer? _debounce;
  @override
  void initState() {
    super.initState();
    _point = widget.initial;
    _loadHospitals();
    if (_point != null) {
      _resolvingAddress = true;
      _reverse(_point!, _selectionVersion);
    }
  }

  Future<void> _loadHospitals() async {
    if (mounted) setState(() => _catalogLoading = true);
    try {
      final snapshot =
          await FirebaseFirestore.instance
              .collection('hospitals')
              .orderBy('name')
              .get();
      if (!mounted) return;
      setState(() {
        _configuredHospitals =
            snapshot.docs
                .map(HospitalModel.fromDocument)
                .whereType<HospitalModel>()
                .toList();
        _catalogLoading = false;
        _catalogError = null;
      });
    } catch (error) {
      debugPrint('Hospital catalog unavailable; using map search: $error');
      if (mounted) {
        setState(() {
          _catalogLoading = false;
          _catalogError = AppLocalizations.of(context).operationFailed;
        });
      }
    }
  }

  List<HospitalModel> _configuredHospitals = const [];

  void _setPoint(LatLng p, {String? address, String? name, String id = ''}) {
    if (!LocationHelper.inPakistan(p.latitude, p.longitude)) {
      setState(
        () => _error = AppLocalizations.of(context).locationInsidePakistan,
      );
      return;
    }
    final resolvedAddress = address?.trim() ?? '';
    final selectionVersion = ++_selectionVersion;
    setState(() {
      _point = p;
      _address = resolvedAddress;
      _name = name?.trim() ?? '';
      _hospitalId = id;
      _error = null;
      _resolvingAddress = resolvedAddress.isEmpty;
      _retryLocation = false;
      _retrySearchQuery = null;
    });
    if (_resolvingAddress) _reverse(p, selectionVersion);
  }

  Future<void> _reverse(LatLng p, int selectionVersion) async {
    try {
      final a = await LocationHelper.getAddressFromCoordinates(
        p.latitude,
        p.longitude,
      ).timeout(const Duration(seconds: 10));
      if (mounted && _selectionVersion == selectionVersion) {
        setState(() {
          _address =
              a != null && a.trim().isNotEmpty
                  ? a.trim()
                  : '${p.latitude.toStringAsFixed(6)}, ${p.longitude.toStringAsFixed(6)}';
          _resolvingAddress = false;
        });
      }
    } catch (_) {
      if (mounted && _selectionVersion == selectionVersion) {
        setState(() {
          _address =
              '${p.latitude.toStringAsFixed(6)}, ${p.longitude.toStringAsFixed(6)}';
          _resolvingAddress = false;
        });
      }
    }
  }

  Future<void> _current() async {
    final isUrdu = Localizations.localeOf(context).languageCode == 'ur';
    await AppFeedback.selectionHaptic();
    if (!mounted) return;
    setState(() {
      _locating = true;
      _error = null;
      _retryLocation = true;
      _retrySearchQuery = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw StateError(
          isUrdu
              ? 'مقام کی سروس بند ہے۔ اسے فعال کریں یا جگہ تلاش کریں۔'
              : 'Location services are disabled. Enable them or search for a place.',
        );
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw StateError(
          isUrdu
              ? 'مقام کی اجازت نہیں دی گئی۔'
              : 'Location permission was denied.',
        );
      }
      if (permission == LocationPermission.deniedForever) {
        throw StateError(
          isUrdu
              ? 'مقام کی اجازت مستقل طور پر بند ہے۔ ایپ کی ترتیبات کھولیں یا جگہ تلاش کریں۔'
              : 'Location permission is permanently denied. Open app settings or search for a place.',
        );
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final point = LatLng(p.latitude, p.longitude);
      _setPoint(point);
      _map.move(point, 15);
      _retryLocation = false;
    } catch (e) {
      if (mounted) {
        setState(
          () => _error =
              e is StateError
                  ? e.message.toString()
                  : AppLocalizations.of(context).operationFailed,
        );
      }
    }
    if (mounted) setState(() => _locating = false);
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    if (value.trim().length < 3) {
      setState(() => _results = const []);
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 450),
      () => _searchPlaces(value.trim()),
    );
  }

  Future<void> _searchPlaces(String query) async {
    if (query.trim().length < 3) return;
    final isUrdu = Localizations.localeOf(context).languageCode == 'ur';
    setState(() => _searching = true);
    _retrySearchQuery = query;
    _retryLocation = false;
    try {
      final catalogMatches = _configuredHospitals
          .where(
            (hospital) =>
                hospital.name.toLowerCase().contains(query.toLowerCase()) ||
                hospital.address.toLowerCase().contains(query.toLowerCase()),
          )
          .map(
            (hospital) => _Place(
              hospital.name,
              LatLng(hospital.latitude, hospital.longitude),
              hospital.id,
            ),
          );
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': query,
        'format': 'jsonv2',
        'limit': '8',
        'countrycodes': 'pk',
      });
      final response = await http
          .get(
            uri,
            headers: {
              'User-Agent':
                  'BloodConnect/1.0 (OpenStreetMap geocoding contact via app)',
            },
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw StateError(
          isUrdu ? 'تلاش کی سروس دستیاب نہیں۔' : 'Search service unavailable.',
        );
      }
      final data = jsonDecode(response.body) as List;
      final found = [
        ...catalogMatches,
        ...data.map((e) {
          final m = Map<String, dynamic>.from(e);
          return _Place(
            m['display_name'] as String,
            LatLng(
              double.parse(m['lat'] as String),
              double.parse(m['lon'] as String),
            ),
          );
        }),
      ];
      if (mounted) {
        setState(() {
          _results = found;
          _error =
              found.isEmpty
                  ? isUrdu
                      ? 'جگہ نہیں ملی۔ ہسپتال کا نام یا وسیع علاقہ تلاش کریں۔'
                      : 'No places found. Try a hospital name or broader address.'
                  : null;
        });
        if (found.isNotEmpty) _retrySearchQuery = null;
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error =
                  isUrdu
                      ? 'ابھی تلاش ممکن نہیں۔ انٹرنیٹ چیک کریں اور دوبارہ کوشش کریں۔'
                      : 'Could not search right now. Check your connection and retry.',
        );
      }
    }
    if (mounted) setState(() => _searching = false);
  }

  Widget _marker() => GestureDetector(
    onPanUpdate: (d) {
      final box = _mapKey.currentContext?.findRenderObject() as RenderBox?;
      if (box != null) {
        _setPoint(_map.camera.offsetToCrs(box.globalToLocal(d.globalPosition)));
      }
    },
    child: const Icon(
      Icons.location_pin,
      color: AppColors.primaryRed,
      size: 52,
    ),
  );
  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final center = _point ?? const LatLng(30.3753, 69.3451);
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).chooseLocation),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ResponsivePageContent(
        maxWidth: 1120,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: TextField(
                controller: _search,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).searchHospitalAddress,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon:
                      _searching || _catalogLoading
                          ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                          : null,
                ),
              ),
            ),
            if (_catalogError != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _catalogLoading ? null : _loadHospitals,
                  icon: const Icon(Icons.refresh),
                  label: Text(
                    dashboardText(
                      context,
                      'Retry hospital list',
                      'ہسپتالوں کی فہرست دوبارہ لوڈ کریں',
                    ),
                  ),
                ),
              ),
            if (_results.isNotEmpty)
              SizedBox(
                height: 150,
                child: ListView.builder(
                  itemCount: _results.length,
                  itemBuilder:
                      (_, i) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.place_outlined),
                        title: Text(
                          _results[i].name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () async {
                          await AppFeedback.selectionHaptic();
                          if (!mounted) return;
                          final r = _results[i];
                          HospitalModel? catalog;
                          for (final hospital in _configuredHospitals) {
                            if (hospital.id == r.id) {
                              catalog = hospital;
                              break;
                            }
                          }
                          _setPoint(
                            r.point,
                            address: catalog?.address ?? r.name,
                            name:
                                catalog?.name ?? r.name.split(',').first.trim(),
                            id: r.id,
                          );
                          _map.move(r.point, 15);
                          setState(() => _results = const []);
                        },
                      ),
                ),
              ),
            Expanded(
              child: RepaintBoundary(
                key: _mapKey,
                child: FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: center,
                    initialZoom: _point == null ? 5 : 15,
                    onTap: (_, p) => _setPoint(p),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.usmanch.bloodbank',
                    ),
                    if (_point != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: _point!,
                            width: 60,
                            height: 60,
                            child: _marker(),
                          ),
                        ],
                      ),
                    const SimpleAttributionWidget(
                      source: Text('OpenStreetMap contributors'),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _resolvingAddress
                              ? dashboardText(
                                context,
                                'Resolving address...',
                                'پتہ معلوم کیا جا رہا ہے...',
                              )
                              : _address.isEmpty
                              ? dashboardText(
                                context,
                                'Tap the map, drag the pin, or search for a place.',
                                'نقشے پر ٹیپ کریں، پن کھینچیں، یا جگہ تلاش کریں۔',
                              )
                              : _address,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        onPressed: _locating ? null : _current,
                        tooltip:
                            AppLocalizations.of(context).useCurrentLocation,
                        icon:
                            _locating
                                ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                                : const Icon(Icons.my_location),
                      ),
                    ],
                  ),
                  if (_error != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                        if (_retryLocation)
                          TextButton(
                            onPressed: _locating ? null : _current,
                            child: Text(AppLocalizations.of(context).retry),
                          ),
                        if (_retrySearchQuery != null)
                          TextButton(
                            onPressed:
                                _searching
                                    ? null
                                    : () => _searchPlaces(_retrySearchQuery!),
                            child: Text(AppLocalizations.of(context).retry),
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          child: Text(AppLocalizations.of(context).cancel),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: FilledButton(
                          onPressed:
                              _point == null ||
                                      !LocationHelper.inPakistan(
                                        _point!.latitude,
                                        _point!.longitude,
                                      ) ||
                                      _resolvingAddress ||
                                      _address.isEmpty
                                  ? null
                                  : () async {
                                    await AppFeedback.confirmationHaptic();
                                    if (!mounted || !context.mounted) return;
                                    Navigator.pop(
                                      context,
                                      LocationSelection(
                                        point: _point!,
                                        address: _address,
                                        hospitalName: _name,
                                        hospitalId: _hospitalId,
                                      ),
                                    );
                                  },
                          child: Text(
                            AppLocalizations.of(context).confirmLocation,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
