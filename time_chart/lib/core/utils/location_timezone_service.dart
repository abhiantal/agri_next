import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:geocoding/geocoding.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../../widgets/logger.dart';

class LocationTimezoneService {
  static String? _cachedTimezone;

  /// Normalizes legacy or shorthand timezone IDs (`UTC`, `GMT`, `Asia/Calcutta`, etc.)
  /// to canonical IANA names recognized by the `timezone` package database.
  static String normalizeTzName(String tzId) {
    final trimmed = tzId.trim();
    switch (trimmed) {
      case 'UTC':
      case 'GMT':
      case 'Z':
      case 'Etc/GMT':
      case 'Etc/Greenwich':
        return 'Etc/UTC';
      case 'Asia/Calcutta':
        return 'Asia/Kolkata';
      case 'Asia/Rangoon':
        return 'Asia/Yangon';
      case 'Asia/Katmandu':
        return 'Asia/Kathmandu';
      case 'Asia/Saigon':
        return 'Asia/Ho_Chi_Minh';
      default:
        return trimmed;
    }
  }

  /// Ensures timezone database is loaded once without resetting [tz.local].
  static void ensureTimeZonesInitialized() {
    if (tz.timeZoneDatabase.locations.isEmpty) {
      tz_data.initializeTimeZones();
    }
  }

  /// Resolves a timezone string safely to a [tz.Location], handling `UTC`,
  /// `GMT`, `auto`, empty strings, and legacy IANA names without throwing.
  static tz.Location resolveTzLocation(String? tzName) {
    ensureTimeZonesInitialized();
    final raw = tzName?.trim() ?? '';
    if (raw.isEmpty || raw.toLowerCase() == 'auto') {
      return _ensureValidLocalLocation();
    }

    final normalized = normalizeTzName(raw);
    if (normalized == 'Etc/UTC') {
      return tz.UTC;
    }

    try {
      return tz.getLocation(normalized);
    } catch (_) {
      logW('Timezone $tzName not found, falling back to device local');
      return _ensureValidLocalLocation();
    }
  }

  static tz.Location _ensureValidLocalLocation() {
    if (tz.local.name == 'UTC' &&
        DateTime.now().timeZoneOffset != Duration.zero) {
      try {
        final fallbackName = normalizeTzName(getDeviceTimezoneSync());
        if (fallbackName != 'Etc/UTC') {
          final loc = tz.getLocation(fallbackName);
          tz.setLocalLocation(loc);
          return loc;
        }
      } catch (_) {}
    }
    return tz.local;
  }

  /// Returns the device local timezone synchronously (cached or inferred from DateTime offset)
  static String getDeviceTimezoneSync() {
    if (_cachedTimezone != null && _cachedTimezone!.isNotEmpty) {
      return _cachedTimezone!;
    }
    try {
      final now = DateTime.now();
      final offset = now.timeZoneOffset;
      final name = now.timeZoneName.toUpperCase();

      if (name == 'IST' ||
          (offset.inHours == 5 && offset.inMinutes % 60 == 30)) {
        return 'Asia/Kolkata';
      }
      if (name == 'UTC' || name == 'GMT' || offset.inMinutes == 0) {
        return 'Etc/UTC';
      }

      final totalMinutes = offset.inMinutes;
      switch (totalMinutes) {
        case 330:
          return 'Asia/Kolkata';
        case 345:
          return 'Asia/Kathmandu';
        case 360:
          return 'Asia/Dhaka';
        case 300:
          return 'Asia/Karachi';
        case 240:
          return 'Asia/Dubai';
        case -300:
          return 'America/New_York';
        case -360:
          return 'America/Chicago';
        case -420:
          return 'America/Denver';
        case -480:
          return 'America/Los_Angeles';
        case 0:
          return 'Etc/UTC';
        case 60:
          return 'Europe/London';
        case 120:
          return 'Europe/Paris';
        case 480:
          return 'Asia/Singapore';
        case 540:
          return 'Asia/Tokyo';
        case 600:
          return 'Australia/Sydney';
      }
    } catch (_) {}

    return 'Asia/Kolkata'; // Default primary market fallback instead of UTC
  }

  /// Gets the device's native local timezone directly
  static Future<String> getDeviceTimezone() async {
    try {
      final dynamic info = await FlutterTimezone.getLocalTimezone().timeout(
        const Duration(milliseconds: 3000),
      );
      String tzId = '';
      if (info is String) {
        tzId = info.trim();
      } else if (info != null) {
        try {
          tzId = (info.identifier ?? info.toString()).toString().trim();
        } catch (_) {
          tzId = info.toString().trim();
        }
      }

      if (tzId.isNotEmpty) {
        tzId = normalizeTzName(tzId);
        _cachedTimezone = tzId;
        return tzId;
      }
    } catch (_) {
      // Non-fatal: platform channel busy during early cold-boot, fallback below
    }

    final fallback = getDeviceTimezoneSync();
    _cachedTimezone = fallback;
    return fallback;
  }

  /// Gets the IANA timezone ID (e.g., "America/New_York") from an address string.
  /// Falls back to the device's local timezone if network/geocoding fails.
  static Future<String?> getTimezoneFromAddress(String address) async {
    if (address.trim().isEmpty) {
      return await getDeviceTimezone();
    }

    try {
      // 1. Get coordinates from address using the platform geocoder
      final locations = await Geocoding()
          .locationFromAddress(address)
          .timeout(const Duration(seconds: 10));
      if (locations.isEmpty) {
        logW(
          'No coordinates found for provided address. Falling back to local timezone.',
        );
        return await getDeviceTimezone();
      }

      final lat = locations.first.latitude;
      final lon = locations.first.longitude;
      if (!lat.isFinite ||
          !lon.isFinite ||
          lat < -90 ||
          lat > 90 ||
          lon < -180 ||
          lon > 180) {
        logW(
          'Invalid coordinates from geocoder. Falling back to local timezone.',
        );
        return await getDeviceTimezone();
      }

      // 2. Get timezone from Open-Meteo
      final url = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': lat.toString(),
        'longitude': lon.toString(),
        'timezone': 'auto',
      });
      final response = await http.get(url).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final String? timezone = data['timezone']?.toString();
        if (timezone != null && timezone.isNotEmpty) {
          logI('Resolved timezone $timezone');
          return timezone;
        }
      } else {
        logE(
          'Failed to fetch timezone from Open-Meteo. Status: ${response.statusCode}. Falling back.',
        );
      }
    } catch (e) {
      logE(
        'Error resolving timezone for provided address. Falling back to local timezone.',
        error: e,
      );
    }

    // 3. Ultimate fallback: if anything fails (offline, bad address, timeout), use device timezone!
    return await getDeviceTimezone();
  }
}
