import 'dart:convert';

/// Universal model representing a geographic location attached to a Day Task,
/// Week Task, Bucket Item, or Long Goal.
/// Supports configurable geofence accuracy from 5m (tight room/desk) to 50m (standard building).
class TaskLocationModel {
  final String name;
  final String? address;
  final double latitude;
  final double longitude;
  final double radiusMeters;
  final String? city;
  final String? country;

  const TaskLocationModel({
    required this.name,
    this.address,
    required this.latitude,
    required this.longitude,
    this.radiusMeters = 30.0,
    this.city,
    this.country,
  });

  /// Formatted short display name (e.g. "Equinox Gym • 30m" or "Starbucks")
  String get displayName => name.isNotEmpty ? name : (address ?? 'Pinned Location');

  /// Indicates if this location contains valid non-zero GPS coordinates
  bool get hasCoordinates => latitude != 0.0 || longitude != 0.0;

  /// Precision category label
  String get accuracyLabel {
    if (radiusMeters <= 10) return 'Ultra-Tight Spot (5-10m)';
    if (radiusMeters <= 20) return 'Room / Desk (15-20m)';
    if (radiusMeters <= 35) return 'Building / Venue (25-35m)';
    return 'Complex / Area (40-50m)';
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    if (address != null) 'address': address,
    'latitude': latitude,
    'longitude': longitude,
    'radius_meters': radiusMeters,
    if (city != null) 'city': city,
    if (country != null) 'country': country,
  };

  factory TaskLocationModel.fromJson(dynamic input) {
    if (input == null) return const TaskLocationModel.empty();

    Map<String, dynamic> json;
    if (input is String) {
      try {
        json = jsonDecode(input) as Map<String, dynamic>;
      } catch (_) {
        return const TaskLocationModel.empty();
      }
    } else if (input is Map) {
      json = Map<String, dynamic>.from(input);
    } else {
      return const TaskLocationModel.empty();
    }

    return TaskLocationModel(
      name: json['name']?.toString() ?? '',
      address: json['address']?.toString(),
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      radiusMeters: (json['radius_meters'] as num?)?.toDouble() ?? 30.0,
      city: json['city']?.toString(),
      country: json['country']?.toString(),
    );
  }

  const TaskLocationModel.empty()
      : name = '',
        address = null,
        latitude = 0.0,
        longitude = 0.0,
        radiusMeters = 30.0,
        city = null,
        country = null;

  bool get isEmpty => latitude == 0.0 && longitude == 0.0 && name.isEmpty;
  bool get isNotEmpty => !isEmpty;

  TaskLocationModel copyWith({
    String? name,
    String? address,
    double? latitude,
    double? longitude,
    double? radiusMeters,
    String? city,
    String? country,
  }) {
    return TaskLocationModel(
      name: name ?? this.name,
      address: address ?? this.address,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      radiusMeters: radiusMeters ?? this.radiusMeters,
      city: city ?? this.city,
      country: country ?? this.country,
    );
  }
}
