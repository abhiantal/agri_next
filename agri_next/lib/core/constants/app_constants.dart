class AppConstants {
  AppConstants._();

  static const String appName = 'AgriNext';
  static const String appVersion = '1.0.0';
  static const String appTagline = 'Smart Agriculture Ecosystem';

  // Crop Categories
  static const List<String> cropCategories = [
    'Grains & Cereals',
    'Pulses & Legumes',
    'Vegetables',
    'Fruits',
    'Oilseeds',
    'Cash Crops (Cotton, Sugarcane)',
    'Spices & Herbs',
    'Fodder & Feed',
  ];

  // Measurement Units
  static const List<String> weightUnits = [
    'Quintal',
    'Kg',
    'Tonne',
    'Bags (50kg)',
  ];

  // Land Units
  static const List<String> landUnits = [
    'Acre',
    'Bigha',
    'Hectare',
    'Guntha',
  ];

  // Quality Grades
  static const List<String> qualityGrades = [
    'Organic Certified',
    'Premium (Grade A+)',
    'Standard (Grade A)',
    'Fair Average (Grade B)',
  ];

  // User Roles
  static const String roleFarmer = 'farmer';
  static const String roleBuyer = 'buyer';
  static const String roleServiceProvider = 'service_provider';
  static const String roleAgronomist = 'agronomist';

  // Service Categories
  static const List<String> serviceCategories = [
    'Tractor & Tillage Rental',
    'Combine Harvester',
    'Drone Spraying',
    'Soil Testing & Sampling',
    'Cold Storage & Warehousing',
    'Farm Labor & Transport',
  ];
}
