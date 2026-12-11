// ============================================================
// FILE: lib/subscription/services/subscription_service.dart
// PURPOSE: Complete production-ready subscription and payment manager.
//          Handles server order generation, Razorpay checkout,
//          cryptographic signature verification, entitlement provisioning,
//          and local profile synchronization.
// ============================================================

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/env_config.dart';
import '../../user_profile/create_edit_profile/profile_provider.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/logger.dart';
import '../models/subscription_models.dart';
import 'razorpay_service.dart';

/// Result returned from a purchase operation
class SubscriptionPurchaseResult {
  final bool isSuccess;
  final bool isCancelled;
  final String? errorMessage;
  final String? planId;
  final String? paymentId;
  final String? orderId;

  const SubscriptionPurchaseResult({
    required this.isSuccess,
    this.isCancelled = false,
    this.errorMessage,
    this.planId,
    this.paymentId,
    this.orderId,
  });

  factory SubscriptionPurchaseResult.success({
    required String planId,
    required String paymentId,
    required String orderId,
  }) => SubscriptionPurchaseResult(
    isSuccess: true,
    isCancelled: false,
    planId: planId,
    paymentId: paymentId,
    orderId: orderId,
  );

  factory SubscriptionPurchaseResult.cancelled([
    String message =
        'Payment was cancelled. No amount was debited from your account.',
  ]) => SubscriptionPurchaseResult(
    isSuccess: false,
    isCancelled: true,
    errorMessage: message,
  );

  factory SubscriptionPurchaseResult.failure(String message) =>
      SubscriptionPurchaseResult(
        isSuccess: false,
        isCancelled: false,
        errorMessage: message,
      );
}

class SubscriptionService {
  static final SubscriptionService _instance = SubscriptionService._internal();
  factory SubscriptionService() => _instance;
  SubscriptionService._internal();

  final RazorpayService _razorpayService = RazorpayService();

  /// Purchase a regular plan (Pro, Ultimate, Creator VIP, Study Squad) or Sachet Pass
  Future<SubscriptionPurchaseResult> purchasePlan({
    required BuildContext context,
    required PlanCardData plan,
    BillingCycle billingCycle = BillingCycle.monthly,
  }) async {
    if (plan.id == 'free') {
      return SubscriptionPurchaseResult.failure(
        'Free plan does not require payment.',
      );
    }

    if (plan.isPass) {
      final passType = (plan.id == 'pass_24h' || plan.id == 'crunch_pass')
          ? SachetPassType.crunch24h
          : SachetPassType.sprint7d;
      return purchaseSachetPass(context: context, passType: passType);
    }

    final priceINR = plan.priceInINR(billingCycle);
    final priceInPaise = plan.priceInPaise(billingCycle);

    return _processCheckout(
      context: context,
      planId: plan.id,
      planTitle: plan.title,
      priceINR: priceINR,
      priceInPaise: priceInPaise,
      billingCycle: billingCycle.code,
      targetTier: _resolveTierForPlan(plan.id),
      duration: _resolveDurationForPlan(plan, billingCycle),
      badgeType: _resolveBadgeForPlan(plan.id),
    );
  }

  /// Check if user has already used a first-time sachet pass or paid subscription (excludes ₹0 rewards)
  Future<bool> hasUsedFirstTimePass(String userId) async {
    if (userId.trim().isEmpty) return false;
    try {
      final res = await Supabase.instance.client
          .from('payment_transactions')
          .select('id')
          .eq('user_id', userId)
          .eq('status', 'success')
          .inFilter('plan_type', ['pass', 'subscription'])
          .gt('amount_inr', 0)
          .limit(1);
      final used = (res as List).isNotEmpty;
      if (used) {
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('has_used_starter_passes_$userId', true);
        } catch (_) {}
      }
      return used;
    } catch (_) {
      try {
        final prefs = await SharedPreferences.getInstance();
        return prefs.getBool('has_used_starter_passes_$userId') ?? false;
      } catch (_) {
        return false;
      }
    }
  }

  /// Purchase a Sachet Pass (24-Hour Crunch or 7-Day Sprint)
  /// Strictly available for first-time trial users only
  Future<SubscriptionPurchaseResult> purchaseSachetPass({
    required BuildContext context,
    required SachetPassType passType,
  }) async {
    final currentUserId = Supabase.instance.client.auth.currentUser?.id;
    if (currentUserId != null) {
      final alreadyUsed = await hasUsedFirstTimePass(currentUserId);
      if (alreadyUsed) {
        AppSnackbar.warning(
          'Trial Offer Notice',
          description:
              'The ₹9 Crunch Pass and ₹19 Sprint Pass are one-time trial offers. Please choose a monthly or annual plan.',
        );
        return SubscriptionPurchaseResult.failure(
          'The ₹9 Crunch Pass and ₹19 Sprint Pass are one-time trial offers. Please choose a monthly or annual plan.',
        );
      }
    }

    if (!context.mounted) {
      return SubscriptionPurchaseResult.failure('Navigation cancelled');
    }

    final priceINR = passType.priceINR;
    final priceInPaise = priceINR * 100;

    return _processCheckout(
      context: context,
      planId: passType.id,
      planTitle: passType.displayName,
      priceINR: priceINR,
      priceInPaise: priceInPaise,
      billingCycle: 'one_time',
      targetTier: SubscriptionTier.pro,
      duration: passType.duration,
      badgeType: 'bronze',
    );
  }

  /// Purchase an Advertisement / Sponsored Boost Package
  Future<SubscriptionPurchaseResult> purchaseBoostPackage({
    required BuildContext context,
    required BoostPackage boost,
  }) async {
    final priceINR = boost.priceINR;
    final priceInPaise = priceINR * 100;

    return _processCheckout(
      context: context,
      planId: boost.id,
      planTitle: boost.title,
      priceINR: priceINR,
      priceInPaise: priceInPaise,
      billingCycle: 'one_time',
      targetTier: null, // Boosts do not change user subscription tier
      duration: boost.duration,
      badgeType: null,
    );
  }

  // ============================================================
  // INTERNAL CHECKOUT PIPELINE
  // ============================================================

  Future<SubscriptionPurchaseResult> _processCheckout({
    required BuildContext context,
    required String planId,
    required String planTitle,
    required int priceINR,
    required int priceInPaise,
    required String billingCycle,
    required SubscriptionTier? targetTier,
    required Duration duration,
    required String? badgeType,
  }) async {
    final profileProvider = context.read<ProfileProvider>();
    final profile = profileProvider.currentProfile ?? profileProvider.myProfile;
    final userId =
        profile?.userId ?? Supabase.instance.client.auth.currentUser?.id ?? '';

    if (userId.isEmpty) {
      AppSnackbar.error('Please sign in to subscribe');
      return SubscriptionPurchaseResult.failure('User not authenticated');
    }

    final authUser = Supabase.instance.client.auth.currentUser;
    final userEmail = profile?.email ?? authUser?.email ?? '';

    final prefs = await SharedPreferences.getInstance();
    String userContact = prefs.getString('user_checkout_phone') ?? '';
    if (userContact.isEmpty &&
        authUser?.phone != null &&
        authUser!.phone!.isNotEmpty) {
      userContact = authUser.phone!;
    }
    if (userContact.isEmpty &&
        profile?.address != null &&
        RegExp(r'^[0-9+]{10,15}$').hasMatch(profile!.address!.trim())) {
      userContact = profile.address!.trim();
    }

    // Step 1: Create Order
    logI('Step 1: Creating order for plan=$planId, amount=₹$priceINR');
    final orderId = await _createOrder(
      amountInPaise: priceInPaise,
      userId: userId,
      planId: planId,
      billingCycle: billingCycle,
    );

    if (orderId == null || orderId.isEmpty) {
      AppSnackbar.error(
        'Order Creation Failed',
        description: 'Could not connect to payment gateway. Please try again.',
      );
      return SubscriptionPurchaseResult.failure('Failed to create order');
    }

    // Step 2: Open Razorpay Checkout Sheet
    logI('Step 2: Opening Razorpay Checkout for orderId=$orderId');
    final result = await _razorpayService.openCheckout(
      amountInPaise: priceInPaise,
      planName: planTitle,
      description: '₹$priceINR ($billingCycle)',
      userEmail: userEmail,
      userContact: userContact,
      orderId: orderId,
      notes: {
        'user_id': userId,
        'plan_id': planId,
        'billing_cycle': billingCycle,
      },
    );

    if (!result.isSuccess) {
      final msg = result.errorMessage ?? 'Payment cancelled';
      logW(
        'Payment not completed: $msg (isCancelled=${result.isCancelled}, code=${result.errorCode})',
      );

      if (result.isCancelled) {
        AppSnackbar.info(
          title: 'Payment Cancelled',
          message: msg.isNotEmpty
              ? msg
              : 'You cancelled the transaction. No amount was debited from your account.',
        );
        return SubscriptionPurchaseResult.cancelled(msg);
      } else if (msg.toLowerCase().contains('network')) {
        AppSnackbar.error(
          'Network Connection Lost',
          description:
              'Internet was interrupted during checkout. Please check your connection and try again.',
        );
        return SubscriptionPurchaseResult.failure(msg);
      } else {
        AppSnackbar.error(
          'Payment Failed',
          description: msg.isNotEmpty
              ? msg
              : 'The payment could not be processed. No amount was debited from your account.',
        );
        return SubscriptionPurchaseResult.failure(msg);
      }
    }

    // Step 3: Verify Payment Signature (Fool-Proof Cryptographic Verification)
    logI('Step 3: Verifying Razorpay payment signature...');
    final isVerified = await _verifyPayment(
      orderId: result.orderId ?? orderId,
      paymentId: result.paymentId ?? '',
      signature: result.signature ?? '',
      userId: userId,
    );

    if (!isVerified) {
      logE(
        'Signature verification failed! Potential payment tampering detected.',
      );
      AppSnackbar.error(
        'Verification Failed',
        description:
            'Payment verification could not be validated. If your account was debited, contact support.',
      );
      return SubscriptionPurchaseResult.failure(
        'Signature verification failed',
      );
    }

    // Step 4: Synchronize server state & verify entitlements
    logI('Synchronizing state and verifying server entitlements...');

    // Step 5: Confirm Entitlements with Supabase Server
    if (targetTier != null) {
      logI(
        'Step 5: Verifying server entitlement for tier=${targetTier.dbValue}',
      );
      final isProvisioned = await _provisionSubscription(
        profileProvider: profileProvider,
        userId: userId,
        targetTier: targetTier,
      );

      if (!isProvisioned) {
        logE(
          'Server profile was not updated to ${targetTier.dbValue} in database!',
        );
        AppSnackbar.warning(
          'Activation Pending',
          description:
              'Payment was submitted, but account tier is not yet confirmed by server. Please pull to refresh your profile.',
        );
        return SubscriptionPurchaseResult.failure(
          'Subscription activation pending server confirmation',
        );
      }
    }

    AppSnackbar.success(
      'Payment Successful! 🎉',
      description:
          'Unlocked $planTitle successfully. Enjoy your premium benefits!',
    );

    return SubscriptionPurchaseResult.success(
      planId: planId,
      paymentId: result.paymentId ?? '',
      orderId: result.orderId ?? orderId,
    );
  }

  // ============================================================
  // ORDER CREATION (EXCLUSIVE BACKEND EDGE FUNCTION)
  // ============================================================

  Future<String?> _createOrder({
    required int amountInPaise,
    required String userId,
    required String planId,
    required String billingCycle,
  }) async {
    // 1. Delegate exclusively to Supabase Edge Function (requires authenticated user JWT)
    final supabaseUrl = EnvConfig.supabaseUrl;
    final anonKey = EnvConfig.supabaseAnonKey;
    final session = Supabase.instance.client.auth.currentSession;
    final accessToken = session?.accessToken ?? '';

    if (accessToken.isEmpty) {
      logE(
        'Cannot create payment order without an authenticated user session.',
      );
      return null;
    }

    if (supabaseUrl.isNotEmpty && anonKey.isNotEmpty) {
      try {
        final uri = Uri.parse(
          '$supabaseUrl/functions/v1/create-razorpay-order',
        );
        final response = await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'apikey': anonKey,
                'Authorization': 'Bearer $accessToken',
              },
              body: jsonEncode({
                'amount': amountInPaise,
                'currency': 'INR',
                'user_id': userId,
                'plan_id': planId,
                'billing_cycle': billingCycle,
              }),
            )
            .timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final orderId = data['order_id'] ?? data['id'];
          if (orderId != null) {
            logI('Order created via Supabase Edge Function: $orderId');
            return orderId as String;
          }
        } else {
          logE(
            'create-razorpay-order error (${response.statusCode}): ${response.body}',
          );
        }
      } catch (e) {
        logE('Edge function order creation failed: $e');
      }
    }

    logE('Production order creation failed: Gateway service unreachable.');
    return null;
  }

  // ============================================================
  // SIGNATURE VERIFICATION (EXCLUSIVE BACKEND EDGE FUNCTION)
  // ============================================================

  Future<bool> _verifyPayment({
    required String orderId,
    required String paymentId,
    required String signature,
    required String userId,
  }) async {
    // 1. Verify exclusively via Supabase Edge Function (requires authenticated user JWT)
    final supabaseUrl = EnvConfig.supabaseUrl;
    final anonKey = EnvConfig.supabaseAnonKey;
    final session = Supabase.instance.client.auth.currentSession;
    final accessToken = session?.accessToken ?? '';

    if (accessToken.isEmpty) {
      logE('Cannot verify payment without an authenticated user session.');
      return false;
    }

    if (supabaseUrl.isNotEmpty && anonKey.isNotEmpty) {
      try {
        final uri = Uri.parse(
          '$supabaseUrl/functions/v1/verify-razorpay-payment',
        );
        final response = await http
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'apikey': anonKey,
                'Authorization': 'Bearer $accessToken',
              },
              body: jsonEncode({
                'razorpay_order_id': orderId,
                'razorpay_payment_id': paymentId,
                'razorpay_signature': signature,
                'user_id': userId,
              }),
            )
            .timeout(const Duration(seconds: 15));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data['verified'] == true) {
            logI('Signature successfully verified by Supabase Edge Function');
            return true;
          } else {
            logE('Edge Function rejected signature: ${response.body}');
            return false;
          }
        } else {
          logE(
            'verify-razorpay-payment error (${response.statusCode}): ${response.body}',
          );
        }
      } catch (e) {
        logE('Edge function signature verification error: $e');
      }
    }

    // Strict security rule: Any unverified payment MUST be rejected
    logE('Payment verification failed: signature could not be verified.');
    return false;
  }

  // ============================================================
  // DATABASE ENTITLEMENT PROVISIONING
  // ============================================================

  Future<bool> _provisionSubscription({
    required ProfileProvider profileProvider,
    required String userId,
    required SubscriptionTier targetTier,
  }) async {
    // Retry up to 3 times to allow database write propagation
    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        if (attempt > 0) {
          await Future.delayed(const Duration(milliseconds: 600));
        }
        await profileProvider.loadMyProfile(forceRefresh: true, silent: false);
        final currentTier = profileProvider.subscriptionTier
            .toLowerCase()
            .trim();
        final expectedTier = targetTier.dbValue.toLowerCase().trim();
        logI(
          'Entitlement check (attempt ${attempt + 1}): currentTier=$currentTier, expectedTier=$expectedTier',
        );

        final isMatch =
            currentTier == expectedTier ||
            (expectedTier == 'pro' &&
                (currentTier == 'pro' ||
                    currentTier == 'ultimate' ||
                    currentTier == 'creator_vip')) ||
            (expectedTier == 'ultimate' &&
                (currentTier == 'ultimate' || currentTier == 'creator_vip'));

        if (isMatch) {
          // Mark starter passes as used per-user once confirmed
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('has_used_starter_passes_$userId', true);
          } catch (_) {}
          return true;
        }
      } catch (e) {
        logW(
          'Error refreshing profile after payment (attempt ${attempt + 1}): $e',
        );
      }
    }
    return false;
  }

  // ============================================================
  // TIER & DURATION RESOLVERS
  // ============================================================

  SubscriptionTier _resolveTierForPlan(String planId) {
    switch (planId.toLowerCase().trim()) {
      case 'pro':
      case 'pro_achiever':
      case 'pass_24h':
      case 'crunch_pass':
      case 'pass_7d':
      case 'sprint_pass':
        return SubscriptionTier.pro;
      case 'ultimate':
      case 'ultimate_elite':
      case 'study_squad':
      case 'squad':
        return SubscriptionTier.ultimate;
      case 'creator_vip':
      case 'vip':
        return SubscriptionTier.creatorVip;
      default:
        return SubscriptionTier.free;
    }
  }

  Duration _resolveDurationForPlan(PlanCardData plan, BillingCycle cycle) {
    if (plan.isPass && plan.passDuration != null) {
      return plan.passDuration!;
    }
    if (cycle == BillingCycle.annual) {
      return const Duration(days: 365);
    }
    return const Duration(days: 30);
  }

  String? _resolveBadgeForPlan(String planId) {
    switch (planId.toLowerCase().trim()) {
      case 'pro':
      case 'pro_achiever':
      case 'pass_24h':
      case 'crunch_pass':
      case 'pass_7d':
      case 'sprint_pass':
        return 'bronze';
      case 'ultimate':
      case 'ultimate_elite':
      case 'study_squad':
      case 'squad':
        return 'gold_crown';
      case 'creator_vip':
      case 'vip':
        return 'verified_check';
      default:
        return null;
    }
  }
}
