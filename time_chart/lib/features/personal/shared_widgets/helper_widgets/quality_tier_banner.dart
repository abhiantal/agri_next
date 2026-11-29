// FILE: lib/features/personal/shared_widgets/quality_tier_banner.dart
import 'package:flutter/material.dart';

class QualityTierBanner extends StatelessWidget {
  final String quality;
  const QualityTierBanner({super.key, required this.quality});

  static _QMeta _meta(String q) {
    switch (q) {
      case 'exceptional':
        return _QMeta(
          'EXCEPTIONAL',
          String.fromCharCode(0x26A1),
          Icons.bolt_rounded,
          const Color(0xFFFFD700),
          'Outstanding performance! Top-tier submission.',
        );
      case 'excellent':
      case 'strong':
        return _QMeta(
          q == 'strong' ? 'STRONG' : 'EXCELLENT',
          'x',
          Icons.auto_awesome_rounded,
          const Color(0xFF00C897),
          'Excellent work. Meets all quality benchmarks.',
        );
      case 'good':
        return _QMeta(
          'GOOD',
          '+1',
          Icons.thumb_up_rounded,
          const Color(0xFF4E9FFF),
          'Good quality submission. Keep it up!',
        );
      case 'fair':
        return _QMeta(
          'FAIR',
          '~',
          Icons.remove_circle_outline_rounded,
          const Color(0xFFFFB347),
          'Fair quality - room for improvement.',
        );
      case 'poor':
        return _QMeta(
          'POOR',
          'v',
          Icons.arrow_downward_rounded,
          const Color(0xFFFF7043),
          'Poor quality. Try to add more detail next time.',
        );
      case 'insufficient':
        return _QMeta(
          'INSUFFICIENT',
          'x',
          Icons.cancel_rounded,
          const Color(0xFFFF4E6A),
          'Submission did not meet minimum requirements.',
        );
      case 'verified:pass':
        return _QMeta(
          'AI VERIFIED',
          'ok',
          Icons.verified_rounded,
          const Color(0xFF00E5FF),
          'AI verification passed. Authenticity confirmed.',
        );
      case 'verified:fail':
        return _QMeta(
          'VERIFICATION FAILED',
          'no',
          Icons.gpp_bad_rounded,
          const Color(0xFFFF4E6A),
          'AI verification failed. Submission flagged.',
        );
      default:
        return _QMeta(
          q.toUpperCase(),
          '-',
          Icons.help_outline_rounded,
          Colors.grey,
          '',
        );
    }
  }

  static String tierLabel(String q) {
    const map = {
      'exceptional': 'T6',
      'excellent': 'T5',
      'strong': 'T5',
      'good': 'T4',
      'fair': 'T3',
      'poor': 'T2',
      'insufficient': 'T1',
      'verified:pass': 'AI+',
      'verified:fail': 'AI-',
    };
    return map[q] ?? '-';
  }

  static Color tierColor(String q) => _meta(q).color;

  @override
  Widget build(BuildContext context) {
    final m = _meta(quality);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            m.color.withValues(alpha: 0.15),
            m.color.withValues(alpha: 0.04),
          ],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: m.color.withValues(alpha: 0.45), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: m.color.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: m.color.withValues(alpha: 0.18),
              shape: BoxShape.circle,
              border: Border.all(
                color: m.color.withValues(alpha: 0.55),
                width: 2,
              ),
            ),
            child: Center(child: Icon(m.icon, color: m.color, size: 20)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SUBMISSION QUALITY',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: m.color.withValues(alpha: 0.72),
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  m.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: m.color,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.2,
                  ),
                ),
                if (m.subtitle.isNotEmpty)
                  Text(
                    m.subtitle,
                    style: TextStyle(
                      color: Colors.grey.withValues(alpha: 0.78),
                      fontSize: 10,
                      height: 1.3,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: m.color.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: m.color.withValues(alpha: 0.40)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  tierLabel(quality),
                  maxLines: 1,
                  style: TextStyle(
                    color: m.color,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QMeta {
  final String label, emoji, subtitle;
  final IconData icon;
  final Color color;
  const _QMeta(this.label, this.emoji, this.icon, this.color, this.subtitle);
}
