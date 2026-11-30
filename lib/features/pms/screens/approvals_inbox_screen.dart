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

  @override
  Widget build(BuildContext context) {
    if (_allowedTypes.isEmpty && !_loading) {
      return const Scaffold(
        appBar: ModernAppBar(title: 'Actions required'),
        body: EmptyState(message: 'Nothing is waiting on your approval right now.'),
      );
    }

    return Scaffold(
      appBar: ModernAppBar(
        title: 'Actions required',
        actions: [
          PressScale(
            child: IconButton(
              tooltip: 'Filter type',
              onPressed: _pickType,
              icon: const Icon(Icons.category_rounded),
            ),
          ),
          if (_sites.length != 1)
            PressScale(
              child: IconButton(
                tooltip: _siteLabel,
                onPressed: _pickSite,
                icon: const Icon(Icons.apartment_rounded),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: _loading && _items.isEmpty
            ? const CenteredScrollLoader()
            : ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: AppTheme.pagePadding,
                children: [
                  if (_error != null)
                    ErrorBanner(message: _error!, onRetry: () => _load(reset: true)),
                  if (_items.isEmpty && !_loading)
                    const EmptyState(message: 'Inbox is empty for these filters.'),
                  for (var i = 0; i < _items.length; i++) ...[
                    _InboxRow(
                      item: _items[i],
                      onOpen: () {
                        final path = inboxItemPath(_items[i]);
                        if (path != null) context.push(path);
                      },
                      onApprove: inboxRowActions(_items[i]).approve
                          ? () => _runAction(_items[i], 'approve')
                          : null,
                      onSendBack: inboxRowActions(_items[i]).sendBack
                          ? () => _runAction(_items[i], 'send_back')
                          : null,
                    ),
                  ],
                  if (_hasMore)
                    Center(
                      child: TextButton(
                        onPressed: () {
                          _page += 1;
                          _load();
                        },
                        child: const Text('Load more'),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class _InboxRow extends StatelessWidget {
  const _InboxRow({
    required this.item,
    required this.onOpen,
    this.onApprove,
    this.onSendBack,
  });

  final Map<String, dynamic> item;
  final VoidCallback onOpen;
  final VoidCallback? onApprove;
  final VoidCallback? onSendBack;

  @override
  Widget build(BuildContext context) {
    final stage = item['stage']?.toString() ?? '';
    return ModernListCard(
      title: item['title']?.toString() ?? '—',
      subtitle: [
        inboxTypeLabel(item['type']?.toString()),
        if (stage.isNotEmpty) inboxStageLabel(stage),
        dprSiteLabel(item['site']),
        waitingSinceLabel(item['waiting_since'] ?? item['createdAt']),
      ].where((e) => e.isNotEmpty).join(' · '),
      icon: Icons.inbox_rounded,
      color: AppTheme.accent,
      onTap: onOpen,
      trailing: (onApprove != null || onSendBack != null)
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (onApprove != null)
                  IconButton(
                    tooltip: 'Approve',
                    onPressed: onApprove,
                    icon: const Icon(Icons.check_circle_outline),
                  ),
                if (onSendBack != null)
                  IconButton(
                    tooltip: 'Send back',
                    onPressed: onSendBack,
                    icon: const Icon(Icons.undo_rounded),
                  ),
              ],
            )
          : IconButton(
              tooltip: 'Open',
              onPressed: onOpen,
              icon: const Icon(Icons.arrow_forward_rounded),
            ),
    );
  }
}