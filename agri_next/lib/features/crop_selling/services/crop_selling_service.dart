import 'package:flutter/material.dart';

class CropPresetInfo {
  final String cropName;
  final String category;
  final String defaultVariety;
  final double suggestedPrice;
  final String priceUnit;
  final String imageUrl;

  const CropPresetInfo({
    required this.cropName,
    required this.category,
    required this.defaultVariety,
    required this.suggestedPrice,
    this.priceUnit = 'Quintal',
    required this.imageUrl,
  });
}

class CropSellingService {
  CropSellingService._();

  static const List<CropPresetInfo> popularCropPresets = [
    CropPresetInfo(
      cropName: 'Wheat (गेहूं)',
      category: 'Grains',
      defaultVariety: 'Sharbati C-306',
      suggestedPrice: 2650.0,
      priceUnit: 'Quintal',
      imageUrl:
          'https://images.unsplash.com/photo-1574323347407-f5e1ad6d020b?auto=format&fit=crop&w=800&q=80',
    ),
    CropPresetInfo(
      cropName: 'Basmati Rice (धान / बासमती)',
      category: 'Grains',
      defaultVariety: 'Pusa 1121 Extra Long',
      suggestedPrice: 3950.0,
      priceUnit: 'Quintal',
      imageUrl:
          'https://images.unsplash.com/photo-1586201375761-83865001e31c?auto=format&fit=crop&w=800&q=80',
    ),
    CropPresetInfo(
      cropName: 'Mustard (सरसों)',
      category: 'Oilseeds',
      defaultVariety: 'Pusa Bold Yellow',
      suggestedPrice: 5350.0,
      priceUnit: 'Quintal',
      imageUrl:
          'https://images.unsplash.com/photo-1508747703725-719777637510?auto=format&fit=crop&w=800&q=80',
    ),
    CropPresetInfo(
      cropName: 'Soybean (सोयाबीन)',
      category: 'Oilseeds',
      defaultVariety: 'JS-9560 High Oil',
      suggestedPrice: 4400.0,
      priceUnit: 'Quintal',
      imageUrl:
          'https://images.unsplash.com/photo-1599940824399-b87987ceb72a?auto=format&fit=crop&w=800&q=80',
    ),
    CropPresetInfo(
      cropName: 'Cotton (कपास)',
      category: 'Cash Crops',
      defaultVariety: 'Shankar-6 Staple',
      suggestedPrice: 7100.0,
      priceUnit: 'Quintal',
      imageUrl:
          'https://images.unsplash.com/photo-1606041008023-472dfb5e530f?auto=format&fit=crop&w=800&q=80',
    ),
    CropPresetInfo(
      cropName: 'Tomato (टमाटर)',
      category: 'Vegetables',
      defaultVariety: 'Abhinav Hybrid Red',
      suggestedPrice: 1400.0,
      priceUnit: 'Quintal',
      imageUrl:
          'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?auto=format&fit=crop&w=800&q=80',
    ),
    CropPresetInfo(
      cropName: 'Potato (आलू)',
      category: 'Vegetables',
      defaultVariety: 'Kufri Jyoti Large',
      suggestedPrice: 1200.0,
      priceUnit: 'Quintal',
      imageUrl:
          'https://images.unsplash.com/photo-1518977676601-b53f82aba655?auto=format&fit=crop&w=800&q=80',
    ),
    CropPresetInfo(
      cropName: 'Onion (प्याज)',
      category: 'Vegetables',
      defaultVariety: 'Nashik Red Extra',
      suggestedPrice: 1850.0,
      priceUnit: 'Quintal',
      imageUrl:
          'https://images.unsplash.com/photo-1618512496248-a07fe83aa8cb?auto=format&fit=crop&w=800&q=80',
    ),
    CropPresetInfo(
      cropName: 'Maize / Corn (मक्का)',
      category: 'Grains',
      defaultVariety: 'Hybrid Yellow Feed Grade',
      suggestedPrice: 2150.0,
      priceUnit: 'Quintal',
      imageUrl:
          'https://images.unsplash.com/photo-1551754655-cd27e38d2076?auto=format&fit=crop&w=800&q=80',
    ),
    CropPresetInfo(
      cropName: 'Chickpea / Chana (चना)',
      category: 'Pulses',
      defaultVariety: 'Desi Bold Chana',
      suggestedPrice: 5750.0,
      priceUnit: 'Quintal',
      imageUrl:
          'https://images.unsplash.com/photo-1515543237350-b3eea1ec8082?auto=format&fit=crop&w=800&q=80',
    ),
  ];

  static IconData getCategoryIcon(String category) {
    switch (category.toLowerCase()) {
      case 'grains':
      case 'cereals':
        return Icons.grain_rounded;
      case 'vegetables':
        return Icons.eco_rounded;
      case 'fruits':
        return Icons.apple_rounded;
      case 'pulses':
        return Icons.scatter_plot_rounded;
      case 'oilseeds':
        return Icons.opacity_rounded;
      case 'cash crops':
        return Icons.agriculture_rounded;
      case 'spices':
        return Icons.local_fire_department_rounded;
      default:
        return Icons.spa_rounded;
    }
  }

  static Color getCategoryBadgeColor(String category, {bool isDark = false}) {
    switch (category.toLowerCase()) {
      case 'grains':
        return isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);
      case 'vegetables':
        return isDark ? const Color(0xFF10B981) : const Color(0xFF16A34A);
      case 'fruits':
        return isDark ? const Color(0xFFF97316) : const Color(0xFFEA580C);
      case 'pulses':
        return isDark ? const Color(0xFFA855F7) : const Color(0xFF7C3AED);
      case 'oilseeds':
        return isDark ? const Color(0xFFEAB308) : const Color(0xFFCA8A04);
      case 'cash crops':
        return isDark ? const Color(0xFF06B6D4) : const Color(0xFF0284C7);
      case 'spices':
        return isDark ? const Color(0xFFF43F5E) : const Color(0xFFE11D48);
      default:
        return isDark ? const Color(0xFF34D399) : const Color(0xFF2E7D32);
    }
  }
}
