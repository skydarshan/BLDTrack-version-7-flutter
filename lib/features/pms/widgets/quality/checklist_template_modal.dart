import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_helpers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../services/pms_services.dart';
import '../../widgets/pms_widgets.dart';

Map<String, dynamic> _blankItem() => {'label': '', 'weight': 0};

const _defaultStarter = {
  'name': 'Wet area waterproofing',
  'description': 'Inspection checks for wet areas',
  'items': [
    {'label': 'Surface clean and dry', 'weight': 15},
    {'label': 'Primer, full coverage', 'weight': 15},
    {'label': 'Threshold turn-down', 'weight': 20},
    {'label': 'Membrane upstand 150 mm', 'weight': 20},
    {'label': 'Puddle flange at the stack', 'weight': 15},
    {'label': 'Flood test', 'weight': 15},
  ],
};

/// Create / edit checklist template — mirrors `ChecklistTemplateModal.jsx`.
Future<Map<String, dynamic>?> showChecklistTemplateModal(
  BuildContext context, {
  Map<String, dynamic>? template,
}) async {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _ChecklistTemplateSheet(template: template),
  );
}

class _ChecklistTemplateSheet extends StatefulWidget {
  const _ChecklistTemplateSheet({this.template});

  final Map<String, dynamic>? template;

  @override
  State<_ChecklistTemplateSheet> createState() => _ChecklistTemplateSheetState();
}

class _ChecklistTemplateSheetState extends State<_ChecklistTemplateSheet> {
  late final TextEditingController _name;
  late final TextEditingController _desc;
  late List<Map<String, dynamic>> _items;
  bool _saving = false;

  bool get _editing => idOf(widget.template) != null;

  @override
  void initState() {
    super.initState();
    if (_editing) {
      _name = TextEditingController(text: widget.template!['name']?.toString() ?? '');
      _desc = TextEditingController(text: widget.template!['description']?.toString() ?? '');
      final raw = widget.template!['items'];
      _items = raw is List && raw.isNotEmpty
          ? raw
              .map((it) => {
                    'label': (it as Map)['label']?.toString() ?? '',
                    'weight': (it['weight'] as num?)?.toInt() ?? 0,
                  })
              .toList()
          : [_blankItem()];
    } else {
      _name = TextEditingController(text: _defaultStarter['name'] as String);
      _desc = TextEditingController(text: _defaultStarter['description'] as String);
      _items = (_defaultStarter['items'] as List)
          .map((it) => Map<String, dynamic>.from(it as Map))
          .toList();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final cleanName = _name.text.trim();
    final cleanItems = _items
        .map((it) => {
              'label': (it['label']?.toString() ?? '').trim(),
              'weight': (it['weight'] as num?)?.toInt() ?? 0,
            })
        .where((it) => (it['label'] as String).isNotEmpty)
        .toList();
    if (cleanName.isEmpty) {
      showPmsSnack(context, 'Name is required', error: true);
      return;
    }
    if (cleanItems.isEmpty) {
      showPmsSnack(context, 'Add at least one check question', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      final api = context.read<PmsServices>().quality;
      final body = {
        'name': cleanName,
        'description': _desc.text.trim(),
        'items': cleanItems,
      };
      final saved = _editing
          ? await api.updateTemplate(idOf(widget.template)!, body)
          : await api.createTemplate(body);
      if (!mounted) return;
      showPmsSnack(context, _editing ? 'Checklist updated' : 'Checklist created');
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
        initialChildSize: 0.92,
        minChildSize: 0.5,
        maxChildSize: 0.98,
        builder: (_, scroll) => Material(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _editing ? 'Edit checklist' : 'New checklist',
                        style: AppTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'These questions become the inspection for each unit. On site, each line is answered Pass, Fail or NA.',
                  style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.all(16),
                  children: [
                    TextField(
                      controller: _name,
                      enabled: !_saving,
                      decoration: const InputDecoration(labelText: 'Name'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _desc,
                      enabled: !_saving,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Text('Questions', style: AppTheme.titleSmall),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: _saving ? null : () => setState(() => _items.add(_blankItem())),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add question'),
                        ),
                      ],
                    ),
                    for (var i = 0; i < _items.length; i++)
                      _TemplateItemRow(
                        key: ValueKey('q-$i-${_items.length}'),
                        index: i,
                        initial: _items[i],
                        saving: _saving,
                        canRemove: _items.length > 1,
                        onChanged: (patch) => _items[i] = {..._items[i], ...patch},
                        onRemove: () => setState(() => _items.removeAt(i)),
                      ),
                  ],
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _saving ? null : () => Navigator.pop(context),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: _saving ? null : _submit,
                          child: _saving
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(_editing ? 'Save checklist' : 'Create checklist'),
                        ),
                      ),
                    ],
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

class _TemplateItemRow extends StatefulWidget {
  const _TemplateItemRow({
    super.key,
    required this.index,
    required this.initial,
    required this.saving,
    required this.canRemove,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final Map<String, dynamic> initial;
  final bool saving;
  final bool canRemove;
  final void Function(Map<String, dynamic> patch) onChanged;
  final VoidCallback onRemove;

  @override
  State<_TemplateItemRow> createState() => _TemplateItemRowState();
}

class _TemplateItemRowState extends State<_TemplateItemRow> {
  late final TextEditingController _label;
  late final TextEditingController _weight;

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.initial['label']?.toString() ?? '');
    _weight = TextEditingController(text: '${widget.initial['weight'] ?? 0}');
  }

  @override
  void dispose() {
    _label.dispose();
    _weight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 14, right: 8),
            child: Text('${widget.index + 1}', style: AppTheme.bodySmall),
          ),
          Expanded(
            child: TextField(
              controller: _label,
              enabled: !widget.saving,
              decoration: const InputDecoration(hintText: 'Check to perform'),
              onChanged: (v) => widget.onChanged({'label': v}),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 72,
            child: TextField(
              controller: _weight,
              enabled: !widget.saving,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '%'),
              onChanged: (v) => widget.onChanged({'weight': int.tryParse(v) ?? 0}),
            ),
          ),
          IconButton(
            onPressed: widget.saving || !widget.canRemove ? null : widget.onRemove,
            icon: const Icon(Icons.delete_outline, color: AppTheme.danger),
          ),
        ],
      ),
    );
  }
}