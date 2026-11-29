import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import 'package:time_chart/widgets/custom_text_field.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'location_service.dart';
import 'task_location_model.dart';

/// Interactive, live map Location & Geofence Picker Bottom Sheet.
/// Matches the app's bottom sheet styling, provides a live draggable/tappable
/// map with live geofence visualization (5m–50m), GPS auto-locking, and reverse geocoding.
class LocationPickerSheet extends StatefulWidget {
  final TaskLocationModel? initialLocation;
  final String title;

  const LocationPickerSheet({
    super.key,
    this.initialLocation,
    this.title = 'Pin Venue & Geofence',
  });

  static Future<TaskLocationModel?> show(
    BuildContext context, {
    TaskLocationModel? initialLocation,
    String title = 'Pin Venue & Geofence',
  }) {
    return showModalBottomSheet<TaskLocationModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) =>
          LocationPickerSheet(initialLocation: initialLocation, title: title),
    );
  }

  @override
  State<LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends State<LocationPickerSheet> {
  final LocationService _locationService = LocationService();
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();

  // Selected state
  LatLng? _selectedPoint;
  double _radiusMeters = 30.0;
  String _venueName = '';
  String? _addressText;
  String? _cityName;
  String? _countryName;

  bool _isLocating = false;
  bool _isSearching = false;
  bool _isGeocoding = false;
  List<TaskLocationModel> _searchResults = [];
  Timer? _searchDebounce;
  int _searchSeq = 0;

  // Default coordinate (fallback center)
  static const LatLng _defaultCenter = LatLng(28.6139, 77.2090);

  @override
  void initState() {
    super.initState();
    if (widget.initialLocation != null &&
        widget.initialLocation!.hasCoordinates) {
      _selectedPoint = LatLng(
        widget.initialLocation!.latitude,
        widget.initialLocation!.longitude,
      );
      _radiusMeters = widget.initialLocation!.radiusMeters;
      _venueName = widget.initialLocation!.name;
      _addressText = widget.initialLocation!.address;
      _cityName = widget.initialLocation!.city;
      _countryName = widget.initialLocation!.country;
    } else {
      // Auto-fetch current GPS position on load
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _useCurrentLocation(flyTo: true);
      });
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  /// Obtains current GPS position and flies camera to it
  Future<void> _useCurrentLocation({bool flyTo = true}) async {
    setState(() => _isLocating = true);
    HapticFeedback.lightImpact();

    try {
      final position = await _locationService.getCurrentPosition();
      if (position != null && mounted) {
        final point = LatLng(position.latitude, position.longitude);
        await _selectCoordinates(point, flyTo: flyTo);
        if (mounted) AppSnackbar.success('Current GPS Location Locked!');
      } else {
        if (mounted) {
          AppSnackbar.warning(
            'Could not retrieve live GPS. Tap on the map to pin your location.',
          );
        }
      }
    } on MissingPluginException {
      if (mounted) {
        AppSnackbar.warning(
          'Restart the app (Full Restart) to activate GPS hardware. Meanwhile, tap on the map to pin.',
        );
      }
    } catch (e) {
      if (mounted) {
        AppSnackbar.error(
          'Unable to acquire device location. Please try tapping on the map.',
        );
      }
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  /// Updates selected coordinates, updates map, and reverse-geocodes
  Future<void> _selectCoordinates(LatLng point, {bool flyTo = false}) async {
    setState(() {
      _selectedPoint = point;
      _isGeocoding = true;
    });

    if (flyTo) {
      try {
        _mapController.move(point, 16.5);
      } catch (_) {}
    }

    try {
      final loc = await _locationService.getLocationFromCoordinates(
        latitude: point.latitude,
        longitude: point.longitude,
        radiusMeters: _radiusMeters,
      );

      if (loc != null && mounted) {
        setState(() {
          _venueName = loc.name;
          _addressText =
              loc.address ??
              '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}';
          _cityName = loc.city;
          _countryName = loc.country;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _addressText =
              '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}';
        });
      }
    } finally {
      if (mounted) setState(() => _isGeocoding = false);
    }
  }

  /// Searches for places by address
  Future<void> _searchAddress(String query) async {
    _searchDebounce?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _searchSeq++;
      setState(() {
        _isSearching = false;
        _searchResults = [];
      });
      return;
    }

    final seq = ++_searchSeq;
    setState(() => _isSearching = true);
    try {
      final results = await _locationService.searchPlaces(trimmed);
      if (mounted && seq == _searchSeq) {
        setState(() => _searchResults = results);
      }
    } catch (_) {
      if (mounted && seq == _searchSeq) {
        setState(() => _searchResults = []);
      }
    } finally {
      if (mounted && seq == _searchSeq) {
        setState(() => _isSearching = false);
      }
    }
  }

  /// Selects place from search results
  void _selectSearchResult(TaskLocationModel loc) {
    FocusScope.of(context).unfocus();
    _searchController.clear();
    setState(() {
      _searchResults = [];
      _venueName = loc.name;
      _addressText = loc.address;
      _cityName = loc.city;
      _countryName = loc.country;
    });

    final point = LatLng(loc.latitude, loc.longitude);
    _selectCoordinates(point, flyTo: true);
  }

  /// Allows user to customize the venue name
  Future<void> _editVenueName() async {
    final controller = TextEditingController(text: _venueName);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    try {
      final updated = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: colorScheme.surface,
          title: const Text('Custom Venue Name'),
          content: CustomTextField(
            controller: controller,
            autofocus: true,
            hint: 'e.g. My Home, Office, Equinox Gym',
            prefixIcon: Icons.edit_location_rounded,
            filled: true,
            fillColor: colorScheme.surfaceContainerHighest.withValues(
              alpha: 0.5,
            ),
            borderRadius: BorderRadius.circular(14),
            focusedBorderColor: colorScheme.primary,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('Save'),
            ),
          ],
        ),
      );

      if (updated != null && updated.isNotEmpty && mounted) {
        setState(() => _venueName = updated);
      }
    } finally {
      controller.dispose();
    }
  }

  /// Confirms and returns the selected location model
  void _confirmSelection() {
    if (_selectedPoint == null) {
      AppSnackbar.warning('Please tap on the map to pin a venue first.');
      return;
    }

    final name = _venueName.trim().isNotEmpty
        ? _venueName.trim()
        : (_addressText ?? 'Pinned Venue');

    final result = TaskLocationModel(
      name: name,
      address: _addressText,
      latitude: _selectedPoint!.latitude,
      longitude: _selectedPoint!.longitude,
      radiusMeters: _radiusMeters,
      city: _cityName,
      country: _countryName,
    );

    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final centerPoint = _selectedPoint ?? _defaultCenter;
    final mapHeight = (screenHeight * 0.46).clamp(420.0, 480.0);

    return Container(
      height: screenHeight * 0.90,
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          StandardBottomSheetHeader(
            title: widget.title,
            subtitle: 'Tap map or search to lock venue & live geofence',
            icon: Icons.map_rounded,
            showDragHandle: true,
          ),

          // 3. Scrollable Body
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.only(
                bottom: bottomInset > 0 ? bottomInset : 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),

                  // A. Interactive Map Viewport with Dark Tile Filter & Overlays
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        height: mapHeight,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.6,
                            ),
                          ),
                        ),
                        child: Stack(
                          children: [
                            // Live Map Canvas
                            FlutterMap(
                              mapController: _mapController,
                              options: MapOptions(
                                initialCenter: centerPoint,
                                initialZoom: 16.5,
                                minZoom: 3.0,
                                maxZoom: 19.0,
                                onTap: (tapPosition, point) {
                                  HapticFeedback.selectionClick();
                                  _selectCoordinates(point);
                                },
                              ),
                              children: [
                                // OpenStreetMap Global Tiles with Sleek Dark Mode Matrix
                                TileLayer(
                                  urlTemplate:
                                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName: 'com.timechart.app',
                                  maxZoom: 19,
                                  tileBuilder: (context, tileWidget, tile) {
                                    if (isDark) {
                                      return ColorFiltered(
                                        colorFilter:
                                            const ColorFilter.matrix(<double>[
                                              -0.80,
                                              0,
                                              0,
                                              0,
                                              240,
                                              0,
                                              -0.80,
                                              0,
                                              0,
                                              240,
                                              0,
                                              0,
                                              -0.80,
                                              0,
                                              240,
                                              0,
                                              0,
                                              0,
                                              1,
                                              0,
                                            ]),
                                        child: tileWidget,
                                      );
                                    }
                                    return tileWidget;
                                  },
                                ),

                                // Geofence Radius Circle Layer
                                if (_selectedPoint != null)
                                  CircleLayer(
                                    circles: [
                                      CircleMarker(
                                        point: _selectedPoint!,
                                        radius: _radiusMeters,
                                        useRadiusInMeter: true,
                                        color: colorScheme.primary.withValues(
                                          alpha: 0.25,
                                        ),
                                        borderColor: colorScheme.primary,
                                        borderStrokeWidth: 2.5,
                                      ),
                                    ],
                                  ),

                                // Interactive Pin Marker Layer
                                if (_selectedPoint != null)
                                  MarkerLayer(
                                    markers: [
                                      Marker(
                                        point: _selectedPoint!,
                                        width: 52,
                                        height: 52,
                                        child: _buildAnimatedPin(colorScheme),
                                      ),
                                    ],
                                  ),
                              ],
                            ),

                            // B. Integrated Glassmorphic Search Bar with GPS Button
                            Positioned(
                              top: 12,
                              left: 14,
                              right: 14,
                              child: Column(
                                children: [
                                  Material(
                                    color: Colors.transparent,
                                    elevation: 4,
                                    borderRadius: BorderRadius.circular(16),
                                    child: CustomTextField(
                                      controller: _searchController,
                                      hint:
                                          'Search city, landmark, gym, office...',
                                      prefixIcon: Icons.search_rounded,
                                      showClearButton: true,
                                      filled: true,
                                      fillColor: colorScheme.surface.withValues(
                                        alpha: 0.96,
                                      ),
                                      borderRadius: BorderRadius.circular(16),
                                      borderColor: colorScheme.outlineVariant
                                          .withValues(alpha: 0.8),
                                      focusedBorderColor: colorScheme.primary,
                                      isDense: true,
                                      suffix: _isSearching
                                          ? const Padding(
                                              padding: EdgeInsets.all(12),
                                              child: SizedBox(
                                                width: 16,
                                                height: 16,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                    ),
                                              ),
                                            )
                                          : null,
                                      onSubmitted: _searchAddress,
                                      onChanged: (val) {
                                        _searchDebounce?.cancel();
                                        final trimmed = val.trim();
                                        if (trimmed.isEmpty) {
                                          _searchSeq++;
                                          setState(() {
                                            _isSearching = false;
                                            _searchResults = [];
                                          });
                                        } else if (trimmed.length >= 3) {
                                          _searchDebounce = Timer(
                                            const Duration(milliseconds: 350),
                                            () => _searchAddress(trimmed),
                                          );
                                        }
                                      },
                                    ),
                                  ),

                                  // Search Results Dropdown Card with Material
                                  if (_searchResults.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Material(
                                        color: colorScheme.surface,
                                        borderRadius: BorderRadius.circular(16),
                                        elevation: 8,
                                        child: Container(
                                          constraints: const BoxConstraints(
                                            maxHeight: 180,
                                          ),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                            border: Border.all(
                                              color: colorScheme.outlineVariant,
                                            ),
                                          ),
                                          child: ListView.separated(
                                            shrinkWrap: true,
                                            padding: EdgeInsets.zero,
                                            itemCount: _searchResults.length,
                                            separatorBuilder: (_, _) => Divider(
                                              height: 1,
                                              color: colorScheme.outlineVariant
                                                  .withValues(alpha: 0.3),
                                            ),
                                            itemBuilder: (context, i) {
                                              final item = _searchResults[i];
                                              return Material(
                                                color: Colors.transparent,
                                                child: ListTile(
                                                  dense: true,
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  leading: Container(
                                                    padding:
                                                        const EdgeInsets.all(6),
                                                    decoration: BoxDecoration(
                                                      color: colorScheme.primary
                                                          .withValues(
                                                            alpha: 0.12,
                                                          ),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: Icon(
                                                      Icons.location_on_rounded,
                                                      color:
                                                          colorScheme.primary,
                                                      size: 16,
                                                    ),
                                                  ),
                                                  title: Text(
                                                    item.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                  subtitle: item.address != null
                                                      ? Text(
                                                          item.address!,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 11,
                                                            color: colorScheme
                                                                .onSurfaceVariant,
                                                          ),
                                                        )
                                                      : null,
                                                  onTap: () =>
                                                      _selectSearchResult(item),
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),

                            // C. Floating Geofence Radius Selector (Bottom-Left Pill)
                            Positioned(
                              left: 14,
                              right: 62,
                              bottom: 12,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surface.withValues(
                                      alpha: 0.95,
                                    ),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: colorScheme.outlineVariant
                                          .withValues(alpha: 0.7),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.2,
                                        ),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                          ),
                                          child: Text(
                                            'Geofence:',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                        for (final r in [
                                          10.0,
                                          20.0,
                                          30.0,
                                          50.0,
                                        ])
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              right: 4,
                                            ),
                                            child: InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                setState(
                                                  () => _radiusMeters = r,
                                                );
                                              },
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 9,
                                                      vertical: 4,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: _radiusMeters == r
                                                      ? colorScheme.primary
                                                      : colorScheme
                                                            .surfaceContainerHighest,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  '${r.toInt()}m',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: _radiusMeters == r
                                                        ? colorScheme.onPrimary
                                                        : colorScheme.onSurface,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // D. Floating Map Controls (GPS Recenter + Zoom In/Out in a Column Separately)
                            Positioned(
                              right: 14,
                              bottom: 12,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // 1. Center GPS Button
                                  _buildMapFloatingButton(
                                    colorScheme: colorScheme,
                                    tooltip: 'Center GPS',
                                    icon: _isLocating
                                        ? SizedBox(
                                            width: 14,
                                            height: 14,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: colorScheme.primary,
                                            ),
                                          )
                                        : Icon(
                                            Icons.my_location_rounded,
                                            size: 18,
                                            color: colorScheme.primary,
                                          ),
                                    onTap: () =>
                                        _useCurrentLocation(flyTo: true),
                                  ),
                                  const SizedBox(height: 8),

                                  // 2. Zoom In Button
                                  _buildMapFloatingButton(
                                    colorScheme: colorScheme,
                                    tooltip: 'Zoom In',
                                    icon: Icon(
                                      Icons.add_rounded,
                                      size: 20,
                                      color: colorScheme.onSurface,
                                    ),
                                    onTap: () {
                                      final z = _mapController.camera.zoom + 1;
                                      _mapController.move(
                                        _mapController.camera.center,
                                        z,
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 8),

                                  // 3. Zoom Out Button
                                  _buildMapFloatingButton(
                                    colorScheme: colorScheme,
                                    tooltip: 'Zoom Out',
                                    icon: Icon(
                                      Icons.remove_rounded,
                                      size: 20,
                                      color: colorScheme.onSurface,
                                    ),
                                    onTap: () {
                                      final z = _mapController.camera.zoom - 1;
                                      _mapController.move(
                                        _mapController.camera.center,
                                        z,
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // B. Separate "Use My Current Location" Button
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: OutlinedButton.icon(
                      onPressed: _isLocating
                          ? null
                          : () => _useCurrentLocation(flyTo: true),
                      icon: _isLocating
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colorScheme.primary,
                              ),
                            )
                          : Icon(
                              Icons.my_location_rounded,
                              size: 18,
                              color: colorScheme.primary,
                            ),
                      label: Text(
                        _isLocating
                            ? 'Locking GPS Satellite...'
                            : 'Use My Current Location',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: colorScheme.primary,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                        side: BorderSide(
                          color: colorScheme.primary.withValues(alpha: 0.5),
                          width: 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),

                  // C. Premium Selected Venue Details Card
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.35,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: colorScheme.primary.withValues(alpha: 0.35),
                          width: 1.5,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colorScheme.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.location_on_rounded,
                              color: colorScheme.primary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _venueName.isNotEmpty
                                      ? _venueName
                                      : (_selectedPoint != null
                                            ? 'Pinned Venue'
                                            : 'No Venue Selected'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                if (_isGeocoding)
                                  Row(
                                    children: [
                                      SizedBox(
                                        width: 12,
                                        height: 12,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: colorScheme.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Resolving address...',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  )
                                else
                                  Text(
                                    _addressText ??
                                        (_selectedPoint != null
                                            ? '${_selectedPoint!.latitude.toStringAsFixed(5)}, ${_selectedPoint!.longitude.toStringAsFixed(5)}'
                                            : 'Tap anywhere on the live map above to place pin'),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 12,
                                      color: colorScheme.onSurfaceVariant,
                                      height: 1.3,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (_selectedPoint != null) ...[
                            const SizedBox(width: 8),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                // Geofence Radius Badge
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.primary.withValues(
                                      alpha: 0.15,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: colorScheme.primary.withValues(
                                        alpha: 0.4,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    '±${_radiusMeters.toInt()}m',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                // Edit Venue Name Button
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: _editVenueName,
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: Icon(
                                      Icons.edit_note_rounded,
                                      size: 22,
                                      color: colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 5. Fixed Action Buttons Footer (with SafeArea)
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: colorScheme.surface,
                border: Border(
                  top: BorderSide(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Cancel', maxLines: 1),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _selectedPoint != null
                          ? _confirmSelection
                          : null,
                      icon: const Icon(Icons.check_circle_rounded, size: 18),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'Confirm Location',
                          maxLines: 1,
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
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

  /// Custom animated pin with pulsing ring
  Widget _buildAnimatedPin(ColorScheme colorScheme) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Pulsing base ring
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: colorScheme.primary.withValues(alpha: 0.28),
            shape: BoxShape.circle,
          ),
        ),
        // Pin icon
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: colorScheme.primary,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Icon(
            Icons.location_on_rounded,
            color: Colors.white,
            size: 17,
          ),
        ),
      ],
    );
  }

  /// Sleek floating circular button for map controls
  Widget _buildMapFloatingButton({
    required ColorScheme colorScheme,
    required Widget icon,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.95),
        shape: BoxShape.circle,
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.7),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: IconButton(
        icon: icon,
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        onPressed: onTap,
      ),
    );
  }
}
