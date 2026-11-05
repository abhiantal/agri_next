import 'package:flutter/foundation.dart';
import '../../widgets/logger.dart';
import '../../widgets/error_handler.dart';

/// BaseProvider provides common reactive state management for all providers.
/// It handles loading states, error handling, and structured async execution.
abstract class BaseProvider extends ChangeNotifier {
  bool _isLoading = false;
  String? _error;
  bool _isDisposed = false;

  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get hasError => _error != null;
  final bool debugLog = !kReleaseMode;

  void setLoading(bool loading) {
    if (_isDisposed) return;
    _isLoading = loading;
    _safeNotifyListeners();
  }

  void setError(String? error) {
    if (_isDisposed) return;
    _error = error;
    _safeNotifyListeners();
  }

  void clearError() {
    if (_isDisposed) return;
    _error = null;
    _safeNotifyListeners();
  }

  void reset() {
    if (_isDisposed) return;
    _isLoading = false;
    _error = null;
    _safeNotifyListeners();
  }

  void _safeNotifyListeners() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  Future<T?> executeWithLoading<T>(
    Future<T> Function() action, {
    String? errorMessage,
    void Function(T result)? onSuccess,
    void Function(Object error)? onError,
    bool showSuccessSnackbar = false,
    String? successMessage,
    bool showErrorSnackbar = true,
  }) async {
    try {
      setLoading(true);
      clearError();

      final T result = await action();

      setLoading(false);

      if (onSuccess != null) {
        onSuccess(result);
      }

      if (showSuccessSnackbar && successMessage != null) {
        ErrorHandler.showSuccessSnackbar(successMessage);
      }

      return result;
    } catch (e, stackTrace) {
      setLoading(false);
      final errorMsg = errorMessage ?? ErrorHandler.formatErrorMessage(e);
      setError(errorMsg);

      if (debugLog) {
        logE('Provider error: $e', error: e, stackTrace: stackTrace);
      }

      if (onError != null) {
        onError(e);
      }

      if (showErrorSnackbar) {
        ErrorHandler.showErrorSnackbar(errorMsg);
      }

      return null;
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
