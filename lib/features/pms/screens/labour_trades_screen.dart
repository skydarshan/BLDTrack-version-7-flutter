import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/modern_widgets.dart';
import '../../../core/widgets/motion.dart';
import '../../auth/providers/auth_provider.dart';
import '../../settings/utils/permissions.dart';
import '../services/pms_services.dart';
import '../utils/labour_attendance_utils.dart';
import '../utils/labour_trade_master_import.dart';
import '../widgets/master_csv_import_sheet.dart';
import '../widgets/pms_widgets.dart';

class LabourTradesScreen extends StatefulWidget {
  const LabourTradesScreen({super.key});

  @override
  State<LabourTradesScreen> createState() => _LabourTradesScreenState();
}

class _LabourTradesScreenState extends State<LabourTradesScreen> {
  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;
  int _page = 1;
  String _search = '';

  Permissions get _perms => Permissions(context.read<AuthProvider>().user);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_perms.can('labourtrade', 'read') && !_perms.isSuperAdmin) {
      setState(() {
        _loading = false;
        _error = 'You do not have permission to view labour trades.';
        _items = [];
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<PmsServices>().labour.listTrades({
        'page': _page,
        'limit': 30,
        if (_search.isNotEmpty) 'q': _search,
      });
      if (!mounted) return;
      setState(() {
        _items = res.items;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load labour trades. Pull to refresh or try again.';
        _loading = false;
      });
    }
  }

  Future<void> _openForm([Map<String, dynamic>? row]) async {
    final isEdit = row != null;
    final nameCtrl = TextEditingController(text: row?['name']?.toString() ?? '');
    final codeCtrl = TextEditingController(text: row?['code']?.toString() ?? '');
    final sortCtrl = TextEditingController(text: '${row?['sort_order'] ?? ''}');

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isEdit ? 'Edit trade' : 'New trade',
                  style: AppTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Name *'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(labelText: 'Code'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: sortCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Sort order'),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final name = nameCtrl.text.trim();
                    if (name.isEmpty) {
                      showPmsSnack(ctx, 'Trade name is required', error: true);
                      return;
                    }
                    final payload = <String, dynamic>{
                      'name': name,
                      'code': codeCtrl.text.trim(),
                    };
                    final sort = int.tryParse(sortCtrl.text.trim());
                    if (sort != null) payload['sort_order'] = sort;
                    try {
                      final api = context.read<PmsServices>().labour;
                      if (isEdit) {
                        await api.updateTrade(idOf(row)!, payload);
                      } else {
                        await api.createTrade(payload);
                      }
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } on ApiException catch (e) {
                      if (ctx.mounted) showPmsSnack(ctx, e.message, error: true);
                    }
                  },
                  child: Text(isEdit ? 'Save' : 'Create'),
                ),
              ],
            ),
          ),
        );
      },
    );

    nameCtrl.dispose();
    codeCtrl.dispose();
    sortCtrl.dispose();
    if (saved == true) _load();
  }

  Future<void> _importCsv() async {
    if (!_perms.can('labourtrade', 'create') && !_perms.isSuperAdmin) {
      showPmsSnack(context, 'No create permission', error: true);
      return;
    }
  final changed = await showMasterCsvImportSheet(
      context,
      title: 'Import labour trades',
      hint: 'CSV columns: ${labourTradeImportHeaders.join(', ')}',
      onImport: (text) async {
        final mapped = mapLabourTradeImportRecords(text);
        if (mapped.rows.isEmpty) {
          return (issues: mapped.issues, imported: 0);
        }
        final api = context.read<PmsServices>().labour;
        var ok = 0;
        for (final row in mapped.rows) {
          await api.createTrade(row.payload);
          ok += 1;
        }
        return (issues: mapped.issues, imported: ok);
      },
    );
    if (changed == true) _load();
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    if (!_perms.can('labourtrade', 'delete') && !_perms.isSuperAdmin) {
      showPmsSnack(context, 'No delete permission', error: true);
      return;
    }
    final ok = await confirmAction(
      context,
      title: 'Delete',
      message: 'Delete "${row['name'] ?? 'trade'}"?',
      confirmLabel: 'Delete',
    );
    if (!ok) return;
    try {
      await context.read<PmsServices>().labour.deleteTrade(idOf(row)!);
      showPmsSnack(context, 'Deleted');
      _load();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canCreate =
        _perms.can('labourtrade', 'create') || _perms.isSuperAdmin;
    final canUpdate =
        _perms.can('labourtrade', 'update') || _perms.isSuperAdmin;

    if (!canLabourTrade(context, 'read') && !_perms.isSuperAdmin) {
      return const Scaffold(
        appBar: ModernAppBar(title: 'Labour trades'),
        body: EmptyState(message: 'You do not have permission to view labour trades.'),
      );
    }

    return Scaffold(
      appBar: ModernAppBar(
        title: 'Labour trades',
        actions: [
          if (_perms.can('labourtrade', 'create') || _perms.isSuperAdmin)
            IconButton(
              tooltip: 'Import CSV',
              onPressed: _importCsv,
              icon: const Icon(Icons.upload_file_rounded),
            ),
          IconButton(
            tooltip: 'Search',
            onPressed: () {
              setState(() => _search = _searchCtrl.text.trim());
              _load();
            },
            icon: const Icon(Icons.search_rounded),
          ),
        ],
      ),
      floatingActionButton: canCreate
          ? FloatingActionButton(
              onPressed: () => _openForm(),
              child: const Icon(Icons.add),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: AppTheme.filterPadding,
            child: TextField(
              controller: _searchCtrl,
              decoration: const InputDecoration(
                hintText: 'Search trades…',
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: (_) {
                setState(() => _search = _searchCtrl.text.trim());
                _load();
              },
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ErrorBanner(message: _error!, onRetry: _load),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                    ? const EmptyListBody(message: 'No labour trades yet')
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.builder(
                          padding: AppTheme.pagePadding,
                          itemCount: _items.length,
                          itemBuilder: (_, i) {
                            final row = _items[i];
                            final subtitle = [
                              if ((row['code']?.toString() ?? '').isNotEmpty)
                                row['code']?.toString(),
                              if (row['sort_order'] != null)
                                'Sort ${row['sort_order']}',
                            ].join(' · ');
                            return PressScale(
                              child: ModernListCard(
                                title: row['name']?.toString() ?? '—',
                                subtitle: subtitle.isEmpty ? null : subtitle,
                                icon: Icons.groups_rounded,
                                color: AppTheme.colorAt(i),
                                onTap: canUpdate ? () => _openForm(row) : null,
                                trailing: canUpdate
                                    ? PopupMenuButton<String>(
                                        onSelected: (value) {
                                          if (value == 'edit') {
                                            _openForm(row);
                                          } else if (value == 'delete') {
                                            _delete(row);
                                          }
                                        },
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                                        ],
                                      )
                                    : null,
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}