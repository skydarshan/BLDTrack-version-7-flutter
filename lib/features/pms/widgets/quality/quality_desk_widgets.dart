import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Web `.quality-seg` pill toggle.
class QualitySegButton extends StatelessWidget {
  const QualitySegButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final active = selected;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(99),
        child: Ink(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: active ? const Color(0xFFF5F3FF) : AppTheme.card,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: active ? const Color(0xFFDDD6FE) : AppTheme.border),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: active ? const Color(0xFF6D28D9) : const Color(0xFF64748B),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Web `Form.Select` style field for project / checklist.
class QualityDeskSelect extends StatelessWidget {
  const QualityDeskSelect({
    super.key,
    required this.label,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final field = Material(
      color: AppTheme.card,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppTheme.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    color: enabled ? const Color(0xFF1E293B) : AppTheme.muted,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Icon(Icons.expand_more, size: 20, color: enabled ? AppTheme.muted : AppTheme.border),
            ],
          ),
        ),
      ),
    );
    return enabled ? field : Opacity(opacity: 0.65, child: field);
  }
}

/// Unit tile — web `.quality-unit`.
class QualityUnitTile extends StatelessWidget {
  const QualityUnitTile({
    super.key,
    required this.unit,
    required this.statusLabel,
    required this.statusColor,
    required this.bg,
    required this.selected,
    required this.onTap,
  });

  final String unit;
  final String statusLabel;
  final Color statusColor;
  final Color bg;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 88),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppTheme.accent : AppTheme.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                unit,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1E293B),
                ),
              ),
              const SizedBox(height: 4),
              Text(statusLabel, style: TextStyle(fontSize: 12, color: statusColor)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Page title block — web `DashboardPageHeader` for Quality.
class QualityDeskHeader extends StatelessWidget {
  const QualityDeskHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0xFFF5F3FF),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.fact_check_outlined, color: AppTheme.accent, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Quality', style: AppTheme.titleMedium.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                'Checklist questionnaires, inspections and snags',
                style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}