import 'package:flutter/material.dart';

class ServiceConstants {
  ServiceConstants._();

  static const List<String> categories = [
    'All',
    'Drone Spraying',
    'Tractor & Tillage',
    'Combine Harvester',
    'Soil Testing & Lab',
    'Solar & Irrigation',
    'Labor & Pruning',
    'Cold Storage',
  ];

  static const List<String> postingCategories = [
    'Drone Spraying',
    'Tractor & Tillage',
    'Combine Harvester',
    'Soil Testing & Lab',
    'Solar & Irrigation',
    'Labor & Pruning',
    'Cold Storage',
  ];

  static const List<String> priceUnits = [
    'Per Acre',
    'Per Hour',
    'Per Day',
    'Per Sample',
    'Per Quintal',
    'Fixed Contract',
  ];

  static const List<String> availabilityTypes = [
    'Immediate (Same Day)',
    'Within 24 Hours',
    'Advance Booking (2-3 Days)',
    'Seasonal Contract',
  ];

  static const List<String> states = [
    'All',
    'Punjab',
    'Haryana',
    'Uttar Pradesh',
    'Madhya Pradesh',
    'Rajasthan',
    'Maharashtra',
    'Gujarat',
    'Karnataka',
    'Andhra Pradesh',
    'Telangana',
    'Bihar',
  ];

  static const List<String> postingStates = [
    'Punjab',
    'Haryana',
    'Uttar Pradesh',
    'Madhya Pradesh',
    'Rajasthan',
    'Maharashtra',
    'Gujarat',
    'Karnataka',
    'Andhra Pradesh',
    'Telangana',
    'Bihar',
  ];

  // Futuristic Machinery & Agri Services Styling Palette
  static const Color amberMachinery = Color(0xFFF59E0B);
  static const Color orangeGlow = Color(0xFFFB923C);
  static const Color emeraldGreen = Color(0xFF10B981);
  static const Color darkCard = Color(0xFF131A26);
  static const Color deepBg = Color(0xFF090E17);
  static const Color borderGlow = Color(0xFF243247);
  static const Color blueAzure = Color(0xFF0284C7);

  static const LinearGradient machineryHeroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF92400E),
      Color(0xFFB45309),
      Color(0xFFD97706),
    ],
  );

  static const LinearGradient cardGlowGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF162030),
      Color(0xFF0E1624),
    ],
  );

  static IconData getCategoryIcon(String category) {
    final cat = category.toLowerCase();
    if (cat.contains('drone')) return Icons.flight_takeoff_rounded;
    if (cat.contains('tractor') || cat.contains('tillage')) {
      return Icons.agriculture_rounded;
    }
    if (cat.contains('harvest')) return Icons.grass_rounded;
    if (cat.contains('soil') || cat.contains('lab')) {
      return Icons.science_rounded;
    }
    if (cat.contains('solar') || cat.contains('irrigat') || cat.contains('pump')) {
      return Icons.solar_power_rounded;
    }
    if (cat.contains('labor') || cat.contains('prun')) {
      return Icons.groups_rounded;
    }
    if (cat.contains('storage') || cat.contains('cold')) {
      return Icons.warehouse_rounded;
    }
    return Icons.handyman_rounded;
  }

  static Color getBookingStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'confirmed':
        return emeraldGreen;
      case 'completed':
        return blueAzure;
      case 'cancelled':
        return const Color(0xFFEF4444);
      case 'pending':
      default:
        return amberMachinery;
    }
  }
}
