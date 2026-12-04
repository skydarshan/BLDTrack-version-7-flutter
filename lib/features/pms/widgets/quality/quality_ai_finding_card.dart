import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Mirrors `AiFindingCard.jsx` on the web Quality desk.
class QualityAiFindingCard extends StatelessWidget {
  const QualityAiFindingCard({
    super.key,
    required this.finding,
    this.why,
    this.confidence,
    this.sourceLabel,
    this.onSource,
    this.actions = const [],
    this.hot = false,
  });

  final String finding;
  final String? why;
  final String? confidence;
  final String? sourceLabel;
  final VoidCallback? onSource;
  final List<({String label, VoidCallback onTap})> actions;
  final bool hot;

  Color _confBg() {
    if (confidence?.toLowerCase() == 'high') return const Color(0xFFE8F6EE);
    return const Color(0xFFFFF1E8);
  }

  Color _confFg() {
    if (confidence?.toLowerCase() == 'high') return AppTheme.success;
    return AppTheme.warning;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: hot ? const Color(0xFFF5F3FF) : AppTheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border(
          top: BorderSide(color: AppTheme.border),
          right: BorderSide(color: AppTheme.border),
          bottom: BorderSide(color: AppTheme.border),
          left: const BorderSide(color: AppTheme.accent, width: 2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.auto_awesome_rounded, size: 20, color: AppTheme.accent),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  finding,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          if (why != null && why!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(left: 32),
              child: Text(why!, style: AppTheme.bodySmall.copyWith(color: const Color(0xFF475569))),
            ),
          ],
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 32),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (confidence != null && confidence!.isNotEmpty)
                  Container(
                    height: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: _confBg(),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      confidence!,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _confFg()),
                    ),
                  ),
                if (sourceLabel != null && sourceLabel!.isNotEmpty)
                  onSource != null
                      ? TextButton(
                          onPressed: onSource,
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            foregroundColor: const Color(0xFF6D28D9),
                          ),
                          child: Text(
                            sourceLabel!,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                              decorationColor: Color(0xFF6D28D9),
                            ),
                          ),
                        )
                      : Text(sourceLabel!, style: AppTheme.bodySmall),
                for (var i = 0; i < actions.length; i++)
                  TextButton(
                    onPressed: actions[i].onTap,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: const Color(0xFF6D28D9),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 18,
                          height: 18,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: Color(0xFFEDE9FE),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(actions[i].label, style: const TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}