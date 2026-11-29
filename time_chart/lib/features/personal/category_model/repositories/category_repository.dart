import 'dart:convert';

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
  static const int _maxQueryLimit = 250;

  /// Last user-friendly error message from a failed repository operation.
  String? lastErrorMessage;

  static final CategoryRepository _instance = CategoryRepository._internal();

  /// Returns the singleton instance by default, or an isolated instance when
  /// custom dependencies are injected (e.g., in tests).
  factory CategoryRepository({
    PowerSyncService? powerSync,
    SupabaseService? supabase,
  }) {
    if (powerSync != null || supabase != null) {
      return CategoryRepository._internal(
        powerSync: powerSync,
        supabase: supabase,
      );
    }
    return _instance;
  }

  CategoryRepository._internal({
    PowerSyncService? powerSync,
    SupabaseService? supabase,
  }) : _powerSync = powerSync ?? PowerSyncService(),
       _supabase = supabase ?? SupabaseService();

  /// Gets the current authenticated user ID (null if signed out/blank)
  String? get _currentUserId {
    final uid = _supabase.currentUserId?.trim();
    return (uid != null && uid.isNotEmpty) ? uid : null;
  }

  String _escapeLikePattern(String input) => input
      .replaceAll(r'\', r'\\')
      .replaceAll('%', r'\%')
      .replaceAll('_', r'\_');

  bool _isAllowedCategoryFor(String categoryFor) =>
      CategoryForType.all.contains(categoryFor.trim());

  /// Get active categories by type (user custom categories + global categories).
  Future<List<Category>> getCategoriesByType(String categoryFor) async {
    try {
      final cleanFor = categoryFor.trim();
      if (cleanFor.isEmpty) return [];

      final userId = _currentUserId;

      // Fetch active global categories
      final globalResults = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE category_for = ? AND is_global = ? AND COALESCE(is_active, 1) = 1 ORDER BY COALESCE(sort_order, 0) ASC, category_type ASC LIMIT $_maxQueryLimit',
        parameters: [cleanFor, 1],
      );

      List<Category> globalCategories = globalResults
          .map((row) => Category.fromJson(_rowToModel(row)))
          .toList();

      // Fetch active user categories if logged in
      List<Category> userCategories = [];
      if (userId != null) {
        final userResults = await _powerSync.executeQuery(
          'SELECT * FROM $_tableName WHERE category_for = ? AND user_id = ? AND is_global = ? AND COALESCE(is_active, 1) = 1 ORDER BY COALESCE(sort_order, 0) ASC, category_type ASC LIMIT $_maxQueryLimit',
          parameters: [cleanFor, userId, 0],
        );

        userCategories = userResults
            .map((row) => Category.fromJson(_rowToModel(row)))
            .toList();
      }

      // If empty locally and online, fetch from Supabase
      if ((globalCategories.isEmpty && userCategories.isEmpty) &&
          _powerSync.isOnline) {
        logI(
          'Local categories empty. Fetching from Supabase cloud directly for type: $cleanFor',
        );
        try {
          final cloudCategories = await _fetchCategoriesFromSupabase(cleanFor);
          if (cloudCategories.isNotEmpty) {
            for (final category in cloudCategories) {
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

  /// Get all active categories for the current user + global categories.
  Future<List<Category>> getAllCategories() async {
    try {
      final userId = _currentUserId;

      final globalResults = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE is_global = ? AND COALESCE(is_active, 1) = 1 ORDER BY category_for ASC, COALESCE(sort_order, 0) ASC, category_type ASC LIMIT 500',
        parameters: [1],
      );

      List<Category> globalCategories = globalResults
          .map((row) => Category.fromJson(_rowToModel(row)))
          .toList();

      List<Category> userCategories = [];
      if (userId != null) {
        final userResults = await _powerSync.executeQuery(
          'SELECT * FROM $_tableName WHERE user_id = ? AND is_global = ? AND COALESCE(is_active, 1) = 1 ORDER BY category_for ASC, created_at DESC LIMIT 500',
          parameters: [userId, 0],
        );

        userCategories = userResults
            .map((row) => Category.fromJson(_rowToModel(row)))
            .toList();
      }

      if ((globalCategories.isEmpty && userCategories.isEmpty) &&
          _powerSync.isOnline) {
        logI(
          'Local categories empty. Fetching all categories from Supabase cloud directly',
        );
        try {
          final cloudCategories = await _fetchAllCategoriesFromSupabase();
          if (cloudCategories.isNotEmpty) {
            for (final category in cloudCategories) {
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

  /// Get only active global categories
  Future<List<Category>> getGlobalCategories() async {
    try {
      final results = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE is_global = ? AND COALESCE(is_active, 1) = 1 ORDER BY category_for ASC, COALESCE(sort_order, 0) ASC, category_type ASC LIMIT 500',
        parameters: [1],
      );

      return results.map((row) => Category.fromJson(_rowToModel(row))).toList();
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Fetch global categories');
      return [];
    }
  }

  /// Get only current user's active custom categories
  Future<List<Category>> getUserCategories() async {
    try {
      final userId = _currentUserId;
      if (userId == null) return [];

      final results = await _powerSync.executeQuery(
        'SELECT * FROM $_tableName WHERE user_id = ? AND is_global = ? AND COALESCE(is_active, 1) = 1 ORDER BY category_for ASC, created_at DESC LIMIT $_maxQueryLimit',
        parameters: [userId, 0],
      );

      return results.map((row) => Category.fromJson(_rowToModel(row))).toList();
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Fetch user categories');
      return [];
    }
  }

  /// Create a new user category
  Future<Category?> createCategory({
    required String categoryFor,
    required String categoryType,
    List<String>? subTypes,
    String? description,
    String? color,
    String? icon,
  }) async {
    lastErrorMessage = null;
    try {
      final userId = _currentUserId;
      if (userId == null) {
        logE(
          '❌ Action denied: Cannot create category without active user session',
        );
        lastErrorMessage = 'You must be signed in to create a category.';
        return null;
      }

      final cleanFor = categoryFor.trim();
      final cleanType = categoryType.trim();
      if (!_isAllowedCategoryFor(cleanFor)) {
        lastErrorMessage = 'Invalid category scope.';
        return null;
      }
      if (cleanType.isEmpty) {
        lastErrorMessage = 'Category name cannot be empty.';
        return null;
      }

      // Check case-insensitively if category already exists for this user
      final exists = await categoryExists(cleanType, cleanFor);
      if (exists) {
        lastErrorMessage = 'Category "$cleanType" already exists.';
        return null;
      }

      final now = DateTime.now();
      final nowIso = now.toIso8601String();

      final cleanSubTypes = (subTypes ?? [])
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toSet()
          .toList();
      final cleanDesc = description?.trim().isEmpty == true
          ? null
          : description?.trim();
      final cleanColor = (color?.trim().isNotEmpty ?? false)
          ? color!.trim()
          : '#4CAF50';
      final cleanIcon = (icon?.trim().isNotEmpty ?? false)
          ? icon!.trim()
          : '📁';

      final insertData = {
        'user_id': userId,
        'category_for': cleanFor,
        'category_type': cleanType,
        'sub_types': jsonEncode({'items': cleanSubTypes}),
        'description': cleanDesc,
        'color': cleanColor,
        'icon': cleanIcon,
        'is_global': 0,
        'is_active': 1,
        'sort_order': 0,
        'metadata': jsonEncode({}),
        'created_at': nowIso,
        'updated_at': nowIso,
      };

      final id = await _powerSync.insert(_tableName, insertData);
      logI('✅ Category created locally: $id');

      return Category(
        id: id,
        userId: userId,
        categoryFor: cleanFor,
        categoryType: cleanType,
        subTypes: cleanSubTypes,
        description: cleanDesc,
        color: cleanColor,
        icon: cleanIcon,
        isGlobal: false,
        isActive: true,
        sortOrder: 0,
        metadata: const {},
        createdAt: now,
        updatedAt: now,
      );
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Create category');
      lastErrorMessage = 'Unable to create category. Please try again.';
      return null;
    }
  }

  /// Update an owned, non-global user category
  Future<Category?> updateCategory({
    required String categoryId,
    String? categoryType,
    List<String>? subTypes,
    String? description,
    String? color,
    String? icon,
  }) async {
    lastErrorMessage = null;
    try {
      final cleanId = categoryId.trim();
      final userId = _currentUserId;
      if (cleanId.isEmpty || userId == null) {
        lastErrorMessage = 'You must be signed in to update a category.';
        return null;
      }

      // Enforce ownership & immutability of global categories locally as well as RLS
      final existingRaw = await _powerSync.getById(_tableName, cleanId);
      if (existingRaw == null) {
        lastErrorMessage = 'Category not found.';
        return null;
      }
      final existing = Category.fromJson(_rowToModel(existingRaw));
      if (existing.isGlobal || existing.userId != userId) {
        logW('⚠️ Unauthorized update attempt on category $cleanId');
        lastErrorMessage = 'You can only edit your own custom categories.';
        return null;
      }

      final updates = <String, dynamic>{};

      if (categoryType != null) {
        final trimmed = categoryType.trim();
        if (trimmed.isEmpty) {
          lastErrorMessage = 'Category name cannot be empty.';
          return null;
        }
        if (trimmed.toLowerCase() != existing.categoryType.toLowerCase()) {
          final dup = await categoryExists(trimmed, existing.categoryFor);
          if (dup) {
            lastErrorMessage = 'Category "$trimmed" already exists.';
            return null;
          }
        }
        updates['category_type'] = trimmed;
      }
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
      if (color != null && color.trim().isNotEmpty) {
        updates['color'] = color.trim();
      }
      if (icon != null && icon.trim().isNotEmpty) {
        updates['icon'] = icon.trim();
      }

      if (updates.isEmpty) return existing;

      updates['updated_at'] = DateTime.now().toIso8601String();

      await _powerSync.update(_tableName, updates, cleanId);

      logI('✅ Category updated: $cleanId');

      final result = await _powerSync.getById(_tableName, cleanId);
      if (result != null) {
        return Category.fromJson(_rowToModel(result));
      }
      return null;
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Update category');
      lastErrorMessage = 'Unable to update category. Please try again.';
      return null;
    }
  }

  /// Delete an owned, non-global user category (Syncs to Cloud automatically).
  /// Returns `true` when deleted locally, `false` otherwise.
  Future<bool> deleteCategory(String categoryId) async {
    lastErrorMessage = null;
    try {
      final cleanId = categoryId.trim();
      final userId = _currentUserId;
      if (cleanId.isEmpty || userId == null) {
        lastErrorMessage = 'You must be signed in to delete a category.';
        return false;
      }

      final existingRaw = await _powerSync.getById(_tableName, cleanId);
      if (existingRaw == null) {
        lastErrorMessage = 'Category no longer exists.';
        return false;
      }
      final existing = Category.fromJson(_rowToModel(existingRaw));
      if (existing.isGlobal || existing.userId != userId) {
        logW('⚠️ Unauthorized delete attempt on category $cleanId');
        lastErrorMessage =
            'Global or other users categories cannot be deleted.';
        return false;
      }

      await _powerSync.delete(_tableName, cleanId);
      logI('✅ Category deleted: $cleanId');
      return true;
    } catch (e, stackTrace) {
      ErrorHandler.handleError(e, stackTrace, 'Delete category');
      lastErrorMessage = 'Unable to delete category. Please try again.';
      return false;
    }
  }

  /// Add sub-type to existing owned category
  Future<Category?> addSubType(String categoryId, String newSubType) async {
    lastErrorMessage = null;
    try {
      final cleanId = categoryId.trim();
      final userId = _currentUserId;
      if (cleanId.isEmpty || userId == null) {
        lastErrorMessage = 'Session expired. Please sign in again.';
        return null;
      }

      final result = await _powerSync.getById(_tableName, cleanId);
      if (result == null) {
        lastErrorMessage = 'Category not found.';
        return null;
      }

      final category = Category.fromJson(_rowToModel(result));
      if (category.isGlobal || category.userId != userId) {
        lastErrorMessage = 'Cannot modify sub-types of this category.';
        return null;
      }

      final updatedSubTypes = [...category.subTypes];
      final trimmed = newSubType.trim();
      if (trimmed.isEmpty) {
        lastErrorMessage = 'Sub-type cannot be empty.';
        return null;
      }
      if (updatedSubTypes.any(
        (s) => s.toLowerCase() == trimmed.toLowerCase(),
      )) {
        return category; // Already exists
      }
      updatedSubTypes.add(trimmed);

      return await updateCategory(
        categoryId: cleanId,
        subTypes: updatedSubTypes,
      );
    } catch (e, stackTrace) {
      logE('Failed to add sub-type', error: e, stackTrace: stackTrace);
      lastErrorMessage = 'Unable to add sub-type.';
      return null;
    }
  }

  /// Remove sub-type from existing owned category
  Future<Category?> removeSubType(
    String categoryId,
    String subTypeToRemove,
  ) async {
    lastErrorMessage = null;
    try {
      final cleanId = categoryId.trim();
      final userId = _currentUserId;
      if (cleanId.isEmpty || userId == null) {
        lastErrorMessage = 'Session expired. Please sign in again.';
        return null;
      }

      final result = await _powerSync.getById(_tableName, cleanId);
      if (result == null) {
        lastErrorMessage = 'Category not found.';
        return null;
      }

      final category = Category.fromJson(_rowToModel(result));
      if (category.isGlobal || category.userId != userId) {
        lastErrorMessage = 'Cannot modify sub-types of this category.';
        return null;
      }

      final targetLower = subTypeToRemove.trim().toLowerCase();
      final updatedSubTypes = category.subTypes
          .where((st) => st.trim().toLowerCase() != targetLower)
          .toList();

      return await updateCategory(
        categoryId: cleanId,
        subTypes: updatedSubTypes,
      );
    } catch (e, stackTrace) {
      logE('Failed to remove sub-type', error: e, stackTrace: stackTrace);
      lastErrorMessage = 'Unable to remove sub-type.';
      return null;
    }
  }

  /// Search active categories (escaping SQLite LIKE wildcards & bounding rows)
  Future<List<Category>> searchCategories(
    String query, {
    String? categoryFor,
  }) async {
    try {
      final cleanQuery = query.trim();
      if (cleanQuery.isEmpty) {
        if (categoryFor != null && categoryFor.trim().isNotEmpty) {
          return await getCategoriesByType(categoryFor);
        }
        return await getAllCategories();
      }

      final userId = _currentUserId;
      final escaped = _escapeLikePattern(cleanQuery);
      final pattern = '%$escaped%';
      final params = <dynamic>[pattern, pattern];

      String sql =
          "SELECT * FROM $_tableName WHERE COALESCE(is_active, 1) = 1 AND (category_type LIKE ? ESCAPE '\\' OR COALESCE(description, '') LIKE ? ESCAPE '\\')";

      if (categoryFor != null && categoryFor.trim().isNotEmpty) {
        sql += ' AND category_for = ?';
        params.add(categoryFor.trim());
      }

      if (userId != null) {
        sql += ' AND (is_global = ? OR user_id = ?)';
        params.add(1);
        params.add(userId);
      } else {
        sql += ' AND is_global = ?';
        params.add(1);
      }

      sql +=
          ' ORDER BY is_global DESC, COALESCE(sort_order, 0) ASC, category_type ASC LIMIT 100';

      final results = await _powerSync.executeQuery(sql, parameters: params);

      return results.map((row) => Category.fromJson(_rowToModel(row))).toList();
    } catch (e, stackTrace) {
      logE('Failed to search categories', error: e, stackTrace: stackTrace);
      return [];
    }
  }

  /// Check case-insensitively if active category exists for current user
  Future<bool> categoryExists(String categoryType, String categoryFor) async {
    try {
      final userId = _currentUserId;
      final cleanType = categoryType.trim();
      final cleanFor = categoryFor.trim();
      if (userId == null || cleanType.isEmpty || cleanFor.isEmpty) {
        return false;
      }

      final results = await _powerSync.executeQuery(
        'SELECT id FROM $_tableName WHERE LOWER(TRIM(category_type)) = LOWER(?) AND category_for = ? AND user_id = ? AND COALESCE(is_active, 1) = 1 LIMIT 1',
        parameters: [cleanType, cleanFor, userId],
      );

      return results.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Helper to convert SQLite row to Model JSON
  Map<String, dynamic> _rowToModel(Map<String, dynamic> row) {
    final map = _powerSync.parseJsonbFields(row, ['sub_types', 'metadata']);
    map['sub_types'] = Category.parseSubTypes(map['sub_types']);
    map['is_global'] = _parseSqliteBool(map['is_global'], fallback: false);
    map['is_active'] = _parseSqliteBool(map['is_active'], fallback: true);
    return map;
  }

  bool _parseSqliteBool(dynamic v, {required bool fallback}) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) {
      final s = v.toLowerCase().trim();
      if (s == '1' || s == 'true') return true;
      if (s == '0' || s == 'false') return false;
    }
    return fallback;
  }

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
        'is_active': category.isActive ? 1 : 0,
        'sort_order': category.sortOrder,
        'metadata': jsonEncode(category.metadata),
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

  /// Fetches active categories from Supabase directly
  Future<List<Category>> _fetchCategoriesFromSupabase(
    String categoryFor,
  ) async {
    try {
      final userId = _currentUserId;

      var query = _supabase.client
          .from(_tableName)
          .select()
          .eq('category_for', categoryFor)
          .eq('is_active', true);

      if (userId != null) {
        query = query.or('is_global.eq.true,user_id.eq.$userId');
      } else {
        query = query.eq('is_global', true);
      }

      final response = await query
          .order('is_global', ascending: false)
          .order('sort_order', ascending: true)
          .order('category_type', ascending: true)
          .limit(_maxQueryLimit);

      final List<dynamic> list = response as List<dynamic>;

      return list.map((json) {
        final Map<String, dynamic> map = Map<String, dynamic>.from(json);
        if (map['sub_types'] is String) {
          map['sub_types'] = Category.parseSubTypes(map['sub_types']);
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

  /// Fetches all active categories from Supabase directly
  Future<List<Category>> _fetchAllCategoriesFromSupabase() async {
    try {
      final userId = _currentUserId;

      var query = _supabase.client
          .from(_tableName)
          .select()
          .eq('is_active', true);

      if (userId != null) {
        query = query.or('is_global.eq.true,user_id.eq.$userId');
      } else {
        query = query.eq('is_global', true);
      }

      final response = await query
          .order('category_for', ascending: true)
          .order('is_global', ascending: false)
          .order('sort_order', ascending: true)
          .limit(500);

      final List<dynamic> list = response as List<dynamic>;

      return list.map((json) {
        final Map<String, dynamic> map = Map<String, dynamic>.from(json);
        if (map['sub_types'] is String) {
          map['sub_types'] = Category.parseSubTypes(map['sub_types']);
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
