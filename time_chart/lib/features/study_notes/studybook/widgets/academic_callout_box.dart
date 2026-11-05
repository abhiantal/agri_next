// ============================================================
// FILE: lib/features/studybook/widgets/academic_callout_box.dart
// PURPOSE: Formatted visual callout card for Clinical pearls, LaTeX formulas, Legal sections & Mnemonics
// MODULE: StudyBook Academic Learning System
// ============================================================

import 'package:flutter/material.dart';

enum CalloutType {
  clinical,
  formula,
  legal,
  mnemonic,
  keyFact;

  IconData get icon {
    switch (this) {
      case CalloutType.clinical:
        return Icons.local_hospital_rounded;
      case CalloutType.formula:
        return Icons.functions_rounded;
      case CalloutType.legal:
        return Icons.gavel_rounded;
      case CalloutType.mnemonic:
        return Icons.lightbulb_rounded;
      case CalloutType.keyFact:
        return Icons.star_rounded;
    }
  }

  Color get color {
    switch (this) {
      case CalloutType.clinical:
        return const Color(0xFFEF4444); // Red / Medical
      case CalloutType.formula:
        return const Color(0xFF3B82F6); // Blue / Math
      case CalloutType.legal:
        return const Color(0xFF8B5CF6); // Purple / Law
      case CalloutType.mnemonic:
        return const Color(0xFFF59E0B); // Amber / Lightbulb
      case CalloutType.keyFact:
        return const Color(0xFF10B981); // Emerald / High-Yield
    }
  }

  String get defaultTitle {
    switch (this) {
      case CalloutType.clinical:
        return 'Clinical Findings & Drug of Choice';
      case CalloutType.formula:
        return 'Formula & Variable Definitions';
      case CalloutType.legal:
        return 'Statute Section & Legal Ratio';
      case CalloutType.mnemonic:
        return 'High-Yield Memory Mnemonic';
      case CalloutType.keyFact:
        return 'Must-Know Key Fact';
    }
  }
}

class AcademicCalloutBox extends StatelessWidget {
  final CalloutType type;
  final String? customTitle;
  final String content;
  final Widget? trailing;

  const AcademicCalloutBox({
    super.key,
    required this.type,
    this.customTitle,
    required this.content,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = type.color;
    final title = customTitle ?? type.defaultTitle;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: Icon(type.icon, color: color, size: 16),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 8),
          Text(
            content,
            style: TextStyle(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.9)
                  : const Color(0xFF1E293B),
              fontSize: 13,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
