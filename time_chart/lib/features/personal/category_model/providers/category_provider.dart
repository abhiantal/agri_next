import 'package:time_chart/Authentication/provider/auth_provider.dart';
import 'package:flutter/foundation.dart' hide Category;
import 'package:time_chart/widgets/error_handler.dart';
import 'package:time_chart/widgets/logger.dart';
import '../models/category_model.dart';
import '../repositories/category_repository.dart';

/// Provider for managing category state cleanly with optimistic UI & rollback.
class CategoryProvider extends ChangeNotifier {
  CategoryRepository _repository;
  final bool _hasCustomRepository;

  CategoryProvider({CategoryRepository? repository})
    : _repository = repository ?? CategoryRepository(),
      _hasCustomRepository = repository != null;

  bool _isDisposed = false;
  String? _lastAuthUserId;

  void _safeNotify() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      super.notifyListeners();
    }
  }

  /// Synchronizes cached categories on login/logout/user switch.
  void updateAuth(AuthProvider auth) {
    final currentUid = auth.currentUser?.id;
    if (_lastAuthUserId == currentUid && auth.isAuthenticated) return;
    _lastAuthUserId = currentUid;
    if (!_hasCustomRepository) {
      _repository = CategoryRepository();
    }
    _categoriesCache.clear();
    _error = null;
    _safeNotify();
  }

  // Cache for different category types
  final Map<String, List<Category>> _categoriesCache = {};

  bool _isLoading = false;
  String? _error;

  /// Whether an operation is in progress
  bool get isLoading => _isLoading;

  /// Current user-friendly error message
  String? get error => _error;

  /// Get categories by type (with defensive unmodifiable copy)
  List<Category> getCategoriesByType(String categoryFor) {
    final list = _categoriesCache[categoryFor];
    return list == null ? const [] : List<Category>.unmodifiable(list);
  }

  /// Get all cached categories
  List<Category> get allCategories {
    return List<Category>.unmodifiable(
      _categoriesCache.values.expand((list) => list),
    );
  }

  /// Get a category by its ID
  Category? getCategoryById(String categoryId) {
    for (final list in _categoriesCache.values) {
      for (final cat in list) {
        if (cat.id == categoryId) return cat;
      }
    }
    return null;
  }

  /// Load categories for a specific type
  Future<void> loadCategoriesByType(
    String categoryFor, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _categoriesCache.containsKey(categoryFor)) {
      return;
    }

    _isLoading = true;
    _error = null;
    _safeNotify();

    try {
      final categories = await _repository.getCategoriesByType(categoryFor);
      if (_isDisposed) return;
      _categoriesCache[categoryFor] = List<Category>.from(categories);
      _error = _repository.lastErrorMessage;
    } catch (e, stackTrace) {
      _error = ErrorHandler.formatErrorMessage(
        e,
        fallback: 'Unable to load categories.',
      );
      logE('Error loading categories', error: e, stackTrace: stackTrace);
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  /// Load all categories
  Future<void> loadAllCategories({bool forceRefresh = false}) async {
    if (!forceRefresh && _categoriesCache.isNotEmpty) {
      return;
    }

    _isLoading = true;
    _error = null;
    _safeNotify();

    try {
      final allCategories = await _repository.getAllCategories();
      if (_isDisposed) return;

      _categoriesCache.clear();
      for (final category in allCategories) {
        _categoriesCache
            .putIfAbsent(category.categoryFor, () => [])
            .add(category);
      }

      _error = _repository.lastErrorMessage;
    } catch (e, stackTrace) {
      _error = ErrorHandler.formatErrorMessage(
        e,
        fallback: 'Unable to load categories.',
      );
      logE('Error loading all categories', error: e, stackTrace: stackTrace);
    } finally {
      _isLoading = false;
      _safeNotify();
    }
  }

  /// Create new user category with safe optimistic rollback on failure
  Future<Category?> createCategory({
    required String categoryFor,
    required String categoryType,
    List<String>? subTypes,
    String? description,
    String? color,
    String? icon,
  }) async {
    final tempId = 'temp_${DateTime.now().microsecondsSinceEpoch}';
    final tempCategory = Category(
      id: tempId,
      categoryFor: categoryFor,
      categoryType: categoryType.trim(),
      subTypes: subTypes ?? const [],
      description: description,
      color: color ?? '#4CAF50',
      icon: icon ?? '📁',
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    _error = null;
    _categoriesCache.putIfAbsent(categoryFor, () => []).add(tempCategory);
    _safeNotify();

    try {
      final newCategory = await _repository.createCategory(
        categoryFor: categoryFor,
        categoryType: categoryType,
        subTypes: subTypes,
        description: description,
        color: color,
        icon: icon,
      );
      if (_isDisposed) return newCategory;

      final list = _categoriesCache[categoryFor];
      if (newCategory != null && list != null) {
        final idx = list.indexWhere((c) => c.id == tempId);
        if (idx != -1) {
          list[idx] = newCategory;
        } else {
          list.add(newCategory);
        }
        logI('Created new category: ${newCategory.categoryType}');
      } else {
        list?.removeWhere((c) => c.id == tempId);
        _error = _repository.lastErrorMessage ?? 'Unable to create category.';
      }

      _safeNotify();
      return newCategory;
    } catch (e, stackTrace) {
      _categoriesCache[categoryFor]?.removeWhere((c) => c.id == tempId);
      _error = ErrorHandler.formatErrorMessage(
        e,
        fallback: 'Unable to create category.',
      );
      logE('Error creating category', error: e, stackTrace: stackTrace);
      _safeNotify();
      return null;
    }
  }

  /// Update category with optimistic update and rollback on failure
  Future<bool> updateCategory({
    required String categoryId,
    String? categoryType,
    List<String>? subTypes,
    String? description,
    String? color,
    String? icon,
  }) async {
    Category? existing;
    String? existingCategoryFor;
    int existingIndex = -1;

    for (final catFor in _categoriesCache.keys) {
      final idx = _categoriesCache[catFor]!.indexWhere(
        (c) => c.id == categoryId,
      );
      if (idx != -1) {
        existing = _categoriesCache[catFor]![idx];
        existingCategoryFor = catFor;
        existingIndex = idx;
        break;
      }
    }

    if (existing != null && existingCategoryFor != null) {
      final tempCategory = existing.copyWith(
        categoryType: categoryType ?? existing.categoryType,
        subTypes: subTypes ?? existing.subTypes,
        description: description ?? existing.description,
        color: color ?? existing.color,
        icon: icon ?? existing.icon,
      );
      _categoriesCache[existingCategoryFor]![existingIndex] = tempCategory;
      _safeNotify();
    }

    try {
      _error = null;
      final updatedCategory = await _repository.updateCategory(
        categoryId: categoryId,
        categoryType: categoryType,
        subTypes: subTypes,
        description: description,
        color: color,
        icon: icon,
      );
      if (_isDisposed) return updatedCategory != null;

      if (updatedCategory != null) {
        if (existingCategoryFor != null && existingIndex != -1) {
          _categoriesCache[existingCategoryFor]![existingIndex] =
              updatedCategory;
        }
      } else {
        if (existing != null &&
            existingCategoryFor != null &&
            existingIndex != -1) {
          _categoriesCache[existingCategoryFor]![existingIndex] = existing;
        }
        _error = _repository.lastErrorMessage ?? 'Unable to update category.';
      }

      _safeNotify();
      return updatedCategory != null;
    } catch (e, stackTrace) {
      if (existing != null &&
          existingCategoryFor != null &&
          existingIndex != -1) {
        _categoriesCache[existingCategoryFor]![existingIndex] = existing;
      }
      _error = ErrorHandler.formatErrorMessage(
        e,
        fallback: 'Unable to update category.',
      );
      logE('Error updating category', error: e, stackTrace: stackTrace);
      _safeNotify();
      return false;
    }
  }

  /// Delete category with optimistic removal & rollback on failure
  Future<bool> deleteCategory(String categoryId) async {
    Category? backup;
    String? backupFor;
    int backupIndex = -1;

    for (final catFor in _categoriesCache.keys) {
      final list = _categoriesCache[catFor]!;
      final idx = list.indexWhere((c) => c.id == categoryId);
      if (idx != -1) {
        backup = list[idx];
        backupFor = catFor;
        backupIndex = idx;
        list.removeAt(idx);
        break;
      }
    }
    _safeNotify();

    try {
      _error = null;
      final success = await _repository.deleteCategory(categoryId);
      if (_isDisposed) return success;

      if (!success) {
        if (backup != null && backupFor != null) {
          final list = _categoriesCache[backupFor]!;
          final insertAt = backupIndex.clamp(0, list.length);
          list.insert(insertAt, backup);
        }
        _error = _repository.lastErrorMessage ?? 'Unable to delete category.';
        _safeNotify();
        return false;
      }

      logI('Deleted category: $categoryId');
      return true;
    } catch (e, stackTrace) {
      if (backup != null && backupFor != null) {
        final list = _categoriesCache[backupFor]!;
        final insertAt = backupIndex.clamp(0, list.length);
        list.insert(insertAt, backup);
      }
      _error = ErrorHandler.formatErrorMessage(
        e,
        fallback: 'Unable to delete category.',
      );
      logE('Error deleting category', error: e, stackTrace: stackTrace);
      _safeNotify();
      return false;
    }
  }

  /// Add sub-type to category
  Future<bool> addSubType(String categoryId, String newSubType) async {
    try {
      _error = null;
      final updatedCategory = await _repository.addSubType(
        categoryId,
        newSubType,
      );
      if (updatedCategory == null) {
        _error = _repository.lastErrorMessage ?? 'Unable to add sub-type.';
        _safeNotify();
        return false;
      }

      for (final categoryFor in _categoriesCache.keys) {
        final index = _categoriesCache[categoryFor]!.indexWhere(
          (c) => c.id == categoryId,
        );
        if (index != -1) {
          _categoriesCache[categoryFor]![index] = updatedCategory;
          break;
        }
      }

      _safeNotify();
      return true;
    } catch (e, stackTrace) {
      _error = ErrorHandler.formatErrorMessage(
        e,
        fallback: 'Unable to add sub-type.',
      );
      logE('Error adding sub-type', error: e, stackTrace: stackTrace);
      _safeNotify();
      return false;
    }
  }

  /// Remove sub-type from category
  Future<bool> removeSubType(String categoryId, String subType) async {
    try {
      _error = null;
      final updatedCategory = await _repository.removeSubType(
        categoryId,
        subType,
      );
      if (updatedCategory == null) {
        _error = _repository.lastErrorMessage ?? 'Unable to remove sub-type.';
        _safeNotify();
        return false;
      }

      for (final categoryFor in _categoriesCache.keys) {
        final index = _categoriesCache[categoryFor]!.indexWhere(
          (c) => c.id == categoryId,
        );
        if (index != -1) {
          _categoriesCache[categoryFor]![index] = updatedCategory;
          break;
        }
      }

      _safeNotify();
      return true;
    } catch (e, stackTrace) {
      _error = ErrorHandler.formatErrorMessage(
        e,
        fallback: 'Unable to remove sub-type.',
      );
      logE('Error removing sub-type', error: e, stackTrace: stackTrace);
      _safeNotify();
      return false;
    }
  }

  /// Search categories
  Future<List<Category>> searchCategories(
    String query, {
    String? categoryFor,
  }) async {
    try {
      return await _repository.searchCategories(
        query,
        categoryFor: categoryFor,
      );
    } catch (e, stackTrace) {
      _error = ErrorHandler.formatErrorMessage(
        e,
        fallback: 'Unable to search categories.',
      );
      logE('Error searching categories', error: e, stackTrace: stackTrace);
      _safeNotify();
      return [];
    }
  }

  /// Refresh categories for a specific type
  Future<void> refreshCategories(String categoryFor) async {
    await loadCategoriesByType(categoryFor, forceRefresh: true);
  }

  /// Clear cache
  void clearCache() {
    _categoriesCache.clear();
    _safeNotify();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _categoriesCache.clear();
    super.dispose();
  }
}
