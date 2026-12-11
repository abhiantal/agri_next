import 'dart:io';
import 'package:flutter/services.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:time_chart/widgets/logger.dart';
import 'task_location_model.dart';

/// Service providing 5m-50m high-accuracy GPS positioning, reverse geocoding,
/// geofence radius arrival calculations, and 1-tap external map navigation.
class LocationService {
  static final LocationService _instance = LocationService._internal();
  factory LocationService() => _instance;
  LocationService._internal();

  /// Checks and requests location permissions safely.
  Future<bool> checkAndRequestPermission() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        logW('Location services are disabled on device');
        return false;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          logW('Location permissions denied by user');
          return false;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        logW('Location permissions permanently denied');
        return false;
      }

      return true;
    } on MissingPluginException {
      logE('Native geolocator plugin not attached. Full app restart required.');
      return false;
    } catch (e) {
      logE('Error requesting location permission', error: e);
      return false;
    }
  }

  /// Obtains the current high-accuracy device GPS position (accurate within 5m–15m).
  Future<Position?> getCurrentPosition() async {
    final hasPermission = await checkAndRequestPermission();
    if (!hasPermission) return null;

    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } on MissingPluginException {
      logE('Native geolocator plugin not attached. Full app restart required.');
      return null;
    } catch (e) {
      logE('Failed to get current GPS position', error: e);
      try {
        // Fallback to last known position if active fix timed out
        return await Geolocator.getLastKnownPosition();
      } catch (_) {
        return null;
      }
    }
  }

  /// Checks if string is a raw Plus Code (e.g. "8HV2+WVJ")
  bool _isPlusCode(String text) {
    return RegExp(r'^[A-Z0-9]{4,8}\+[A-Z0-9]{2,}').hasMatch(text.trim());
  }

  /// Converts GPS coordinates into a cleanly formatted, human-readable venue name & address.
  Future<TaskLocationModel?> getLocationFromCoordinates({
    required double latitude,
    required double longitude,
    double radiusMeters = 30.0,
    String? customName,
  }) async {
    try {
      final placemarks = await Geocoding().placemarkFromCoordinates(
        latitude,
        longitude,
      );
      if (placemarks.isNotEmpty) {
        final place = placemarks.first;

        // 1. Determine clean primary venue/place name
        String name = customName?.trim() ?? '';
        if (name.isEmpty) {
          if (place.name != null &&
              place.name!.isNotEmpty &&
              !_isPlusCode(place.name!) &&
              !RegExp(r'^\d+$').hasMatch(place.name!)) {
            name = place.name!;
          } else if (place.subLocality != null &&
              place.subLocality!.isNotEmpty) {
            name = place.subLocality!;
          } else if (place.locality != null && place.locality!.isNotEmpty) {
            name = place.locality!;
          } else if (place.subAdministrativeArea != null &&
              place.subAdministrativeArea!.isNotEmpty) {
            name = place.subAdministrativeArea!;
          } else {
            name = 'Pinned Location';
          }
        }

        // 2. Build clean, deduplicated address
        final rawParts = [
          if (place.street != null && !_isPlusCode(place.street!))
            place.street!,
          if (place.subLocality != null) place.subLocality!,
          if (place.locality != null) place.locality!,
          if (place.subAdministrativeArea != null) place.subAdministrativeArea!,
          if (place.administrativeArea != null) place.administrativeArea!,
          if (place.postalCode != null) place.postalCode!,
          if (place.country != null) place.country!,
        ];

        // Deduplicate parts case-insensitively
        final seen = <String>{};
        final cleanParts = <String>[];
        for (final part in rawParts) {
          final trimmed = part.trim();
          final lower = trimmed.toLowerCase();
          if (trimmed.isNotEmpty &&
              !_isPlusCode(trimmed) &&
              !seen.contains(lower)) {
            seen.add(lower);
            cleanParts.add(trimmed);
          }
        }

        final address = cleanParts.isNotEmpty
            ? cleanParts.join(', ')
            : '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

        return TaskLocationModel(
          name: name,
          address: address,
          latitude: latitude,
          longitude: longitude,
          radiusMeters: radiusMeters,
          city: place.locality ?? place.subAdministrativeArea,
          country: place.country,
        );
      }
    } catch (e) {
      logE('Reverse geocoding error', error: e);
    }

    return TaskLocationModel(
      name: customName ?? 'Pinned Location',
      address:
          '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}',
      latitude: latitude,
      longitude: longitude,
      radiusMeters: radiusMeters,
    );
  }

  /// Searches for places/addresses matching the query string.
  Future<List<TaskLocationModel>> searchPlaces(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [];

    try {
      final locations = await Geocoding().locationFromAddress(trimmed);
      final models = await Future.wait(
        locations
            .take(5)
            .map(
              (loc) => getLocationFromCoordinates(
                latitude: loc.latitude,
                longitude: loc.longitude,
                customName: trimmed,
              ),
            ),
      );
      return models.whereType<TaskLocationModel>().toList();
    } catch (e) {
      logW('Place search query failed: $query ($e)');
      return [];
    }
  }

  /// Calculates the straight-line distance in meters between user position and destination.
  double getDistanceInMeters({
    required double userLat,
    required double userLng,
    required double targetLat,
    required double targetLng,
  }) {
    return Geolocator.distanceBetween(userLat, userLng, targetLat, targetLng);
  }

  /// Checks if the user is inside the geofence radius of the task (e.g. within 5m–50m).
  bool isWithinGeofence({
    required double userLat,
    required double userLng,
    required TaskLocationModel target,
  }) {
    final distance = getDistanceInMeters(
      userLat: userLat,
      userLng: userLng,
      targetLat: target.latitude,
      targetLng: target.longitude,
    );
    return distance <= target.radiusMeters;
  }

  /// Formats distance for UI cards (e.g. "15 m", "350 m", "2.4 km").
  String formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    }
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  /// Launches turn-by-turn navigation in Google Maps / Apple Maps / Native Maps app.
  Future<bool> openTurnByTurnNavigation({
    required double latitude,
    required double longitude,
    String? placeName,
  }) async {
    final encodedName = Uri.encodeComponent(placeName ?? 'Destination');
    Uri url;

    if (Platform.isIOS) {
      url = Uri.parse(
        'https://maps.apple.com/?daddr=$latitude,$longitude&q=$encodedName',
      );
    } else {
      url = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=$latitude,$longitude',
      );
    }

    try {
      if (await canLaunchUrl(url)) {
        return await launchUrl(url, mode: LaunchMode.externalApplication);
      } else {
        final fallback = Uri.parse(
          'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude',
        );
        return await launchUrl(fallback, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      logE('Could not launch maps navigation: $e');
      return false;
    }
  }
}
