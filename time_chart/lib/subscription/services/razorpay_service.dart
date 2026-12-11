// ============================================================
// FILE: lib/subscription/services/razorpay_service.dart
// PURPOSE: Low-level Razorpay Flutter SDK wrapper handling
//          initialization, checkout flow, events, and clean disposal.
// ============================================================

import 'dart:async';
import 'package:razorpay_flutter/razorpay_flutter.dart';
import '../../config/env_config.dart';
import '../../widgets/logger.dart';

/// Structured result of a Razorpay checkout attempt
class RazorpayCheckoutResult {
  final bool isSuccess;
  final bool isCancelled;
  final String? paymentId;
  final String? orderId;
  final String? signature;
  final int? errorCode;
  final String? errorMessage;
  final String? walletName;

  const RazorpayCheckoutResult({
    required this.isSuccess,
    this.isCancelled = false,
    this.paymentId,
    this.orderId,
    this.signature,
    this.errorCode,
    this.errorMessage,
    this.walletName,
  });

  factory RazorpayCheckoutResult.success(PaymentSuccessResponse response) {
    return RazorpayCheckoutResult(
      isSuccess: true,
      isCancelled: false,
      paymentId: response.paymentId,
      orderId: response.orderId,
      signature: response.signature,
    );
  }

  factory RazorpayCheckoutResult.error(PaymentFailureResponse response) {
    String msg = response.message ?? 'Payment cancelled or failed';
    final bool isUserCancelled =
        response.code == Razorpay.PAYMENT_CANCELLED ||
        msg.toLowerCase().contains('cancel');

    if (isUserCancelled) {
      if (msg.toLowerCase().contains('timeout')) {
        msg = 'Payment session timed out. No amount was deducted.';
      } else {
        msg = 'Payment was cancelled. No amount was debited from your account.';
      }
    } else if (response.code == Razorpay.NETWORK_ERROR) {
      msg =
          'Network connection lost during checkout. Please check your internet connection and retry.';
    } else if (response.code == Razorpay.INVALID_OPTIONS) {
      msg = 'Payment configuration issue: $msg';
    }

    return RazorpayCheckoutResult(
      isSuccess: false,
      isCancelled: isUserCancelled,
      errorCode: response.code,
      errorMessage: msg,
    );
  }

  factory RazorpayCheckoutResult.externalWallet(
    ExternalWalletResponse response,
  ) {
    return RazorpayCheckoutResult(
      isSuccess: false,
      isCancelled: false,
      walletName: response.walletName,
      errorMessage: 'Redirected to external wallet: ${response.walletName}',
    );
  }
}

class RazorpayService {
  static final RazorpayService _instance = RazorpayService._internal();
  factory RazorpayService() => _instance;
  RazorpayService._internal();

  Razorpay? _razorpay;
  Completer<RazorpayCheckoutResult>? _currentCheckoutCompleter;

  /// Initialize listeners
  void init() {
    if (_razorpay != null) return;
    _razorpay = Razorpay();
    _razorpay!.on(Razorpay.EVENT_PAYMENT_SUCCESS, _handlePaymentSuccess);
    _razorpay!.on(Razorpay.EVENT_PAYMENT_ERROR, _handlePaymentError);
    _razorpay!.on(Razorpay.EVENT_EXTERNAL_WALLET, _handleExternalWallet);
    logI('RazorpayService initialized');
  }

  void _handlePaymentSuccess(PaymentSuccessResponse response) {
    logI(
      'Razorpay Payment Success: paymentId=${response.paymentId}, orderId=${response.orderId}',
    );
    final completer = _currentCheckoutCompleter;
    _currentCheckoutCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete(RazorpayCheckoutResult.success(response));
    }
  }

  void _handlePaymentError(PaymentFailureResponse response) {
    logW(
      'Razorpay Payment Failure: code=${response.code}, message=${response.message}',
    );
    final completer = _currentCheckoutCompleter;
    _currentCheckoutCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete(RazorpayCheckoutResult.error(response));
    }
  }

  void _handleExternalWallet(ExternalWalletResponse response) {
    logI('Razorpay External Wallet: ${response.walletName}');
    final completer = _currentCheckoutCompleter;
    _currentCheckoutCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete(RazorpayCheckoutResult.externalWallet(response));
    }
  }

  /// Launch Razorpay Checkout Modal
  /// Returns a Future with [RazorpayCheckoutResult]
  Future<RazorpayCheckoutResult> openCheckout({
    required int amountInPaise,
    required String planName,
    required String description,
    required String userEmail,
    required String userContact,
    required String orderId,
    Map<String, dynamic>? notes,
  }) async {
    init();

    final key = EnvConfig.razorpayKeyId;
    if (key.isEmpty) {
      logE('Razorpay Key ID is missing from .env');
      return const RazorpayCheckoutResult(
        isSuccess: false,
        errorMessage:
            'Razorpay configuration key missing. Please contact support.',
      );
    }

    if (_currentCheckoutCompleter != null &&
        !_currentCheckoutCompleter!.isCompleted) {
      _currentCheckoutCompleter!.complete(
        const RazorpayCheckoutResult(
          isSuccess: false,
          isCancelled: true,
          errorMessage: 'Previous checkout superseded.',
        ),
      );
    }

    final completer = Completer<RazorpayCheckoutResult>();
    _currentCheckoutCompleter = completer;

    final options = {
      'key': key,
      'amount': amountInPaise,
      'name': 'Time Chart',
      'description': '$planName — $description',
      'order_id': orderId,
      'retry': {
        'enabled': false,
      }, // Prevent Razorpay modal from reusing stale/already-paid order ID
      'prefill': {
        if (userContact.isNotEmpty) 'contact': userContact,
        if (userEmail.isNotEmpty) 'email': userEmail,
      },
      'theme': {
        'color': '#6366F1', // Time Chart Primary Indigo
        'backdrop_color': '#0F172A',
      },
      'modal': {'confirm_close': true},
      ...?notes != null ? {'notes': notes} : null,
    };

    try {
      logI(
        'Opening Razorpay Checkout for $planName, amount=$amountInPaise paise, orderId=$orderId',
      );
      _razorpay!.open(options);
    } catch (e, stack) {
      _currentCheckoutCompleter = null;
      logE('Error opening Razorpay checkout: $e', error: e, stackTrace: stack);
      return RazorpayCheckoutResult(
        isSuccess: false,
        errorMessage: 'Could not open payment sheet: $e',
      );
    }

    return completer.future;
  }

  /// Clean up listeners when done
  void dispose() {
    if (_currentCheckoutCompleter != null &&
        !_currentCheckoutCompleter!.isCompleted) {
      _currentCheckoutCompleter!.complete(
        const RazorpayCheckoutResult(
          isSuccess: false,
          isCancelled: true,
          errorMessage: 'Payment service disposed.',
        ),
      );
    }
    _currentCheckoutCompleter = null;
    _razorpay?.clear();
    _razorpay = null;
    logI('RazorpayService disposed');
  }
}
