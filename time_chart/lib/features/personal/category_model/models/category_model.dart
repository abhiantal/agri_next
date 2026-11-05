import 'dart:convert';

/// Model representing a task category_model
class Category {
  /// Unique identifier for the category_model
  final String id;

  /// ID of the user who owns this category_model (null for global)
  final String? userId;

  /// Context this category_model is used for (e.g., long_goal, day_task)
  final String categoryFor;

  /// The type/name of the category_model
  final String categoryType;

  /// List of sub-types associated with this category_model
  final List<String> subTypes;

  /// Optional description of the category_model
  final String? description;

  /// Color associated with the category_model (hex string)
  final String color;

  /// Icon associated with the category_model
  final String icon;

  /// Whether this is a global (system) category_model
  final bool isGlobal;

  /// Convenience getter for the category name/type
  String get name => categoryType;

  /// Timestamp when the category_model was created
  final DateTime createdAt;

  /// Timestamp when the category_model was last updated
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
      color: json['color']?.toString() ?? '#4CAF50',
      icon: json['icon']?.toString() ?? '📁',
      isGlobal:
          json['is_global'] == true ||
          json['is_global'] == 1 ||
          json['is_global']?.toString().toLowerCase() == 'true' ||
          json['is_global']?.toString() == '1',
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  /// Converts the category_model to a JSON map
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
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  /// Creates a copy of the category_model with updated fields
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
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Helper to parse subTypes from various dynamic formats (JSON, Postgres Array, List, Map)
  static List<String> parseSubTypes(dynamic v) => _parseJsonbStringList(v);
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
