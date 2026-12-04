import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/modern_widgets.dart';
import '../../../core/widgets/motion.dart';
import '../services/pms_services.dart';
import '../utils/approvals_inbox_utils.dart';
import '../utils/dpr_format.dart';
import '../utils/site_options.dart';
import '../widgets/pickers.dart';
import '../widgets/pms_widgets.dart';

class ApprovalsInboxScreen extends StatefulWidget {
  const ApprovalsInboxScreen({super.key});

  @override
  State<ApprovalsInboxScreen> createState() => _ApprovalsInboxScreenState();
}

class _ApprovalsInboxScreenState extends State<ApprovalsInboxScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic> _counts = const {};
  int _page = 1;
  bool _hasMore = false;
  String? _typeFilter;
  String? _siteId;
  String _siteLabel = 'All sites';
  List<OptionItem> _sites = const [];
  List<String> _allowedTypes = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    _allowedTypes = approvalsInboxTypesForContext(context);
    if (_allowedTypes.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    try {
      _sites = await loadSiteOptions(context);
    } catch (_) {}
    await _load(reset: true);
  }

  String get _typeParam => (_typeFilter ?? _allowedTypes.join(','));

  Future<void> _load({bool reset = false}) async {
    if (_allowedTypes.isEmpty) return;
    if (reset) {
      _page = 1;
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final api = context.read<PmsServices>().approvals;
      final res = await api.inbox({
        'page': _page,
        'limit': 20,
        'type': _typeParam,
        'site': _siteId,
      });
      Map<String, dynamic> counts = res.counts;
      try {
        final countRes = await api.count({
          'type': _allowedTypes.join(','),
          'site': _siteId,
        });
        if (countRes['counts'] is Map) {
          counts = Map<String, dynamic>.from(countRes['counts'] as Map);
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _items = reset ? res.items : [..._items, ...res.items];
        _counts = counts;
        _hasMore = dprHasNextPage(res.pagination, _page);
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _pickType() async {
    final total = _allowedTypes.fold<int>(
      0,
      (sum, t) => sum + (( _counts[t] as num?)?.toInt() ?? 0),
    );
    final options = [
      OptionItem(value: '', label: 'All types ($total)'),
      ..._allowedTypes.map(
        (t) => OptionItem(
          value: t,
          label: '${inboxTypeLabel(t)} (${(_counts[t] as num?)?.toInt() ?? 0})',
        ),
      ),
    ];
    final picked = await showOptionPicker(
      context,
      title: 'Type',
      options: options,
      selected: _typeFilter ?? '',
    );
    if (picked == null) return;
    setState(() => _typeFilter = picked.value.isEmpty ? null : picked.value);
    await _load(reset: true);
  }

  Future<void> _pickSite() async {
    final picked = await showOptionPicker(
      context,
      title: 'Site',
      options: [const OptionItem(value: '', label: 'All sites'), ..._sites],
      selected: _siteId ?? '',
    );
    if (picked == null) return;
    setState(() {
      _siteId = picked.value.isEmpty ? null : picked.value;
      _siteLabel = picked.label;
    });
    await _load(reset: true);
  }

  Future<void> _runAction(Map<String, dynamic> item, String action) async {
    final rules = inboxRowActions(item);
    if (action == 'send_back' && rules.remarksRequired) {
      final remarksCtrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Send back'),
          content: TextField(
            controller: remarksCtrl,
            decoration: const InputDecoration(
              labelText: 'What needs fixing? *',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send back')),
          ],
        ),
      );
      if (ok != true) {
        remarksCtrl.dispose();
        return;
      }
      if (remarksCtrl.text.trim().isEmpty) {
        showPmsSnack(context, 'Remarks are required', error: true);
        remarksCtrl.dispose();
        return;
      }
      try {
        final message = await runInboxAction(
          context,
          item,
          action,
          remarks: remarksCtrl.text.trim(),
        );
        showPmsSnack(context, message);
        _load(reset: true);
      } on ApiException catch (e) {
        showPmsSnack(context, e.message, error: true);
      } catch (e) {
        showPmsSnack(context, e.toString(), error: true);
      } finally {
        remarksCtrl.dispose();
      }
      return;
    }

    final remarksCtrl = TextEditingController();
    final needsRemarks = rules.remarksRequired && item['type']?.toString() != 'requisition_request';
    if (needsRemarks) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Approve'),
          content: TextField(
            controller: remarksCtrl,
            decoration: const InputDecoration(labelText: 'Remarks'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Approve')),
          ],
        ),
      );
      if (ok != true) {
        remarksCtrl.dispose();
        return;
      }
    }

    try {
      final message = await runInboxAction(
        context,
        item,
        action,
        remarks: remarksCtrl.text.trim(),
      );
      showPmsSnack(context, message);
      final key = '${item['type']}:${idOf(item)}:${item['stage']}';
      setState(() {
        _items.removeWhere(
          (row) => '${row['type']}:${idOf(row)}:${row['stage']}' == key,
        );
      });
      _load(reset: true);
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } catch (e) {
      showPmsSnack(context, e.toString(), error: true);
    } finally {
      remarksCtrl.dispose();
    }
  }

  int get _typeTotal => _allowedTypes.fold<int>(
        0,
        (sum, t) => sum + ((_counts[t] as num?)?.toInt() ?? 0),
      );

  String get _typeFilterLabel {
    if (_typeFilter == null || _typeFilter!.isEmpty) {
      return 'All types ($_typeTotal)';
    }
    final t = _typeFilter!;
    return '${inboxTypeLabel(t)} (${(_counts[t] as num?)?.toInt() ?? 0})';
  }

  @override
  Widget build(BuildContext context) {
    if (_allowedTypes.isEmpty && !_loading) {
      return const Scaffold(
        appBar: ModernAppBar(title: 'Actions required'),
        body: EmptyState(
          message: 'Nothing is waiting on your approval right now.',
        ),
      );
    }

    final emptyHint = (_typeFilter != null && _typeFilter!.isNotEmpty) ||
            (_siteId != null && _siteId!.isNotEmpty)
        ? 'No approvals match these filters.'
        : 'Approvals for daily reports, task completions, requisitions and '
            'rate comparatives appear here.';

    return Scaffold(
      appBar: ModernAppBar(
        title: 'Actions required',
        actions: [
          PressScale(
            child: IconButton(
              tooltip: 'Refresh',
              onPressed: _loading ? null : () => _load(reset: true),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: _loading && _items.isEmpty
            ? const CenteredScrollLoader()
            : CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: AppTheme.pagePadding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppIconBadge(
                                icon: Icons.inbox_rounded,
                                color: AppTheme.accent,
                                size: 44,
                                iconSize: 22,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Everything waiting on your approval, '
                                      'oldest first.',
                                      style: AppTheme.bodySmall.copyWith(
                                        color: AppTheme.muted,
                                        fontSize: 14,
                                      ),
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
                            children: [
                              FilterChip(
                                label: Text(_typeFilterLabel),
                                selected: _typeFilter != null &&
                                    _typeFilter!.isNotEmpty,
                                onSelected: (_) => _pickType(),
                                avatar: const Icon(Icons.category_outlined, size: 18),
                              ),
                              if (_sites.length != 1)
                                FilterChip(
                                  label: Text(_siteLabel),
                                  selected:
                                      _siteId != null && _siteId!.isNotEmpty,
                                  onSelected: (_) => _pickSite(),
                                  avatar: const Icon(Icons.apartment_outlined, size: 18),
                                ),
                            ],
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 8),
                            ErrorBanner(
                              message: _error!,
                              onRetry: () => _load(reset: true),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  if (_items.isEmpty && !_loading)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyState(message: emptyHint),
                    )
                  else
                    SliverPadding(
                      padding: AppTheme.pagePadding.copyWith(top: 0),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, i) {
                            if (i >= _items.length) return null;
                            final item = _items[i];
                            final rules = inboxRowActions(item);
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _InboxTableCard(
                                item: item,
                                onOpen: () {
                                  final path = inboxItemPath(item);
                                  if (path != null) context.push(path);
                                },
                                onApprove: rules.approve
                                    ? () => _runAction(item, 'approve')
                                    : null,
                                onSendBack: rules.sendBack
                                    ? () => _runAction(item, 'send_back')
                                    : null,
                                openLabel:
                                    rules.approve ? 'Open' : 'Review',
                              ),
                            );
                          },
                          childCount: _items.length,
                        ),
                      ),
                    ),
                  if (_hasMore)
                    SliverToBoxAdapter(
                      child: Center(
                        child: TextButton(
                          onPressed: () {
                            _page += 1;
                            _load();
                          },
                          child: const Text('Load more'),
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 24)),
                ],
              ),
      ),
    );
  }
}

class _InboxTableCard extends StatelessWidget {
  const _InboxTableCard({
    required this.item,
    required this.onOpen,
    required this.openLabel,
    this.onApprove,
    this.onSendBack,
  });

  final Map<String, dynamic> item;
  final VoidCallback onOpen;
  final String openLabel;
  final VoidCallback? onApprove;
  final VoidCallback? onSendBack;

  @override
  Widget build(BuildContext context) {
    final stage = item['stage']?.toString() ?? '';
    final type = item['type']?.toString();
    final reference = item['reference']?.toString();
    final projectName = inboxProjectName(item);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    inboxTypeLabel(type),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (stage.isNotEmpty)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: AppTheme.surface,
                    label: Text(inboxStageLabel(stage)),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              item['title']?.toString() ?? '—',
              style: AppTheme.titleSmall.copyWith(fontSize: 15),
            ),
            if (reference != null && reference.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                reference,
                style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
              ),
            ],
            const SizedBox(height: 10),
            _InboxMetaRow(
              label: 'Site / project',
              value: [
                dprSiteLabel(item['site']),
                if (projectName != null) projectName,
              ].where((e) => e.isNotEmpty).join('\n'),
            ),
            _InboxMetaRow(
              label: 'Requested by',
              value: inboxRequestedByLabel(item),
            ),
            _InboxMetaRow(
              label: 'Waiting',
              value: inboxWaitingSince(item),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (onApprove != null)
                  OutlinedButton.icon(
                    onPressed: onApprove,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.success,
                      side: const BorderSide(color: AppTheme.success),
                    ),
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    label: const Text('Approve'),
                  ),
                if (onSendBack != null)
                  OutlinedButton.icon(
                    onPressed: onSendBack,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.warning,
                      side: const BorderSide(color: AppTheme.warning),
                    ),
                    icon: const Icon(Icons.undo_rounded, size: 18),
                    label: const Text('Send back'),
                  ),
                OutlinedButton.icon(
                  onPressed: onOpen,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  label: Text(openLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InboxMetaRow extends StatelessWidget {
  const _InboxMetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(
              label,
              style: AppTheme.bodySmall.copyWith(
                color: AppTheme.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: AppTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}