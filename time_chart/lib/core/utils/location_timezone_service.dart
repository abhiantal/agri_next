import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:geocoding/geocoding.dart';
import 'package:logger/logger.dart';
import 'package:flutter_timezone/flutter_timezone.dart';

class LocationTimezoneService {
  static final Logger _logger = Logger();
  static String? _cachedTimezone;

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
        return 'UTC';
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
          return 'UTC';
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
        switch (tzId) {
          case 'Asia/Calcutta':
            tzId = 'Asia/Kolkata';
            break;
          case 'Asia/Rangoon':
            tzId = 'Asia/Yangon';
            break;
          case 'Asia/Katmandu':
            tzId = 'Asia/Kathmandu';
            break;
          case 'Asia/Saigon':
            tzId = 'Asia/Ho_Chi_Minh';
            break;
        }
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
      final locations = await Geocoding().locationFromAddress(address);
      if (locations.isEmpty) {
        _logger.w(
          'No coordinates found for address: $address. Falling back to local timezone.',
        );
        return await getDeviceTimezone();
      }

      final lat = locations.first.latitude;
      final lon = locations.first.longitude;

      // 2. Get timezone from Open-Meteo
      final url = Uri.parse(
        'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&timezone=auto',
      );
      final response = await http.get(url).timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final String? timezone = data['timezone'];
        if (timezone != null && timezone.isNotEmpty) {
          _logger.i('Resolved timezone $timezone for address: $address');
          return timezone;
        }
      } else {
        _logger.e(
          'Failed to fetch timezone from Open-Meteo. Status: ${response.statusCode}. Falling back.',
        );
      }
    } catch (e) {
      _logger.e(
        'Error resolving timezone for address: $address. Falling back to local timezone.',
        error: e,
      );
    }

    // 3. Ultimate fallback: if anything fails (offline, bad address, timeout), use device timezone!
    return await getDeviceTimezone();
  }
}
