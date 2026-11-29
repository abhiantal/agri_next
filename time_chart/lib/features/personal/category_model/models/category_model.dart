import 'dart:convert';
import 'package:flutter/material.dart';

/// Model representing a task category synced with `public.categories`.
class Category {
  /// Unique identifier for the category
  final String id;

  /// ID of the user who owns this category (null for global categories)
  final String? userId;

  /// Context this category is used for (e.g., long_goal, bucket, day_task, weekly_task, community)
  final String categoryFor;

  /// The type/name of the category
  final String categoryType;

  /// List of sub-types associated with this category
  final List<String> subTypes;

  /// Optional description of the category
  final String? description;

  /// Color associated with the category (hex string)
  final String color;

  /// Icon associated with the category
  final String icon;

  /// Whether this is a global (system) category
  final bool isGlobal;

  /// Whether this category is active
  final bool isActive;

  /// Display sort order (ascending)
  final int sortOrder;

  /// Optional JSONB metadata map
  final Map<String, dynamic> metadata;

  /// Convenience getter for the category name/type
  String get name => categoryType;

  /// Timestamp when the category was created
  final DateTime createdAt;

  /// Timestamp when the category was last updated
  final DateTime updatedAt;

  /// Creates a new [Category] instance
  Category({
    required this.id,
    this.userId,
    required this.categoryFor,
    required this.categoryType,
    this.subTypes = const [],
    this.description,
    required this.color,
    required this.icon,
    this.isGlobal = false,
    this.isActive = true,
    this.sortOrder = 0,
    this.metadata = const {},
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  /// Creates a [Category] from a JSON map
  factory Category.fromJson(Map<String, dynamic> json) {
    return Category(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString(),
      categoryFor: json['category_for']?.toString() ?? '',
      categoryType: json['category_type']?.toString() ?? '',
      subTypes: _parseJsonbStringList(json['sub_types']),
      description: json['description']?.toString(),
      color: (json['color']?.toString().trim().isNotEmpty ?? false)
          ? json['color'].toString().trim()
          : '#4CAF50',
      icon: (json['icon']?.toString().trim().isNotEmpty ?? false)
          ? json['icon'].toString().trim()
          : '📁',
      isGlobal: _parseBool(json['is_global'], fallback: false),
      isActive: _parseBool(json['is_active'], fallback: true),
      sortOrder: _parseInt(json['sort_order'], fallback: 0),
      metadata: _parseMetadataMap(json['metadata']),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  /// Converts the category to a JSON map matching `public.categories`
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'category_for': categoryFor,
      'category_type': categoryType,
      'sub_types': {'items': subTypes},
      'description': description,
      'color': color,
      'icon': icon,
      'is_global': isGlobal,
      'is_active': isActive,
      'sort_order': sortOrder,
      'metadata': metadata,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  /// Creates a copy of the category with updated fields
  Category copyWith({
    String? id,
    String? userId,
    String? categoryFor,
    String? categoryType,
    List<String>? subTypes,
    String? description,
    String? color,
    String? icon,
    bool? isGlobal,
    bool? isActive,
    int? sortOrder,
    Map<String, dynamic>? metadata,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Category(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      categoryFor: categoryFor ?? this.categoryFor,
      categoryType: categoryType ?? this.categoryType,
      subTypes: subTypes ?? this.subTypes,
      description: description ?? this.description,
      color: color ?? this.color,
      icon: icon ?? this.icon,
      isGlobal: isGlobal ?? this.isGlobal,
      isActive: isActive ?? this.isActive,
      sortOrder: sortOrder ?? this.sortOrder,
      metadata: metadata ?? this.metadata,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Helper to parse subTypes from various dynamic formats (JSON, Postgres Array, List, Map)
  static List<String> parseSubTypes(dynamic v) => _parseJsonbStringList(v);

  /// Parses `#RGB`, `#RRGGBB`, or `#AARRGGBB` strings safely with a fallback color.
  static Color parseHexColor(
    String? hexColor, {
    Color fallback = const Color(0xFF4CAF50),
  }) {
    if (hexColor == null) return fallback;
    final clean = hexColor.trim().replaceAll('#', '');
    if (clean.length == 3 && RegExp(r'^[0-9a-fA-F]{3}$').hasMatch(clean)) {
      final expanded = clean.split('').map((c) => '$c$c').join();
      final parsed = int.tryParse('FF$expanded', radix: 16);
      return parsed != null ? Color(parsed) : fallback;
    }
    if (clean.length == 6 && RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(clean)) {
      final parsed = int.tryParse('FF$clean', radix: 16);
      return parsed != null ? Color(parsed) : fallback;
    }
    if (clean.length == 8 && RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(clean)) {
      final parsed = int.tryParse(clean, radix: 16);
      return parsed != null ? Color(parsed) : fallback;
    }
    return fallback;
  }

  /// Returns black or white foreground text based on background luminance.
  static Color contrastTextFor(Color background) =>
      background.computeLuminance() > 0.5 ? Colors.black : Colors.white;
}

bool _parseBool(dynamic v, {required bool fallback}) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) {
    final lower = v.trim().toLowerCase();
    if (lower == 'true' || lower == '1') return true;
    if (lower == 'false' || lower == '0') return false;
  }
  return fallback;
}

int _parseInt(dynamic v, {required int fallback}) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim()) ?? fallback;
  return fallback;
}

Map<String, dynamic> _parseMetadataMap(dynamic v) {
  if (v is Map) return Map<String, dynamic>.from(v);
  if (v is String && v.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(v.trim());
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
  }
  return const {};
}

/// Helper class for category_model types constants
class CategoryForType {
  /// Category for long term goals
  static const String longGoal = 'long_goal';

  /// Category for bucket list items
  static const String bucket = 'bucket';

  /// Category for daily tasks
  static const String dayTask = 'day_task';

  /// Category for weekly tasks
  static const String weeklyTask = 'weekly_task';

  /// Category for communities
  static const String community = 'community';

  /// Returns all available category_model types
  static List<String> get all => [
    longGoal,
    bucket,
    dayTask,
    weeklyTask,
    community,
  ];

  /// Gets the display name for a category_model type
  static String getDisplayName(String type) {
    switch (type) {
      case longGoal:
        return 'Long Term Goal';
      case bucket:
        return 'Bucket List';
      case dayTask:
        return 'Daily Task';
      case weeklyTask:
        return 'Weekly Task';
      case community:
        return 'Community';
      default:
        return type;
    }
  }

  /// Gets the icon for a category_model type
  static String getIcon(String type) {
    switch (type) {
      case longGoal:
        return '🎯';
      case bucket:
        return '⭐';
      case dayTask:
        return '✅';
      case weeklyTask:
        return '📅';
      case community:
        return '👥';
      default:
        return '📁';
    }
  }
}

List<String> _parseJsonbStringList(dynamic v) {
  if (v == null) return [];
  if (v is List) {
    return v
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
  if (v is Map) {
    if (v.containsKey('items') && v['items'] is List) {
      return (v['items'] as List)
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    for (final key in ['sub_types', 'subtypes', 'data', 'values']) {
      if (v.containsKey(key) && v[key] is List) {
        return (v[key] as List)
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
    }
  }
  if (v is String && v.trim().isNotEmpty) {
    final str = v.trim();

    // 1. Try JSON decoding FIRST so {"items": [...]} or ["a", "b"] is properly parsed
    try {
      final decoded = jsonDecode(str);
      if (decoded is List) {
        return decoded
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
      if (decoded is Map) {
        if (decoded.containsKey('items') && decoded['items'] is List) {
          return (decoded['items'] as List)
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList();
        }
        for (final key in ['sub_types', 'subtypes', 'data', 'values']) {
          if (decoded.containsKey(key) && decoded[key] is List) {
            return (decoded[key] as List)
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList();
          }
        }
      }
    } catch (_) {}

    // 2. Check for PostgreSQL native curly brace array format: {a,b,c} or {"a","b"}
    if (str.startsWith('{') && str.endsWith('}')) {
      final content = str.substring(1, str.length - 1).trim();
      if (content.isEmpty) return [];
      return _parsePostgresArray(content);
    }

    // 3. Check for comma-separated string fallback: "Cardio, Gym, Running"
    if (str.contains(',')) {
      return str
          .split(',')
          .map((e) => e.replaceAll('"', '').trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    return [str];
  }
  return [];
}

List<String> _parsePostgresArray(String content) {
  final List<String> result = [];
  final StringBuffer current = StringBuffer();
  bool inQuote = false;

  for (int i = 0; i < content.length; i++) {
    final char = content[i];
    if (char == '"') {
      if (i > 0 && content[i - 1] == r'\') {
        current.write('"');
      } else {
        inQuote = !inQuote;
      }
    } else if (char == ',' && !inQuote) {
      final item = current.toString().trim();
      if (item.isNotEmpty) result.add(item);
      current.clear();
    } else {
      current.write(char);
    }
  }
  final last = current.toString().trim();
  if (last.isNotEmpty) result.add(last);
  return result;
}
