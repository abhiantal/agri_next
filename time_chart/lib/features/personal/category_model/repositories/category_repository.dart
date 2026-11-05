import 'dart:convert'; // Add this import

import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/category_model.dart';
import 'package:time_chart/services/powersync_service.dart';
import 'package:time_chart/services/supabase_service.dart';

/// Repository for managing task categories in PowerSync (Offline-First)
class CategoryRepository {
  final PowerSyncService _powerSync;
  final SupabaseService _supabase;
  static const String _tableName = 'categories';

  static final CategoryRepository _instance = CategoryRepository._internal();
  factory CategoryRepository({
    PowerSyncService? powerSync,
    SupabaseService? supabase,
  }) {
    return _instance;
  }

  CategoryRepository._internal({
    PowerSyncService? powerSync,
    SupabaseService? supabase,
  }) : _powerSync = powerSync ?? PowerSyncService(),
       _supabase = supabase ?? SupabaseService();

  /// Gets the current authenticated user ID
  String? get _currentUserId => _supabase.currentUserId;

  /// Get categories by type
  Future<List<Category>> getCategoriesByType(String categoryFor) async {
    try {
      final userId = _currentUserId;

      // Fetch global categories
      final globalResults = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE category_for = ? AND is_global = ? ORDER BY category_type',
        parameters: [categoryFor, 1], // 1 for true
      );

      List<Category> globalCategories = globalResults
          .map((row) => Category.fromJson(_rowToModel(row)))
          .toList();

      // Fetch user categories if logged in
      List<Category> userCategories = [];
      if (userId != null) {
        final userResults = await _powerSync.executeQuery(
          'SELECT * FROM $_tableName WHERE category_for = ? AND user_id = ? AND is_global = ? ORDER BY category_type',
          parameters: [categoryFor, userId, 0], // 0 for false
        );

        userCategories = userResults
            .map((row) => Category.fromJson(_rowToModel(row)))
            .toList();
      }

      // If empty locally and online, fetch from Supabase
      if ((globalCategories.isEmpty && userCategories.isEmpty) &&
          _powerSync.isOnline) {
        logI(
          'Local categories empty. Fetching from Supabase cloud directly for type: $categoryFor',
        );
        try {
          final cloudCategories = await _fetchCategoriesFromSupabase(
            categoryFor,
          );
          if (cloudCategories.isNotEmpty) {
            for (var category in cloudCategories) {
              await _saveCategoryLocally(category);
            }
            globalCategories = cloudCategories
                .where((c) => c.isGlobal)
                .toList();
            userCategories = cloudCategories
                .where((c) => c.userId == userId && !c.isGlobal)
                .toList();
          }
        } catch (e) {
          logW('Failed to fetch/save categories from Supabase directly: $e');
        }
      }

      // Combine and return (user categories first, then global)
      return [...userCategories, ...globalCategories];
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Fetch categories');
      return [];
    }
  }

  /// Get all categories
  Future<List<Category>> getAllCategories() async {
    try {
      final userId = _currentUserId;

      // Fetch global categories
      final globalResults = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE is_global = ? ORDER BY category_for, category_type',
        parameters: [1],
      );

      List<Category> globalCategories = globalResults
          .map((row) => Category.fromJson(_rowToModel(row)))
          .toList();

      // Fetch user categories if logged in
      List<Category> userCategories = [];
      if (userId != null) {
        final userResults = await _powerSync.executeQuery(
          'SELECT * FROM $_tableName WHERE user_id = ? AND is_global = ? ORDER BY category_for, created_at DESC',
          parameters: [userId, 0],
        );

        userCategories = userResults
            .map((row) => Category.fromJson(_rowToModel(row)))
            .toList();
      }

      // If empty locally and online, fetch from Supabase
      if ((globalCategories.isEmpty && userCategories.isEmpty) &&
          _powerSync.isOnline) {
        logI(
          'Local categories empty. Fetching all categories from Supabase cloud directly',
        );
        try {
          final cloudCategories = await _fetchAllCategoriesFromSupabase();
          if (cloudCategories.isNotEmpty) {
            for (var category in cloudCategories) {
              await _saveCategoryLocally(category);
            }
            globalCategories = cloudCategories
                .where((c) => c.isGlobal)
                .toList();
            userCategories = cloudCategories
                .where((c) => c.userId == userId && !c.isGlobal)
                .toList();
          }
        } catch (e) {
          logW(
            'Failed to fetch/save all categories from Supabase directly: $e',
          );
        }
      }

      return [...userCategories, ...globalCategories];
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Fetch all categories');
      return [];
    }
  }

  /// Get only global categories
  Future<List<Category>> getGlobalCategories() async {
    try {
      final results = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE is_global = ? ORDER BY category_for, category_type',
        parameters: [1],
      );

      return results.map((row) => Category.fromJson(_rowToModel(row))).toList();
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Fetch global categories');
      return [];
    }
  }

  /// Get only user's custom categories
  Future<List<Category>> getUserCategories() async {
    try {
      final userId = _currentUserId;
      if (userId == null) return [];

      final results = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE user_id = ? AND is_global = ? ORDER BY category_for, created_at DESC',
        parameters: [userId, 0],
      );

      return results.map((row) => Category.fromJson(_rowToModel(row))).toList();
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Fetch user categories');
      return [];
    }
  }

  /// Create a new user category_model
  Future<Category?> createCategory({
    required String categoryFor,
    required String categoryType,
    List<String>? subTypes,
    String? description,
    String? color,
    String? icon,
  }) async {
    try {
      final userId = _currentUserId;
      if (userId == null || userId.toString().trim().isEmpty) {
        logE(
          '❌ Action denied: Cannot create category without active user session',
        );
        ErrorHandler.showErrorSnackbar(
          'You must be logged in to create a category',
          title: 'Session Error',
        );
        return null;
      }

      // Check if category_model already exists
      final exists = await categoryExists(categoryType, categoryFor);
      if (exists) {
        throw Exception('Category "$categoryType" already exists');
      }

      final now = DateTime.now().toIso8601String();

      final cleanSubTypes = (subTypes ?? [])
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList();

      final insertData = {
        'user_id': userId,
        'category_for': categoryFor,
        'category_type': categoryType.trim(),
        'sub_types': jsonEncode({'items': cleanSubTypes}),
        'description': description?.trim().isEmpty == true
            ? null
            : description?.trim(),
        'color': color ?? '#4CAF50',
        'icon': icon ?? '📁',
        'is_global': 0,
        'is_active': 1,
        'sort_order': 0,
        'metadata': jsonEncode({}),
        'created_at': now,
        'updated_at': now,
      };

      final id = await _powerSync.insert(_tableName, insertData);

      logI('✅ Category created locally: $id');

      // Return the created category_model
      return Category(
        id: id,
        userId: userId,
        categoryFor: categoryFor,
        categoryType: categoryType.trim(),
        subTypes: cleanSubTypes,
        description: description?.trim().isEmpty == true
            ? null
            : description?.trim(),
        color: color ?? '#4CAF50',
        icon: icon ?? '📁',
        isGlobal: false,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Create category_model');
      return null;
    }
  }

  /// Update user category_model
  Future<Category?> updateCategory({
    required String categoryId,
    String? categoryType,
    List<String>? subTypes,
    String? description,
    String? color,
    String? icon,
  }) async {
    try {
      final updates = <String, dynamic>{};

      if (categoryType != null) updates['category_type'] = categoryType.trim();
      if (subTypes != null) {
        final cleanSubTypes = subTypes
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toSet()
            .toList();
        updates['sub_types'] = jsonEncode({'items': cleanSubTypes});
      }
      if (description != null) {
        updates['description'] = description.trim().isEmpty
            ? null
            : description.trim();
      }
      if (color != null) updates['color'] = color;
      if (icon != null) updates['icon'] = icon;

      // Always update updated_at
      updates['updated_at'] = DateTime.now().toIso8601String();

      if (updates.isEmpty) return null;

      await _powerSync.update(_tableName, updates, categoryId);

      logI('✅ Category updated: $categoryId');

      // Fetch the full updated record to return
      final result = await _powerSync.getById(_tableName, categoryId);
      if (result != null) {
        return Category.fromJson(_rowToModel(result));
      }
      return null;
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Update category');
      return null;
    }
  }

  /// Delete user category_model (Syncs to Cloud automatically)
  Future<void> deleteCategory(String categoryId) async {
    try {
      // PowerSync handles the cloud deletion automatically via sync
      await _powerSync.delete(_tableName, categoryId);
      logI('✅ Category deleted: $categoryId');
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Delete category');
      throw Exception('Failed to delete category: $e');
    }
  }

  /// Add sub-type to existing category_model
  Future<Category?> addSubType(String categoryId, String newSubType) async {
    try {
      final result = await _powerSync.getById(_tableName, categoryId);

      if (result == null) return null;

      final category = Category.fromJson(_rowToModel(result));
      final updatedSubTypes = [...category.subTypes];

      final trimmed = newSubType.trim();
      if (trimmed.isNotEmpty && !updatedSubTypes.contains(trimmed)) {
        updatedSubTypes.add(trimmed);
      } else {
        return category; // Already exists or invalid
      }

      return await updateCategory(
        categoryId: categoryId,
        subTypes: updatedSubTypes,
      );
    } catch (e, stackTrace) {
      logE('Failed to add sub-type', error: e, stackTrace: stackTrace);
      return null;
    }
  }

  /// Remove sub-type from category_model
  Future<Category?> removeSubType(
    String categoryId,
    String subTypeToRemove,
  ) async {
    try {
      final result = await _powerSync.getById(_tableName, categoryId);

      if (result == null) return null;

      final category = Category.fromJson(_rowToModel(result));
      final updatedSubTypes = category.subTypes
          .where((st) => st != subTypeToRemove.trim())
          .toList();

      return await updateCategory(
        categoryId: categoryId,
        subTypes: updatedSubTypes,
      );
    } catch (e, stackTrace) {
      logE('Failed to remove sub-type', error: e, stackTrace: stackTrace);
      return null;
    }
  }

  /// Search categories
  Future<List<Category>> searchCategories(
    String query, {
    String? categoryFor,
  }) async {
    try {
      final userId = _currentUserId;
      final params = <dynamic>[];

      // Build query parts
      String sql =
          'SELECT * FROM $_tableName WHERE (category_type LIKE ? OR description LIKE ?)';
      params.add('%$query%');
      params.add('%$query%');

      // Filter by category_for
      if (categoryFor != null) {
        sql += ' AND category_for = ?';
        params.add(categoryFor);
      }

      // Filter by user/global (Global OR (User AND ID))
      if (userId != null) {
        sql += ' AND (is_global = ? OR user_id = ?)';
        params.add(1);
        params.add(userId);
      } else {
        sql += ' AND is_global = ?';
        params.add(1);
      }

      sql += ' ORDER BY category_type';

      final results = await _powerSync.executeQuery(sql, parameters: params);

      return results.map((row) => Category.fromJson(_rowToModel(row))).toList();
    } catch (e, stackTrace) {
      logE('Failed to search categories', error: e, stackTrace: stackTrace);
      return [];
    }
  }

  /// Check if category_model exists for user
  Future<bool> categoryExists(String categoryType, String categoryFor) async {
    try {
      final userId = _currentUserId;
      if (userId == null) return false;

      final results = await _powerSync.executeQuery(
        'SELECT id FROM $_tableName WHERE category_type = ? AND category_for = ? AND user_id = ?',
        parameters: [categoryType.trim(), categoryFor, userId],
      );

      return results.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  /// Helper to convert SQLite row to Model JSON
  Map<String, dynamic> _rowToModel(Map<String, dynamic> row) {
    final map = _powerSync.parseJsonbFields(row, ['sub_types', 'metadata']);

    // Standardize sub_types parsing using Category.parseSubTypes
    map['sub_types'] = Category.parseSubTypes(map['sub_types']);

    // Convert boolean integer/string fields to booleans defensively
    if (map['is_global'] is int) {
      map['is_global'] = (map['is_global'] as int) == 1;
    } else if (map['is_global'] is String) {
      final s = map['is_global'].toString().toLowerCase().trim();
      map['is_global'] = s == '1' || s == 'true';
    } else if (map['is_global'] is bool) {
      // already a boolean
    } else if (map['is_global'] != null) {
      map['is_global'] =
          map['is_global'].toString().toLowerCase() == 'true' ||
          map['is_global'].toString() == '1';
    }

    return map;
  }

  List<String> _parseJsonbStringList(dynamic v) => Category.parseSubTypes(v);

  /// Saves a category locally in PowerSync SQLite database
  Future<void> _saveCategoryLocally(Category category) async {
    try {
      final localData = {
        'id': category.id,
        'user_id': category.userId,
        'category_for': category.categoryFor,
        'category_type': category.categoryType,
        'sub_types': jsonEncode({'items': category.subTypes}),
        'description': category.description,
        'color': category.color,
        'icon': category.icon,
        'is_global': category.isGlobal ? 1 : 0,
        'is_active': 1,
        'sort_order': 0,
        'metadata': jsonEncode({}),
        'created_at': category.createdAt.toIso8601String(),
        'updated_at': category.updatedAt.toIso8601String(),
      };

      await _powerSync.put(_tableName, localData);
      logI(
        '✓ Saved category ${category.categoryType} locally in PowerSync SQLite',
      );
    } catch (e, stackTrace) {
      logW(
        'Failed to save category locally: $e',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// Fetches categories from Supabase directly
  Future<List<Category>> _fetchCategoriesFromSupabase(
    String categoryFor,
  ) async {
    try {
      final userId = _currentUserId;

      var query = _supabase.client
          .from(_tableName)
          .select()
          .eq('category_for', categoryFor);

      if (userId != null) {
        query = query.or('is_global.eq.true,user_id.eq.$userId');
      } else {
        query = query.eq('is_global', true);
      }

      final response = await query;

      final List<dynamic> list = response as List<dynamic>;

      return list.map((json) {
        final Map<String, dynamic> map = Map<String, dynamic>.from(json);
        if (map['sub_types'] is String) {
          map['sub_types'] = _parseJsonbStringList(map['sub_types']);
        }
        return Category.fromJson(map);
      }).toList();
    } catch (e, stackTrace) {
      logE(
        'Error fetching categories from Supabase: $e',
        error: e,
        stackTrace: stackTrace,
      );
      return [];
    }
  }

  /// Fetches all categories from Supabase directly
  Future<List<Category>> _fetchAllCategoriesFromSupabase() async {
    try {
      final userId = _currentUserId;

      var query = _supabase.client.from(_tableName).select();

      if (userId != null) {
        query = query.or('is_global.eq.true,user_id.eq.$userId');
      } else {
        query = query.eq('is_global', true);
      }

      final response = await query;

      final List<dynamic> list = response as List<dynamic>;

      return list.map((json) {
        final Map<String, dynamic> map = Map<String, dynamic>.from(json);
        if (map['sub_types'] is String) {
          map['sub_types'] = _parseJsonbStringList(map['sub_types']);
        }
        return Category.fromJson(map);
      }).toList();
    } catch (e, stackTrace) {
      logE(
        'Error fetching all categories from Supabase: $e',
        error: e,
        stackTrace: stackTrace,
      );
      return [];
    }
  }
}
