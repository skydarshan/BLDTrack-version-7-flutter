import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/widgets/sort_menu.dart';
import '../../../core/utils/form_validation_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../pms/widgets/pms_widgets.dart';
import '../services/settings_apis.dart';
import '../utils/permissions.dart';
import 'settings_form_widgets.dart';

class VendorsScreen extends StatefulWidget {
  const VendorsScreen({super.key});

  @override
  State<VendorsScreen> createState() => _VendorsScreenState();
}

class _VendorsScreenState extends State<VendorsScreen> {
  static const _permission = 'vendor';

  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic>? _pagination;
  bool _loading = true;
  String? _error;
  int _page = 1;
  String _search = '';
  String _sortBy = 'vendor_name';
  String _sortOrder = 'asc';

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
    if (!_perms.can(_permission, 'read') && !_perms.isSuperAdmin) {
      setState(() {
        _loading = false;
        _error = 'You do not have permission to view this.';
        _items = [];
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await context.read<SettingsApis>().vendors.list({
        'page': _page,
        'limit': 20,
        'search': _search,
        'sortBy': _sortBy,
        'sortOrder': _sortOrder,
      });
      if (!mounted) return;
      setState(() {
        _items = res.items;
        _pagination = res.pagination;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  String _joinList(dynamic raw) {
    if (raw is List) {
      return raw.map((e) => e.toString()).where((e) => e.isNotEmpty).join(', ');
    }
    return raw?.toString() ?? '';
  }

  List<String> _splitCsv(String raw) => raw
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  Future<void> _openForm({Map<String, dynamic>? row}) async {
    final isEdit = row != null;
    if (isEdit && !_perms.can(_permission, 'update') && !_perms.isSuperAdmin) {
      showPmsSnack(context, 'No update permission', error: true);
      return;
    }
    if (!isEdit && !_perms.can(_permission, 'create') && !_perms.isSuperAdmin) {
      showPmsSnack(context, 'No create permission', error: true);
      return;
    }

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (ctx) => _VendorFormSheet(
        isEdit: isEdit,
        row: row,
        splitCsv: _splitCsv,
      ),
    );
    if (saved == true && mounted) {
      showPmsSnack(
        context,
        isEdit ? 'Vendor updated' : 'Vendor created',
      );
      _load();
    }
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    if (!_perms.can(_permission, 'delete') && !_perms.isSuperAdmin) {
      showPmsSnack(context, 'No delete permission', error: true);
      return;
    }
    final ok = await confirmAction(
      context,
      title: 'Delete vendor',
      message: 'Delete "${row['vendor_name'] ?? 'vendor'}"?',
      confirmLabel: 'Delete',
    );
    if (!ok) return;
    try {
      await context.read<SettingsApis>().vendors.delete(idOf(row)!);
      showPmsSnack(context, 'Deleted');
      _load();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canCreate =
        _perms.can(_permission, 'create') || _perms.isSuperAdmin;
    final totalPages = (_pagination?['totalPages'] as num?)?.toInt() ?? 1;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vendors'),
        actions: [
          SortMenuButton(
            choices: nameSortChoices('vendor_name', 'Vendor'),
            sortBy: _sortBy,
            sortOrder: _sortOrder,
            onSelected: (by, order) {
              setState(() {
                _sortBy = by;
                _sortOrder = order;
                _page = 1;
              });
              _load();
            },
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
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: AppTheme.filterPadding,
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () {
                    setState(() {
                      _search = _searchCtrl.text.trim();
                      _page = 1;
                    });
                    _load();
                  },
                ),
              ),
              textInputAction: TextInputAction.search,
              onSubmitted: (v) {
                setState(() {
                  _search = v.trim();
                  _page = 1;
                });
                _load();
              },
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ErrorBanner(message: _error!, onRetry: _load),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _loading
                  ? const CenteredScrollLoader()
                  : _items.isEmpty
                      ? EmptyListBody(message: 'No vendors found')
                      : ListView.separated(
                          padding: AppTheme.listPadding,
                          itemCount: _items.length + 1,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, i) {
                            if (i == _items.length) {
                              return settingsPaginationRow(
                                page: _page,
                                totalPages: totalPages,
                                onPrev: _page > 1
                                    ? () {
                                        setState(() => _page -= 1);
                                        _load();
                                      }
                                    : null,
                                onNext: _page < totalPages
                                    ? () {
                                        setState(() => _page += 1);
                                        _load();
                                      }
                                    : null,
                              );
                            }
                            final row = _items[i];
                            return Card(
                              child: ListTile(
                                title: Text(
                                  row['vendor_name']?.toString() ?? 'Vendor',
                                ),
                                subtitle: Text(
                                  [
                                    row['contact_person']?.toString() ?? '',
                                    _joinList(row['phone_number']),
                                  ].where((e) => e.isNotEmpty).join(' · '),
                                ),
                                trailing: PopupMenuButton<String>(
                                  onSelected: (v) {
                                    if (v == 'edit') _openForm(row: row);
                                    if (v == 'delete') _delete(row);
                                  },
                                  itemBuilder: (_) => [
                                    if (_perms.can(_permission, 'update') ||
                                        _perms.isSuperAdmin)
                                      const PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Edit'),
                                      ),
                                    if (_perms.can(_permission, 'delete') ||
                                        _perms.isSuperAdmin)
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Text(
                                          'Delete',
                                          style:
                                              TextStyle(color: AppTheme.danger),
                                        ),
                                      ),
                                  ],
                                ),
                                onTap: () => _openForm(row: row),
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

class _VendorFormSheet extends StatefulWidget {
  const _VendorFormSheet({
    required this.isEdit,
    required this.row,
    required this.splitCsv,
  });

  final bool isEdit;
  final Map<String, dynamic>? row;
  final List<String> Function(String raw) splitCsv;

  @override
  State<_VendorFormSheet> createState() => _VendorFormSheetState();
}

class _VendorFormSheetState extends State<_VendorFormSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _contactCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _gstCtrl;
  late final TextEditingController _panCtrl;
  late Map<String, String> _address;
  final _fieldErrors = FieldErrors();

  @override
  void initState() {
    super.initState();
    final row = widget.row;
    _nameCtrl = TextEditingController(text: row?['vendor_name']?.toString() ?? '');
    _contactCtrl =
        TextEditingController(text: row?['contact_person']?.toString() ?? '');
    _phoneCtrl = TextEditingController(text: _joinList(row?['phone_number']));
    _emailCtrl = TextEditingController(text: _joinList(row?['email']));
    _gstCtrl = TextEditingController(text: row?['gst_number']?.toString() ?? '');
    _panCtrl = TextEditingController(text: row?['pan_number']?.toString() ?? '');
    _address = addressFrom(row?['address']);
  }

  String _joinList(dynamic raw) {
    if (raw is List) {
      return raw.map((e) => e.toString()).where((e) => e.isNotEmpty).join(', ');
    }
    return raw?.toString() ?? '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _contactCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _gstCtrl.dispose();
    _panCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    _fieldErrors.clear();
    _fieldErrors.set('name', requiredText(_nameCtrl.text, 'Vendor name'));
    if (_fieldErrors.hasErrors) {
      setState(() {});
      showPmsSnack(context, _fieldErrors.messages.first, error: true);
      return;
    }
    final payload = {
      'vendor_name': _nameCtrl.text.trim(),
      'contact_person': _contactCtrl.text.trim(),
      'dialcode': 91,
      'phone_number': widget.splitCsv(_phoneCtrl.text),
      'email': widget.splitCsv(_emailCtrl.text),
      'gst_number': _gstCtrl.text.trim(),
      'pan_number': _panCtrl.text.trim(),
      'address': _address,
    };
    try {
      final api = context.read<SettingsApis>().vendors;
      if (widget.isEdit) {
        await api.update(idOf(widget.row)!, payload);
      } else {
        await api.create(payload);
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        for (final entry in apiFieldErrors(e).entries) {
          _fieldErrors.set(entry.key, entry.value);
        }
      });
      showPmsSnack(context, formatApiErrorSummary(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: AppTheme.sheetPadding(context),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.isEdit ? 'Edit Vendor' : 'Add Vendor',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: 'Vendor name *',
                errorText: _fieldErrors['name'],
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _contactCtrl,
              decoration: const InputDecoration(labelText: 'Contact person'),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone numbers (comma-separated)',
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Emails (comma-separated)',
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _gstCtrl,
              decoration: const InputDecoration(labelText: 'GST number'),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _panCtrl,
              decoration: const InputDecoration(labelText: 'PAN number'),
            ),
            AddressFields(
              values: _address,
              onChanged: (k, v) => _address[k] = v,
            ),
            FilledButton(
              onPressed: _submit,
              child: Text(widget.isEdit ? 'Save' : 'Create'),
            ),
          ],
        ),
      ),
    );
  }
}
