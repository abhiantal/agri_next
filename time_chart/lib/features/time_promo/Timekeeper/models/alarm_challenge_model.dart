import 'dart:math';

/// Representation of a math problem challenge
class MathChallengeProblem {
  final String question;
  final int correctAnswer;

  const MathChallengeProblem({
    required this.question,
    required this.correctAnswer,
  });

  /// Generate a random problem based on difficulty ('easy', 'medium', 'hard')
  factory MathChallengeProblem.generate(String difficulty) {
    final random = Random();
    int a, b;
    bool isAddition = random.nextBool();

    switch (difficulty) {
      case 'medium':
        a = random.nextInt(40) + 10;
        b = random.nextInt(30) + 5;
        if (isAddition) {
          return MathChallengeProblem(
            question: '$a + $b = ?',
            correctAnswer: a + b,
          );
        } else {
          final maxVal = max(a, b);
          final minVal = min(a, b);
          return MathChallengeProblem(
            question: '$maxVal - $minVal = ?',
            correctAnswer: maxVal - minVal,
          );
        }

      case 'hard':
        final op = random.nextInt(3);
        if (op == 0) {
          // Double digit addition
          a = random.nextInt(80) + 20;
          b = random.nextInt(70) + 15;
          return MathChallengeProblem(
            question: '$a + $b = ?',
            correctAnswer: a + b,
          );
        } else if (op == 1) {
          // Double digit subtraction
          a = random.nextInt(90) + 30;
          b = random.nextInt(a - 10) + 5;
          return MathChallengeProblem(
            question: '$a - $b = ?',
            correctAnswer: a - b,
          );
        } else {
          // Single digit multiplication
          a = random.nextInt(10) + 3;
          b = random.nextInt(9) + 2;
          return MathChallengeProblem(
            question: '$a × $b = ?',
            correctAnswer: a * b,
          );
        }

      case 'easy':
      default:
        a = random.nextInt(15) + 2;
        b = random.nextInt(15) + 1;
        return MathChallengeProblem(
          question: '$a + $b = ?',
          correctAnswer: a + b,
        );
    }
  }
}

/// Target threshold for shake challenge
class ShakeChallengeConfig {
  final int targetShakes;

  const ShakeChallengeConfig({required this.targetShakes});

  factory ShakeChallengeConfig.fromDifficulty(String difficulty) {
    switch (difficulty) {
      case 'hard':
        return const ShakeChallengeConfig(targetShakes: 35);
      case 'medium':
        return const ShakeChallengeConfig(targetShakes: 20);
      case 'easy':
      default:
        return const ShakeChallengeConfig(targetShakes: 12);
    }
  }
}
