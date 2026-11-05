import 'package:flutter/material.dart';

class CropMonitoringConstants {
  CropMonitoringConstants._();

  // Futuristic Precision Agriculture Palette
  static const Color neonEmerald = Color(0xFF10B981);
  static const Color cyanGlow = Color(0xFF06B6D4);
  static const Color sensorBlue = Color(0xFF3B82F6);
  static const Color vitalAmber = Color(0xFFF59E0B);
  static const Color alertRed = Color(0xFFEF4444);
  static const Color deepBg = Color(0xFF070E18);
  static const Color cardDark = Color(0xFF111C2D);
  static const Color borderGlow = Color(0xFF1E2D44);
  static const Color chipBackground = Color(0xFF1A273C);

  static const LinearGradient fieldHeroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF064E3B),
      Color(0xFF065F46),
      Color(0xFF047857),
    ],
  );

  static const LinearGradient vitalGaugeGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF0284C7),
      Color(0xFF0EA5E9),
      Color(0xFF38BDF8),
    ],
  );

  // Common Indian Crop Profiles with Duration (Days)
  static const Map<String, int> cropDurationMap = {
    'Wheat (गेहूं)': 140,
    'Paddy / Rice (धान)': 125,
    'Mustard (सरसों)': 110,
    'Cotton (कपास)': 160,
    'Potato (आलू)': 90,
    'Sugarcane (गन्ना)': 365,
    'Maize (मक्का)': 105,
    'Tomato (टमाटर)': 85,
    'Soybean (सोयाबीन)': 100,
    'Chickpea / Chana (चना)': 115,
  };

  static const List<String> standardStages = [
    'Sowing / Germination',
    'Vegetative Growth',
    'Tillering / Branching',
    'Flowering / Heading',
    'Grain / Fruit Formation',
    'Maturity / Harvesting',
  ];

  static const List<String> activityTypes = [
    'irrigation',
    'fertilizer',
    'pesticide',
    'weeding',
    'inspection',
    'harvest',
    'soil_test',
  ];

  static Color getHealthStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'excellent':
        return neonEmerald;
      case 'good':
        return const Color(0xFF34D399);
      case 'warning':
        return vitalAmber;
      case 'critical':
        return alertRed;
      default:
        return sensorBlue;
    }
  }

  static IconData getActivityIcon(String activityType) {
    switch (activityType.toLowerCase()) {
      case 'irrigation':
        return Icons.water_drop_rounded;
      case 'fertilizer':
        return Icons.science_rounded;
      case 'pesticide':
        return Icons.bug_report_rounded;
      case 'weeding':
        return Icons.grass_rounded;
      case 'inspection':
        return Icons.visibility_rounded;
      case 'harvest':
        return Icons.agriculture_rounded;
      case 'soil_test':
        return Icons.biotech_rounded;
      default:
        return Icons.checklist_rounded;
    }
  }

  static Color getActivityColor(String activityType) {
    switch (activityType.toLowerCase()) {
      case 'irrigation':
        return cyanGlow;
      case 'fertilizer':
        return vitalAmber;
      case 'pesticide':
        return const Color(0xFFA855F7);
      case 'weeding':
        return neonEmerald;
      case 'inspection':
        return sensorBlue;
      case 'harvest':
        return const Color(0xFFF97316);
      default:
        return Colors.blueGrey;
    }
  }

  static String getActivityLabel(String activityType) {
    switch (activityType.toLowerCase()) {
      case 'irrigation':
        return 'Irrigation (सिंचाई)';
      case 'fertilizer':
        return 'Fertilizer (उर्वरक/खाद)';
      case 'pesticide':
        return 'Crop Protection (कीटनाशक)';
      case 'weeding':
        return 'Weeding (निराई-गुड़ाई)';
      case 'inspection':
        return 'Field Inspection (निरीक्षण)';
      case 'harvest':
        return 'Harvesting (कटाई)';
      case 'soil_test':
        return 'Soil Testing (मृदा परीक्षण)';
      default:
        return activityType;
    }
  }
}
