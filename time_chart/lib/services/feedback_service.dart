import 'package:supabase_flutter/supabase_flutter.dart';
import '../widgets/logger.dart';

class FeedbackService {
  SupabaseClient get _supabase => Supabase.instance.client;

  /// Submit feedback directly to Supabase
  Future<bool> submitFeedback({
    required String userId,
    required String category,
    required int rating,
    required String description,
  }) async {
    try {
      await _supabase.from('app_feedback').insert({
        'user_id': userId,
        'category': category,
        'rating': rating,
        'description': description,
      });
      logI('✅ Feedback submitted successfully for user $userId');
      return true;
    } catch (e, stackTrace) {
      logE('❌ Failed to submit feedback', error: e, stackTrace: stackTrace);
      return false;
    }
  }
}
