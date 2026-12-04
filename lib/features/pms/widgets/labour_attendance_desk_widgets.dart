import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../utils/dpr_format.dart';
import '../utils/labour_attendance_list_export.dart';
import 'pms_widgets.dart';

/// Web parity: `DashboardPageHeader` + action pills on Site attendance list.
class LabourAttendanceDeskHeader extends StatelessWidget {
  const LabourAttendanceDeskHeader({
    super.key,
    required this.showApprovals,
    required this.canExport,
    required this.canCreate,
    required this.exporting,
    required this.onApprovals,
    required this.onExport,
    required this.onNewSheet,
  });

  final bool showApprovals;
  final bool canExport;
  final bool canCreate;
  final bool exporting;
  final VoidCallback onApprovals;
  final VoidCallback onExport;
  final VoidCallback onNewSheet;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFF5F3FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.how_to_reg_rounded, color: AppTheme.accent, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Site attendance',
                    style: AppTheme.titleMedium.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Daily labour headcount per site. Approved sheets can prefill DPR labour.',
                    style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: [
            if (showApprovals)
              _ActionPill(
                label: 'Approvals inbox',
                outlined: true,
                onPressed: onApprovals,
              ),
            if (canExport)
              _ActionPill(
                label: exporting ? 'Exporting…' : 'Export CSV',
                outlined: true,
                busy: exporting,
                onPressed: exporting ? null : onExport,
              ),
            if (canCreate)
              _ActionPill(
                label: 'New sheet',
                filled: true,
                onPressed: onNewSheet,
              ),
          ],
        ),
      ],
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({
    required this.label,
    this.outlined = false,
    this.filled = false,
    this.busy = false,
    this.onPressed,
  });

  final String label;
  final bool outlined;
  final bool filled;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final child = busy
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600));

    if (filled) {
      return FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppTheme.accent,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        ),
        child: child,
      );
    }
  return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: outlined ? AppTheme.accent : AppTheme.primary,
        side: BorderSide(color: outlined ? AppTheme.accent.withValues(alpha: 0.45) : AppTheme.border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      child: child,
    );
  }
}

/// Filter card — web `labour-att-filters` row.
class LabourAttendanceFiltersCard extends StatelessWidget {
  const LabourAttendanceFiltersCard({
    super.key,
    required this.siteLabel,
    required this.fromLabel,
    required this.toLabel,
    required this.statusLabel,
    required this.onSite,
    required this.onFrom,
    required this.onTo,
    required this.onStatus,
  });

  final String siteLabel;
  final String fromLabel;
  final String toLabel;
  final String statusLabel;
  final VoidCallback onSite;
  final VoidCallback onFrom;
  final VoidCallback onTo;
  final VoidCallback onStatus;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _FilterField(label: 'Filter by site', value: siteLabel, onTap: onSite),
              _FilterField(label: 'From date', value: fromLabel, onTap: onFrom, icon: Icons.calendar_today_rounded),
              _FilterField(label: 'To date', value: toLabel, onTap: onTo, icon: Icons.calendar_today_rounded),
              _FilterField(label: 'Status', value: statusLabel, onTap: onStatus),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'New sheet uses its own site and date.',
            style: AppTheme.bodySmall.copyWith(color: AppTheme.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _FilterField extends StatelessWidget {
  const _FilterField({
    required this.label,
    required this.value,
    required this.onTap,
    this.icon,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final display = value.trim().isEmpty ? '—' : value;
    return SizedBox(
      width: 150,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTheme.bodySmall.copyWith(fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        display,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                    if (icon != null) Icon(icon, size: 16, color: AppTheme.muted),
                    if (icon == null) const Icon(Icons.expand_more_rounded, size: 18, color: AppTheme.muted),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class LabourAttendanceSheetsCard extends StatelessWidget {
  const LabourAttendanceSheetsCard({
    super.key,
    required this.items,
    required this.loading,
    required this.showSiteColumn,
    required this.onOpen,
  });

  final List<Map<String, dynamic>> items;
  final bool loading;
  final bool showSiteColumn;
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Attendance sheets', style: AppTheme.titleSmall.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          if (loading && items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Text(
                'No sheets match these filters.',
                textAlign: TextAlign.center,
                style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
              ),
            )
          else ...[
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Expanded(flex: 3, child: _Th('Date')),
                  if (showSiteColumn) Expanded(flex: 4, child: _Th('Site')),
                  Expanded(flex: 3, child: _Th('Status')),
                  const Expanded(flex: 2, child: _Th('Lines', alignEnd: true)),
                  const Expanded(flex: 2, child: _Th('Headcount', alignEnd: true)),
                  const SizedBox(width: 52),
                ],
              ),
            ),
            const SizedBox(height: 4),
            ...items.map((row) {
              final id = '${row['_id'] ?? row['id'] ?? ''}';
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: id.isEmpty ? null : () => onOpen(id),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Text(formatDprDate(row['attendance_date']), style: const TextStyle(fontSize: 13)),
                        ),
                        if (showSiteColumn)
                          Expanded(
                            flex: 4,
                            child: Text(
                              dprSiteLabel(row['site']),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        Expanded(
                          flex: 3,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: StatusChip(status: row['status']?.toString()),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            '${sheetListLineCount(row)}',
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            '${sheetListHeadcount(row)}',
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        SizedBox(
                          width: 52,
                          child: TextButton(
                            onPressed: id.isEmpty ? null : () => onOpen(id),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text('Open', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}

class _Th extends StatelessWidget {
  const _Th(this.text, {this.alignEnd = false});

  final String text;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textAlign: alignEnd ? TextAlign.end : TextAlign.start,
      style: AppTheme.bodySmall.copyWith(
        fontWeight: FontWeight.w600,
        color: AppTheme.muted,
        fontSize: 12,
      ),
    );
  }
}