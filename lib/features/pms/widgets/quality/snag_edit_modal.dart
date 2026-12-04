import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_helpers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../services/pms_services.dart';
import '../../utils/quality_desk.dart';
import '../../widgets/pms_widgets.dart';

/// Edit snag fields supported by `PATCH /projects/:id/quality/snags/:snagId`.
Future<Map<String, dynamic>?> showSnagEditModal(
  BuildContext context, {
  required String projectId,
  required Map<String, dynamic> snag,
}) async {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _SnagEditSheet(projectId: projectId, snag: snag),
  );
}

class _SnagEditSheet extends StatefulWidget {
  const _SnagEditSheet({required this.projectId, required this.snag});

  final String projectId;
  final Map<String, dynamic> snag;

  @override
  State<_SnagEditSheet> createState() => _SnagEditSheetState();
}

class _SnagEditSheetState extends State<_SnagEditSheet> {
  late final TextEditingController _title;
  late final TextEditingController _desc;
  late final TextEditingController _trade;
  late String _severity;
  DateTime? _dueDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.snag;
    _title = TextEditingController(text: s['title']?.toString() ?? '');
    _desc = TextEditingController(text: s['description']?.toString() ?? '');
    _trade = TextEditingController(text: s['trade']?.toString() ?? '');
    _severity = snagSeverities.contains(s['severity']?.toString())
        ? s['severity']!.toString()
        : 'Medium';
    final rawDue = s['due_date'];
    if (rawDue != null) _dueDate = DateTime.tryParse(rawDue.toString());
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _trade.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  Future<void> _submit() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      showPmsSnack(context, 'Title is required', error: true);
      return;
    }
    final snagId = idOf(widget.snag);
    if (snagId == null) return;
    setState(() => _saving = true);
    try {
      final body = <String, dynamic>{
        'title': title,
        'description': _desc.text.trim(),
        'trade': _trade.text.trim(),
        'severity': _severity,
        'due_date': _dueDate?.toIso8601String(),
      };
      final saved = await context.read<PmsServices>().quality.updateSnag(
            widget.projectId,
            snagId,
            body,
          );
      if (!mounted) return;
      showPmsSnack(context, 'Snag updated');
      Navigator.pop(context, saved);
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.95,
        builder: (_, scroll) => Material(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Edit snag', style: AppTheme.titleMedium),
                    ),
                    IconButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.all(16),
                  children: [
                    TextField(
                      controller: _title,
                      enabled: !_saving,
                      decoration: const InputDecoration(labelText: 'Title'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _desc,
                      enabled: !_saving,
                      minLines: 2,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _trade,
                      enabled: !_saving,
                      decoration: const InputDecoration(labelText: 'Trade'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _severity,
                      decoration: const InputDecoration(labelText: 'Severity'),
                      items: [
                        for (final s in snagSeverities)
                          DropdownMenuItem(value: s, child: Text(s)),
                      ],
                      onChanged: _saving ? null : (v) => setState(() => _severity = v ?? _severity),
                    ),
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Due date'),
                      subtitle: Text(
                        _dueDate == null
                            ? '—'
                            : formatQualityDue(_dueDate!.toIso8601String()),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_dueDate != null)
                            TextButton(
                              onPressed: _saving ? null : () => setState(() => _dueDate = null),
                              child: const Text('Clear'),
                            ),
                          TextButton(
                            onPressed: _saving ? null : _pickDue,
                            child: const Text('Pick'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accent,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: _saving ? null : _submit,
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Save snag'),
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