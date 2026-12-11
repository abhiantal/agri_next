import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/feedback_service.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/futuristic_loading_indicator.dart';
import '../providers/settings_provider.dart';

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _feedbackService = FeedbackService();
  final _descriptionController = TextEditingController();

  String _category = 'General Feedback';
  final List<String> _categories = [
    'Bug Report',
    'Feature Request',
    'General Feedback',
  ];

  int _rating = 5;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _submitFeedback() async {
    if (_descriptionController.text.trim().isEmpty) {
      AppSnackbar.error(
        'Error',
        description: 'Please provide some description.',
      );
      return;
    }

    final provider = Provider.of<SettingsProvider>(context, listen: false);
    final userId = provider.settings?.userId;

    if (userId == null || userId.isEmpty) {
      AppSnackbar.error(
        'Error',
        description: 'You must be logged in to send feedback.',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final success = await _feedbackService.submitFeedback(
      userId: userId,
      category: _category,
      rating: _rating,
      description: _descriptionController.text.trim(),
    );

    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
    });

    if (success) {
      AppSnackbar.success(
        'Feedback Sent',
        description: 'Thank you for your feedback!',
      );
      if (Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }
    } else {
      AppSnackbar.error(
        'Submission Failed',
        description: 'Could not send feedback. Please try again later.',
      );
    }
  }

  Widget _buildStarRating() {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(5, (index) {
          return IconButton(
            onPressed: () {
              setState(() {
                _rating = index + 1;
              });
            },
            icon: Icon(
              index < _rating ? Icons.star : Icons.star_border,
              color: Colors.amber,
              size: 40,
            ),
          );
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      top: false,
      child: Scaffold(
        appBar: AppBar(title: const Text('App Feedback'), centerTitle: true),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'We would love to hear your thoughts, issues, or ideas for improving the app.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),

              Text(
                'Rate your experience',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              _buildStarRating(),
              const SizedBox(height: 32),

              DropdownButtonFormField<String>(
                initialValue: _category,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'Feedback Type',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                items: _categories.map((cat) {
                  return DropdownMenuItem(
                    value: cat,
                    child: Text(cat, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _category = val;
                    });
                  }
                },
              ),
              const SizedBox(height: 24),

              TextFormField(
                controller: _descriptionController,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: 'Tell us more...',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 40),

              ElevatedButton(
                onPressed: _isSubmitting ? null : _submitFeedback,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: FuturisticLoadingIndicator(
                          strokeWidth: 2,
                          radius: 9,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Submit Feedback',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
