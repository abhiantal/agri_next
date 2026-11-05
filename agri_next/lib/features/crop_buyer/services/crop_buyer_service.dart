class BuyerDemandPreset {
  final String cropName;
  final String category;
  final String defaultVariety;
  final double suggestedMinPrice;
  final double suggestedMaxPrice;
  final String priceUnit;
  final double typicalQuantity;
  final String qualityGrade;
  final String typicalTimeline;
  final String buyerOrganizationType;
  final String iconEmoji;

  const BuyerDemandPreset({
    required this.cropName,
    required this.category,
    required this.defaultVariety,
    required this.suggestedMinPrice,
    required this.suggestedMaxPrice,
    this.priceUnit = 'Quintal',
    required this.typicalQuantity,
    required this.qualityGrade,
    required this.typicalTimeline,
    required this.buyerOrganizationType,
    required this.iconEmoji,
  });
}

class CropBuyerService {
  CropBuyerService._();

  static const List<BuyerDemandPreset> popularDemandPresets = [
    BuyerDemandPreset(
      cropName: 'Basmati Rice (बासमती धान)',
      category: 'Grains',
      defaultVariety: 'Pusa 1121 Extra Long',
      suggestedMinPrice: 3800.0,
      suggestedMaxPrice: 4250.0,
      priceUnit: 'Quintal',
      typicalQuantity: 1200.0,
      qualityGrade: 'Export Quality',
      typicalTimeline: 'Within 7 Days',
      buyerOrganizationType: 'Rice Mill Exporters Association',
      iconEmoji: '🌾',
    ),
    BuyerDemandPreset(
      cropName: 'Sharbati Wheat (शरबती गेहूं)',
      category: 'Grains',
      defaultVariety: 'C-306 Golden Amber',
      suggestedMinPrice: 2700.0,
      suggestedMaxPrice: 3100.0,
      priceUnit: 'Quintal',
      typicalQuantity: 2500.0,
      qualityGrade: 'Grade A Premium',
      typicalTimeline: 'Immediate (1-3 Days)',
      buyerOrganizationType: 'Roller Flour Mills Corp',
      iconEmoji: '🍞',
    ),
    BuyerDemandPreset(
      cropName: 'Mustard Seeds (सरसों)',
      category: 'Oilseeds',
      defaultVariety: 'Pusa Bold High Oil (42%)',
      suggestedMinPrice: 5300.0,
      suggestedMaxPrice: 5800.0,
      priceUnit: 'Quintal',
      typicalQuantity: 800.0,
      qualityGrade: 'Mill / Processing Grade',
      typicalTimeline: 'Within 15 Days',
      buyerOrganizationType: 'Agri-Oils Solvent Extraction Ltd',
      iconEmoji: '🌼',
    ),
    BuyerDemandPreset(
      cropName: 'Soybean (सोयाबीन)',
      category: 'Oilseeds',
      defaultVariety: 'JS-9560 Cleaned & Graded',
      suggestedMinPrice: 4500.0,
      suggestedMaxPrice: 4900.0,
      priceUnit: 'Quintal',
      typicalQuantity: 1500.0,
      qualityGrade: 'Standard Commercial',
      typicalTimeline: 'Within 7 Days',
      buyerOrganizationType: 'Soy Protein & Feed Processors',
      iconEmoji: '🌱',
    ),
    BuyerDemandPreset(
      cropName: 'Cotton (कपास / रुई)',
      category: 'Cash Crops',
      defaultVariety: 'Shankar-6 29mm Staple',
      suggestedMinPrice: 7200.0,
      suggestedMaxPrice: 7750.0,
      priceUnit: 'Quintal',
      typicalQuantity: 600.0,
      qualityGrade: 'Grade A Premium',
      typicalTimeline: 'Immediate (1-3 Days)',
      buyerOrganizationType: 'Textile Spinners Guild',
      iconEmoji: '☁️',
    ),
    BuyerDemandPreset(
      cropName: 'Red Onion (नासिक प्याज)',
      category: 'Vegetables',
      defaultVariety: 'Garwa / Medium Bold 55mm+',
      suggestedMinPrice: 1900.0,
      suggestedMaxPrice: 2400.0,
      priceUnit: 'Quintal',
      typicalQuantity: 500.0,
      typicalTimeline: 'Within 7 Days',
      qualityGrade: 'Standard Commercial',
      buyerOrganizationType: 'Wholesale Mandi Aggregator',
      iconEmoji: '🧅',
    ),
    BuyerDemandPreset(
      cropName: 'Ripe Red Tomato (टमाटर)',
      category: 'Vegetables',
      defaultVariety: 'Hybrid US-3383 Processing',
      suggestedMinPrice: 1300.0,
      suggestedMaxPrice: 1750.0,
      priceUnit: 'Quintal',
      typicalQuantity: 400.0,
      qualityGrade: 'Mill / Processing Grade',
      typicalTimeline: 'Immediate (1-3 Days)',
      buyerOrganizationType: 'Ketchup & Puree Factory',
      iconEmoji: '🍅',
    ),
    BuyerDemandPreset(
      cropName: 'Yellow Maize / Corn (मक्का)',
      category: 'Grains',
      defaultVariety: 'Poultry Grade Moisture < 14%',
      suggestedMinPrice: 2100.0,
      suggestedMaxPrice: 2450.0,
      priceUnit: 'Quintal',
      typicalQuantity: 3000.0,
      qualityGrade: 'Standard Commercial',
      typicalTimeline: 'Within 15 Days',
      buyerOrganizationType: 'Poultry & Cattle Feed Mills',
      iconEmoji: '🌽',
    ),
  ];

  /// Procurement tip / guidance based on volume
  static String getVolumeGuidance(double quantity, String unit) {
    if (quantity >= 1000) {
      return 'Institutional Mega Procurement — Direct Rake / Multi-Truckload Dispatch';
    } else if (quantity >= 200) {
      return 'Commercial Truckload Requirement (15-20MT) — Optimal Freight Rates';
    } else if (quantity >= 50) {
      return 'Medium Wholesale Lot — Mini Truck / Pick-up direct delivery';
    }
    return 'Retail / Sample Wholesale Batch';
  }

  /// Calculates suitability matching score between a buyer requirement and farmer listing
  static int calculateMatchScore({
    required String requirementCrop,
    required String farmerCrop,
    required double targetMaxPrice,
    required double farmerPrice,
    required String requirementState,
    required String farmerState,
  }) {
    int score = 0;
    if (requirementCrop.toLowerCase().trim() ==
        farmerCrop.toLowerCase().trim()) {
      score += 50;
    } else if (requirementCrop
            .toLowerCase()
            .contains(farmerCrop.toLowerCase()) ||
        farmerCrop.toLowerCase().contains(requirementCrop.toLowerCase())) {
      score += 35;
    }

    if (farmerPrice <= targetMaxPrice) {
      score += 30;
    } else if (farmerPrice <= targetMaxPrice * 1.1) {
      score += 15;
    }

    if (requirementState.isNotEmpty &&
        farmerState.isNotEmpty &&
        requirementState.toLowerCase() == farmerState.toLowerCase()) {
      score += 20;
    }

    return score.clamp(0, 100);
  }
}
