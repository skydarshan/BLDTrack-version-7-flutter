import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../widgets/pms_widgets.dart';
import '../utils/labour_trade_master_import.dart';

Future<bool?> showMasterCsvImportSheet(
  BuildContext context, {
  required String title,
  required String hint,
  required Future<({List<ImportRowIssue> issues, int imported})> Function(String text) onImport,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      var busy = false;
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          Future<void> pick() async {
            if (busy) return;
            setLocal(() => busy = true);
            try {
              final result = await FilePicker.platform.pickFiles(
                type: FileType.custom,
                allowedExtensions: const ['csv', 'txt'],
                withData: true,
              );
              if (result == null || result.files.isEmpty) return;
              final bytes = result.files.single.bytes;
              if (bytes == null) {
                if (ctx.mounted) showPmsSnack(ctx, 'Could not read file', error: true);
                return;
              }
              final text = String.fromCharCodes(bytes);
              final outcome = await onImport(text);
              if (!ctx.mounted) return;
              if (outcome.issues.isNotEmpty) {
                final preview = outcome.issues
                    .take(5)
                    .map((i) => 'Row ${i.rowNumber}: ${i.message}')
                    .join('\n');
                showPmsSnack(
                  ctx,
                  outcome.imported > 0
                      ? 'Imported ${outcome.imported}; some rows skipped.\n$preview'
                      : preview,
                  error: outcome.imported == 0,
                );
              } else if (outcome.imported > 0) {
                showPmsSnack(ctx, 'Imported ${outcome.imported} row${outcome.imported == 1 ? '' : 's'}');
              } else {
                showPmsSnack(ctx, 'No rows to import', error: true);
              }
              if (outcome.imported > 0 && ctx.mounted) Navigator.pop(ctx, true);
            } catch (e) {
              if (ctx.mounted) showPmsSnack(ctx, e.toString(), error: true);
            } finally {
              if (ctx.mounted) setLocal(() => busy = false);
            }
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: 16 + MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: AppTheme.titleMedium),
                const SizedBox(height: 8),
                Text(hint, style: AppTheme.bodySmall.copyWith(color: AppTheme.muted)),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: busy ? null : pick,
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.upload_file_rounded),
                  label: Text(busy ? 'Importing…' : 'Choose CSV file'),
                ),
                const SizedBox(height: 8),
              ],
            ),
          );
        },
      );
    },
  );
}