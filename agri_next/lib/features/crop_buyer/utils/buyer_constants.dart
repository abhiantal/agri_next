import 'package:flutter/material.dart';

class BuyerConstants {
  BuyerConstants._();

  static const List<String> categories = [
    'All',
    'Grains',
    'Pulses',
    'Oilseeds',
    'Cash Crops',
    'Vegetables',
    'Fruits',
    'Spices',
  ];

  static const List<String> postingCategories = [
    'Grains',
    'Pulses',
    'Oilseeds',
    'Cash Crops',
    'Vegetables',
    'Fruits',
    'Spices',
  ];

  static const List<String> units = [
    'Quintal',
    'Ton',
    'Kg',
    'Bags (50kg)',
    'Crates',
  ];

  static const List<String> timelines = [
    'Immediate (1-3 Days)',
    'Within 7 Days',
    'Within 15 Days',
    'Within 1 Month',
    'Next Harvest Season',
  ];

  static const List<String> qualityGrades = [
    'Grade A Premium',
    'Export Quality',
    'Standard Commercial',
    'Mill / Processing Grade',
    'Organic Certified',
  ];

  static const List<String> paymentTerms = [
    '100% Immediate on Delivery',
    '20% Advance + 80% on Unloading',
    'Mandi Escrow / Digital Transfer',
    'Same-Day Cash on Farm-Gate',
    '7 Days Credit Post QC Check',
  ];

  static const List<String> indianStates = [
    'All',
    'Punjab',
    'Haryana',
    'Uttar Pradesh',
    'Madhya Pradesh',
    'Rajasthan',
    'Maharashtra',
    'Gujarat',
    'Bihar',
    'West Bengal',
    'Karnataka',
    'Andhra Pradesh',
    'Telangana',
    'Tamil Nadu',
  ];

  static const List<String> postingStates = [
    'Punjab',
    'Haryana',
    'Uttar Pradesh',
    'Madhya Pradesh',
    'Rajasthan',
    'Maharashtra',
    'Gujarat',
    'Bihar',
    'West Bengal',
    'Karnataka',
    'Andhra Pradesh',
    'Telangana',
    'Tamil Nadu',
  ];

  // Futuristic Design Palette (Cyber-Agri Commerce Indigo/Cyan Theme)
  static const Color cyanNeon = Color(0xFF00E5FF);
  static const Color blueAzure = Color(0xFF0284C7);
  static const Color deepNavy = Color(0xFF0B1528);
  static const Color darkCard = Color(0xFF101D33);
  static const Color surfaceElevated = Color(0xFF162540);
  static const Color borderGlow = Color(0xFF1E3A5F);
  static const Color successGreen = Color(0xFF10B981);
  static const Color amberWarning = Color(0xFFF59E0B);
  static const Color purpleAccent = Color(0xFF8B5CF6);

  static const LinearGradient futuristicHeaderGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF0A2540),
      Color(0xFF005691),
      Color(0xFF0083B0),
    ],
  );

  static const LinearGradient cardGlowGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF132238),
      Color(0xFF0D1828),
    ],
  );

  static const LinearGradient neonAccentGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [
      Color(0xFF00C6FF),
      Color(0xFF0072FF),
    ],
  );
}
