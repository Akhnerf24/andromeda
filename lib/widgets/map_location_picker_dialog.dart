import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class PickedLocation {
  const PickedLocation({
    required this.latitude,
    required this.longitude,
    required this.label,
    this.fillAddress = true,
  });

  final double latitude;
  final double longitude;
  final String label;
  final bool fillAddress;

  String get formattedCoordinates =>
      '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
}

/// Dialog pemilih titik lokasi berbasis OpenStreetMap (`flutter_map` / Leaflet-style)
/// dengan fitur:
/// - Deteksi otomatis lokasi perangkat aktif (GPS / browser geolocation)
/// - Pencarian alamat melalui Nominatim OpenStreetMap
/// - Ketuk peta untuk menentukan / memindahkan pin lokasi bengkel
Future<PickedLocation?> showMapLocationPickerDialog(
  BuildContext context, {
  double? initialLatitude,
  double? initialLongitude,
  String? initialLabel,
}) {
  return showDialog<PickedLocation>(
    context: context,
    builder: (_) => _MapLocationPickerDialog(
      initialLatitude: initialLatitude,
      initialLongitude: initialLongitude,
      initialLabel: initialLabel,
    ),
  );
}

class _SearchResultItem {
  const _SearchResultItem({
    required this.displayName,
    required this.point,
  });

  final String displayName;
  final LatLng point;
}

class _MapLocationPickerDialog extends StatefulWidget {
  const _MapLocationPickerDialog({
    this.initialLatitude,
    this.initialLongitude,
    this.initialLabel,
  });

  final double? initialLatitude;
  final double? initialLongitude;
  final String? initialLabel;

  @override
  State<_MapLocationPickerDialog> createState() =>
      _MapLocationPickerDialogState();
}

class _MapLocationPickerDialogState extends State<_MapLocationPickerDialog> {
  // Default center: Jakarta
  static const LatLng _defaultCenter = LatLng(-6.2088, 106.8456);
  static const Color _navy = Color(0xFF1E3A5F);

  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();

  late LatLng _selectedPoint;
  String _selectedLabel = '';
  bool _hasPinned = false;
  bool _fillAddress = true;
  bool _isLocating = false;
  bool _isSearching = false;
  bool _isReverseGeocoding = false;
  String? _statusMessage;
  bool _statusIsError = false;
  List<_SearchResultItem> _searchResults = const [];

  @override
  void initState() {
    super.initState();
    if (widget.initialLatitude != null && widget.initialLongitude != null) {
      _selectedPoint = LatLng(widget.initialLatitude!, widget.initialLongitude!);
      _selectedLabel = widget.initialLabel?.trim() ?? '';
      _hasPinned = true;
    } else {
      _selectedPoint = _defaultCenter;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _locateDevice(silentIfDenied: true);
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Map<String, String> get _nominatimHeaders {
    // Browser melarang override header User-Agent di fetch/XHR.
    if (kIsWeb) return const {'Accept-Language': 'id,en'};
    return const {
      'User-Agent': 'AndromedaCastelubeApp/1.0 (Flutter)',
      'Accept-Language': 'id,en',
    };
  }

  Future<void> _locateDevice({bool silentIfDenied = false}) async {
    setState(() {
      _isLocating = true;
      _statusMessage = 'Mendeteksi lokasi perangkat...';
      _statusIsError = false;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        setState(() {
          _isLocating = false;
          _statusMessage = silentIfDenied
              ? 'Aktifkan GPS perangkat atau ketuk peta untuk memilih lokasi.'
              : 'Layanan lokasi (GPS) perangkat sedang nonaktif.';
          _statusIsError = !silentIfDenied;
        });
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _isLocating = false;
          _statusMessage = permission == LocationPermission.deniedForever
              ? 'Izin lokasi ditolak permanen. Silakan aktifkan di pengaturan atau ketuk peta.'
              : 'Izin lokasi ditolak. Silakan ketuk peta secara manual.';
          _statusIsError = !silentIfDenied;
        });
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 12),
      );
      if (!mounted) return;

      final point = LatLng(position.latitude, position.longitude);
      setState(() {
        _selectedPoint = point;
        _hasPinned = true;
        _isLocating = false;
        _statusMessage = 'Lokasi perangkat ditemukan.';
        _statusIsError = false;
      });
      _mapController.move(point, 16);
      await _reverseGeocode(point);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLocating = false;
        _statusMessage = silentIfDenied
            ? 'Ketuk peta atau cari alamat untuk memilih lokasi.'
            : 'Gagal mendapatkan lokasi perangkat: $error';
        _statusIsError = !silentIfDenied;
      });
    }
  }

  Future<void> _onMapTap(TapPosition tapPosition, LatLng point) async {
    setState(() {
      _selectedPoint = point;
      _hasPinned = true;
      _searchResults = const [];
      _statusMessage = null;
    });
    await _reverseGeocode(point);
  }

  Future<void> _reverseGeocode(LatLng point) async {
    setState(() => _isReverseGeocoding = true);
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'json',
        'lat': point.latitude.toStringAsFixed(6),
        'lon': point.longitude.toStringAsFixed(6),
        'zoom': '18',
      });
      final response = await http
          .get(uri, headers: _nominatimHeaders)
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;

      if (response.statusCode == 200) {
        final jsonMap = jsonDecode(response.body) as Map<String, dynamic>;
        final displayName = jsonMap['display_name']?.toString().trim() ?? '';
        if (displayName.isNotEmpty) {
          setState(() {
            _selectedLabel = displayName;
            _isReverseGeocoding = false;
          });
          return;
        }
      }
    } catch (_) {
      // Fallback ke koordinat bila offline / dibatasi.
    }

    if (!mounted) return;
    setState(() {
      _selectedLabel =
          '${point.latitude.toStringAsFixed(6)}, ${point.longitude.toStringAsFixed(6)}';
      _isReverseGeocoding = false;
    });
  }

  Future<void> _searchAddress() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _isSearching = true;
      _statusMessage = null;
      _searchResults = const [];
    });

    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'format': 'json',
        'q': query,
        'limit': '5',
        'countrycodes': 'id',
      });
      final response = await http
          .get(uri, headers: _nominatimHeaders)
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;

      if (response.statusCode == 200) {
        final list = jsonDecode(response.body) as List<dynamic>;
        final results = list.map((raw) {
          final map = Map<String, dynamic>.from(raw as Map);
          return _SearchResultItem(
            displayName: map['display_name']?.toString() ?? '',
            point: LatLng(
              double.tryParse(map['lat']?.toString() ?? '') ?? _defaultCenter.latitude,
              double.tryParse(map['lon']?.toString() ?? '') ?? _defaultCenter.longitude,
            ),
          );
        }).toList();

        setState(() {
          _searchResults = results;
          _isSearching = false;
          if (results.isEmpty) {
            _statusMessage = 'Lokasi tidak ditemukan untuk "$query".';
            _statusIsError = false;
          }
        });
        return;
      }
    } catch (_) {
      // Fall through to error status.
    }

    if (!mounted) return;
    setState(() {
      _isSearching = false;
      _statusMessage = 'Gagal mencari alamat. Periksa koneksi internet atau ketuk peta langsung.';
      _statusIsError = true;
    });
  }

  void _selectSearchResult(_SearchResultItem item) {
    setState(() {
      _selectedPoint = item.point;
      _selectedLabel = item.displayName;
      _hasPinned = true;
      _searchResults = const [];
      _statusMessage = null;
    });
    _mapController.move(item.point, 16);
  }

  void _confirmSelection() {
    final label = _selectedLabel.trim().isNotEmpty
        ? _selectedLabel.trim()
        : '${_selectedPoint.latitude.toStringAsFixed(6)}, ${_selectedPoint.longitude.toStringAsFixed(6)}';

    Navigator.of(context).pop(
      PickedLocation(
        latitude: _selectedPoint.latitude,
        longitude: _selectedPoint.longitude,
        label: label,
        fillAddress: _fillAddress,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Dialog(
      insetPadding: const EdgeInsets.all(14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 720,
          maxHeight: screenHeight * 0.88,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: _navy,
              child: Row(
                children: [
                  const Icon(Icons.location_on_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Pilih Lokasi di Peta (OpenStreetMap)',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
            // Search bar
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _searchAddress(),
                      decoration: InputDecoration(
                        hintText: 'Cari nama jalan, kelurahan, atau bengkel...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        filled: true,
                        fillColor: const Color(0xFFF3F4F6),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide.none,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _navy,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                    ),
                    onPressed: _isSearching ? null : _searchAddress,
                    child: _isSearching
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Cari'),
                  ),
                ],
              ),
            ),
            // Search results dropdown
            if (_searchResults.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 140),
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFD1D5DB)),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _searchResults.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = _searchResults[index];
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.place_outlined, size: 18, color: _navy),
                      title: Text(
                        item.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                      onTap: () => _selectSearchResult(item),
                    );
                  },
                ),
              ),
            if (_statusMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: Row(
                  children: [
                    Icon(
                      _statusIsError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
                      size: 16,
                      color: _statusIsError ? const Color(0xFFC62828) : _navy,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: _statusIsError ? const Color(0xFFC62828) : const Color(0xFF374151),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            // Interactive OpenStreetMap
            Expanded(
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _selectedPoint,
                      initialZoom: _hasPinned ? 16 : 12,
                      onTap: _onMapTap,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.example.andromeda_v1',
                      ),
                      if (_hasPinned)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: _selectedPoint,
                              width: 44,
                              height: 44,
                              alignment: Alignment.topCenter,
                              child: const Icon(
                                Icons.location_pin,
                                color: Color(0xFFB71C1C),
                                size: 44,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  // Hint overlay
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.92),
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.1),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: const Text(
                        'Ketuk peta untuk menandai titik lokasi',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  // GPS button
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: FloatingActionButton.extended(
                      heroTag: 'btn_my_location_picker',
                      backgroundColor: Colors.white,
                      foregroundColor: _navy,
                      onPressed: _isLocating ? null : () => _locateDevice(silentIfDenied: false),
                      icon: _isLocating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location_rounded, size: 20),
                      label: const Text(
                        'Lokasi Saya',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                      ),
                    ),
                  ),
                  // Attribution (required by OpenStreetMap)
                  Positioned(
                    left: 8,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.8),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        '© OpenStreetMap contributors',
                        style: TextStyle(fontSize: 10, color: Colors.black87),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Footer with selected location & confirm button
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: Colors.white,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.pin_drop_rounded, color: Color(0xFFB71C1C), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isReverseGeocoding
                                  ? 'Mencari nama alamat...'
                                  : (_selectedLabel.isEmpty
                                      ? 'Belum ada titik dipilih'
                                      : _selectedLabel),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF111827),
                              ),
                            ),
                            if (_hasPinned)
                              Text(
                                'Koordinat: ${_selectedPoint.latitude.toStringAsFixed(6)}, ${_selectedPoint.longitude.toStringAsFixed(6)}',
                                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'Isi otomatis kolom Alamat dengan lokasi ini',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: _fillAddress,
                    onChanged: (v) => setState(() => _fillAddress = v ?? true),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Batal'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: _navy),
                        onPressed: _hasPinned ? _confirmSelection : null,
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Gunakan Lokasi Ini'),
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
