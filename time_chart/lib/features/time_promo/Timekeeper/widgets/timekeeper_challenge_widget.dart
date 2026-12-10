import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/alarm_challenge_model.dart';

/// Math Puzzle Challenge Widget for Ringing Alarm Dismissal
class TimekeeperMathChallengeWidget extends StatefulWidget {
  final String difficulty;
  final VoidCallback onSolved;

  const TimekeeperMathChallengeWidget({
    super.key,
    required this.difficulty,
    required this.onSolved,
  });

  @override
  State<TimekeeperMathChallengeWidget> createState() =>
      _TimekeeperMathChallengeWidgetState();
}

class _TimekeeperMathChallengeWidgetState
    extends State<TimekeeperMathChallengeWidget> {
  late MathChallengeProblem _problem;
  String _input = '';
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _problem = MathChallengeProblem.generate(widget.difficulty);
  }

  void _onKeyPress(String key) {
    HapticFeedback.selectionClick();
    setState(() {
      _isError = false;
      if (_input.length < 5) {
        _input += key;
      }
    });
  }

  void _onDelete() {
    HapticFeedback.selectionClick();
    setState(() {
      _isError = false;
      if (_input.isNotEmpty) {
        _input = _input.substring(0, _input.length - 1);
      }
    });
  }

  void _onSubmit() {
    final parsed = int.tryParse(_input);
    if (parsed == _problem.correctAnswer) {
      HapticFeedback.heavyImpact();
      widget.onSolved();
    } else {
      HapticFeedback.vibrate();
      setState(() {
        _isError = true;
        _input = '';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _isError
              ? colorScheme.error
              : colorScheme.primary.withValues(alpha: 0.4),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.psychology_rounded,
                color: colorScheme.primary,
                size: 24,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Solve to Wake Up!',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Problem display
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _problem.question,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  color: colorScheme.onSurface,
                  letterSpacing: 2,
                ),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Answer input preview
          Container(
            height: 48,
            alignment: Alignment.center,
            child: Text(
              _isError
                  ? 'Wrong answer, try again!'
                  : (_input.isEmpty ? 'Your answer...' : _input),
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: _isError
                    ? colorScheme.error
                    : (_input.isEmpty
                          ? colorScheme.onSurfaceVariant.withValues(alpha: 0.5)
                          : colorScheme.primary),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Numeric Keypad
          Column(
            children: [
              _buildKeypadRow(['1', '2', '3'], colorScheme),
              const SizedBox(height: 8),
              _buildKeypadRow(['4', '5', '6'], colorScheme),
              const SizedBox(height: 8),
              _buildKeypadRow(['7', '8', '9'], colorScheme),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: _buildButton(
                      child: const Icon(Icons.backspace_outlined, size: 20),
                      onTap: _onDelete,
                      colorScheme: colorScheme,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: _buildButton(
                      child: const Text(
                        '0',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      onTap: () => _onKeyPress('0'),
                      colorScheme: colorScheme,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: _buildButton(
                      child: Icon(
                        Icons.check_rounded,
                        color: colorScheme.onPrimary,
                        size: 24,
                      ),
                      onTap: _onSubmit,
                      colorScheme: colorScheme,
                      isAction: true,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKeypadRow(List<String> keys, ColorScheme colorScheme) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: keys.map((k) {
        return Flexible(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: _buildButton(
              child: Text(
                k,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onTap: () => _onKeyPress(k),
              colorScheme: colorScheme,
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildButton({
    required Widget child,
    required VoidCallback onTap,
    required ColorScheme colorScheme,
    bool isAction = false,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 72),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          height: 52,
          decoration: BoxDecoration(
            color: isAction
                ? colorScheme.primary
                : colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: child,
        ),
      ),
    );
  }
}

/// Shake Challenge Widget for Ringing Alarm Dismissal
class TimekeeperShakeChallengeWidget extends StatefulWidget {
  final String difficulty;
  final VoidCallback onSolved;

  const TimekeeperShakeChallengeWidget({
    super.key,
    required this.difficulty,
    required this.onSolved,
  });

  @override
  State<TimekeeperShakeChallengeWidget> createState() =>
      _TimekeeperShakeChallengeWidgetState();
}

class _TimekeeperShakeChallengeWidgetState
    extends State<TimekeeperShakeChallengeWidget> {
  static const EventChannel _shakeChannel = EventChannel(
    'com.timechart.app/shake_sensor',
  );

  late int _targetShakes;
  int _currentShakes = 0;
  bool _isSolved = false;
  StreamSubscription<dynamic>? _shakeSub;

  @override
  void initState() {
    super.initState();
    _targetShakes = ShakeChallengeConfig.fromDifficulty(
      widget.difficulty,
    ).targetShakes;
    _startAccelerometerListener();
  }

  void _startAccelerometerListener() {
    try {
      _shakeSub = _shakeChannel.receiveBroadcastStream().listen(
        (_) {
          if (mounted && !_isSolved) {
            _registerShake();
          }
        },
        onError: (_) {},
        cancelOnError: false,
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _shakeSub?.cancel();
    super.dispose();
  }

  void _registerShake() {
    if (_isSolved) return;
    HapticFeedback.lightImpact();
    setState(() {
      _currentShakes++;
    });

    if (_currentShakes >= _targetShakes) {
      _isSolved = true;
      _shakeSub?.cancel();
      HapticFeedback.heavyImpact();
      widget.onSolved();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final progress = (_currentShakes / _targetShakes).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: colorScheme.primary.withValues(alpha: 0.4),
          width: 2,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.vibration_rounded, color: colorScheme.primary, size: 40),
          const SizedBox(height: 12),
          Text(
            'Shake Device to Stop Alarm!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 18,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$_currentShakes / $_targetShakes shakes',
            style: TextStyle(
              fontSize: 16,
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),

          LinearProgressIndicator(
            value: progress,
            minHeight: 12,
            borderRadius: BorderRadius.circular(8),
            backgroundColor: colorScheme.surfaceContainerHighest,
            color: colorScheme.primary,
          ),

          const SizedBox(height: 24),

          ElevatedButton.icon(
            onPressed: _registerShake,
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            icon: const Icon(Icons.waves_rounded),
            label: const Text(
              'Shake / Tap Phone',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }
}
