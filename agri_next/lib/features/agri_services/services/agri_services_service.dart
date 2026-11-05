class AgriServicePreset {
  final String title;
  final String category;
  final String equipmentModel;
  final double typicalPriceRate;
  final String priceUnit;
  final String availability;
  final String description;
  final List<String> specialTags;
  final String iconEmoji;

  const AgriServicePreset({
    required this.title,
    required this.category,
    required this.equipmentModel,
    required this.typicalPriceRate,
    this.priceUnit = 'Per Acre',
    required this.availability,
    required this.description,
    required this.specialTags,
    required this.iconEmoji,
  });
}

class AgriServicesService {
  AgriServicesService._();

  static const List<AgriServicePreset> popularPresets = [
    AgriServicePreset(
      title: 'Precision Drone Pesticide & Fertilizer Spray',
      category: 'Drone Spraying',
      equipmentModel: 'DJI Agras T40 / Garuda Kisan Drone 16L',
      typicalPriceRate: 450.0,
      priceUnit: 'Per Acre',
      availability: 'Immediate (Same Day)',
      description:
          'Automated GPS-guided aerial spraying with ultra-fine droplet coverage. Saves 30% chemical costs, covers 1 acre in 6 minutes.',
      specialTags: ['DGCA Certified Pilot', 'Ultra-Fast Spray', 'Zero Crop Trampling'],
      iconEmoji: '🛸',
    ),
    AgriServicePreset(
      title: 'Heavy Duty 55HP Tractor with 42-Blade Rotavator',
      category: 'Tractor & Tillage',
      equipmentModel: 'John Deere 5310 4WD + Shaktiman Rotavator',
      typicalPriceRate: 950.0,
      priceUnit: 'Per Hour',
      availability: 'Immediate (Same Day)',
      description:
          'Deep soil turning, seedbed preparation, stubble mulching, and laser leveling. Fuel and skilled driver included.',
      specialTags: ['4WD Traction', 'Fuel Included', 'Laser Leveler Available'],
      iconEmoji: '🚜',
    ),
    AgriServicePreset(
      title: 'Track Combine Harvester for Paddy & Wheat',
      category: 'Combine Harvester',
      equipmentModel: 'CLAAS Crop Tiger 30 Terra Trac + Straw Chopper',
      typicalPriceRate: 1800.0,
      priceUnit: 'Per Acre',
      availability: 'Advance Booking (2-3 Days)',
      description:
          'Rubber tracks for wet paddy fields. Minimal grain loss (< 1%). In-built straw reaper and blower attachment.',
      specialTags: ['Rubber Crawler', 'Low Grain Loss', 'Straw Management System'],
      iconEmoji: '🌾',
    ),
    AgriServicePreset(
      title: 'Comprehensive 16-Parameter Soil Health & NPK Test',
      category: 'Soil Testing & Lab',
      equipmentModel: 'Digital Spectrophotometer + pH EC Meter Lab',
      typicalPriceRate: 650.0,
      priceUnit: 'Per Sample',
      availability: 'Within 24 Hours',
      description:
          'Testing for Organic Carbon, Available Nitrogen, Phosphorus, Potassium, Zinc, Boron, pH, and Electrical Conductivity with digital advisory report.',
      specialTags: ['Govt Certified Lab', 'Doorstep Sample Pickup', 'Fertilizer Dosage Advisory'],
      iconEmoji: '🧪',
    ),
    AgriServicePreset(
      title: '5HP DC Solar Water Pump Installation & Servicing',
      category: 'Solar & Irrigation',
      equipmentModel: 'Shakti / Tata Solar 5HP Submersible System',
      typicalPriceRate: 2500.0,
      priceUnit: 'Fixed Contract',
      availability: 'Within 24 Hours',
      description:
          'Solar panel mounting, VFD controller troubleshooting, borewell pump lowering, and drip irrigation pressure balancing.',
      specialTags: ['PM KUSUM Compatible', '5-Year Warranty Support', 'Certified Technicians'],
      iconEmoji: '☀️',
    ),
    AgriServicePreset(
      title: 'Experienced Farm Labor Squad for Harvest & Sowing',
      category: 'Labor & Pruning',
      equipmentModel: 'Trained Agricultural Workgroup (8-12 Members)',
      typicalPriceRate: 500.0,
      priceUnit: 'Per Day',
      availability: 'Within 24 Hours',
      description:
          'Skilled labor for vegetable plucking, cotton picking, paddy transplanting, sugarcane harvesting, and fruit orchard pruning.',
      specialTags: ['Experienced Sowing Crew', 'Fast Turnaround', 'Daily/Contract Basis'],
      iconEmoji: '👥',
    ),
  ];

  /// Cost calculator based on rate and unit count
  static double calculateEstimatedCost(double rate, double quantity) {
    return rate * quantity;
  }
}
