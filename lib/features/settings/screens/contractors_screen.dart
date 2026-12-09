import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/widgets/sort_menu.dart';
import '../../../core/utils/form_validation_helpers.dart';
import '../../../core/utils/form_validators.dart';
import '../../../core/utils/phone_input.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../pms/widgets/pickers.dart';
import '../../pms/widgets/pms_widgets.dart';
import '../services/settings_apis.dart';
import '../utils/permissions.dart';
import 'settings_form_widgets.dart';
import '../../pms/utils/contractor_master_import.dart';
import '../../pms/widgets/master_csv_import_sheet.dart';

class ContractorsScreen extends StatefulWidget {
  const ContractorsScreen({super.key});

  @override
  State<ContractorsScreen> createState() => _ContractorsScreenState();
}

class _ContractorsScreenState extends State<ContractorsScreen> {
  static const _permission = 'contractor';
  static const _types = ['Contractor', 'Sub-Contractor'];

  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic>? _pagination;
  bool _loading = true;
  String? _error;
  int _page = 1;
  String _search = '';
  String _sortBy = 'name';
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
      final res = await context.read<SettingsApis>().contractors.list({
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

  Future<List<OptionItem>> _loadSites() async {
    final rows = await context.read<SettingsApis>().sites.listAll({
      'sortBy': 'site_name',
      'sortOrder': 'asc',
    });
    return mapToOptions(
      rows,
      labelOfRow: (r) => r['site_name']?.toString() ?? labelOf(r),
    );
  }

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

    final nameCtrl = TextEditingController(text: row?['name']?.toString() ?? '');
    final contactCtrl =
        TextEditingController(text: row?['contact_person']?.toString() ?? '');
    final phoneCtrl =
        TextEditingController(text: row?['phone']?.toString() ?? '');
    final emailCtrl =
        TextEditingController(text: row?['email']?.toString() ?? '');
    final locationCtrl =
        TextEditingController(text: row?['location']?.toString() ?? '');
    var type = row?['type']?.toString() ?? 'Contractor';
    if (!_types.contains(type)) type = 'Contractor';
    const natures = ['With Material', 'Without Material', 'Labour Supplier'];
    var nature = row?['nature_of_work']?.toString() ?? 'With Material';
    if (!natures.contains(nature)) nature = 'With Material';
    var siteIds = idsFromRefs(row?['sites']);
    List<OptionItem> siteOptions = const [];
    var optionsLoaded = false;

    final fieldErrors = FieldErrors();
    ModalRoute<dynamic>? sheetRoute;
    final saved = await showSettingsBottomSheet<bool>(
      context,
      builder: (ctx) {
        sheetRoute ??= ModalRoute.of(ctx);
        return StatefulBuilder(
          builder: (context, setLocal) {
            if (!optionsLoaded) {
              optionsLoaded = true;
              _loadSites().then((opts) {
                if (!ctx.mounted) return;
                setLocal(() => siteOptions = opts);
              });
            }
            return Padding(
              padding: AppTheme.sheetPadding(ctx),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isEdit ? 'Edit Contractor' : 'Add Contractor',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: nameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Name *',
                        errorText: fieldErrors['name'],
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: contactCtrl,
                      decoration: InputDecoration(
                        labelText: 'Contact person *',
                        errorText: fieldErrors['contact'],
                      ),
                    ),
                    const SizedBox(height: 8),
                    AppDropdownFormField<String>(
                      initialValue: type,
                      decoration: const InputDecoration(labelText: 'Type'),
                      items: [
                        for (final t in _types)
                          DropdownMenuItem(value: t, child: Text(t)),
                      ],
                      onChanged: (v) => setLocal(() => type = v ?? type),
                    ),
                    const SizedBox(height: 8),
                    AppDropdownFormField<String>(
                      initialValue: nature,
                      decoration: const InputDecoration(labelText: 'Nature of work *'),
                      items: [
                        for (final n in natures)
                          DropdownMenuItem(value: n, child: Text(n)),
                      ],
                      onChanged: (v) => setLocal(() => nature = v ?? nature),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      inputFormatters: indiaPhoneInputFormatters,
                      decoration: InputDecoration(
                        labelText: 'Phone *',
                        errorText: fieldErrors['phone'],
                        hintText: '10-digit mobile number',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: 'Email',
                        errorText: fieldErrors['email'],
                      ),
                      onChanged: (_) => setLocal(() {
                        fieldErrors.set(
                          'email',
                          FormValidators.emailOptional(emailCtrl.text),
                        );
                      }),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: locationCtrl,
                      decoration: const InputDecoration(labelText: 'Location'),
                    ),
                    const SizedBox(height: 8),
                    MultiSelectField(
                      label: 'Sites',
                      options: siteOptions,
                      selectedIds: siteIds,
                      onChanged: (ids) => setLocal(() => siteIds = ids),
                    ),
                    FilledButton(
                      onPressed: () async {
                        fieldErrors.clear();
                        fieldErrors.set('name', requiredText(nameCtrl.text, 'Name'));
                        fieldErrors.set('contact', requiredText(contactCtrl.text, 'Contact person'));
                        fieldErrors.set(
                          'phone',
                          FormValidators.indiaPhone(phoneCtrl.text, 'Phone number'),
                        );
                        fieldErrors.set(
                          'email',
                          FormValidators.emailOptional(emailCtrl.text),
                        );
                        if (fieldErrors.hasErrors) {
                          setLocal(() {});
                          showPmsSnack(context, fieldErrors.messages.first, error: true);
                          return;
                        }
                        final payload = {
                          'name': nameCtrl.text.trim(),
                          'contact_person': contactCtrl.text.trim(),
                          'type': type,
                          'nature_of_work': nature,
                          'phone': phoneCtrl.text.trim(),
                          'email': emailCtrl.text.trim(),
                          'location': locationCtrl.text.trim(),
                          'sites': siteIds,
                        };
                        try {
                          final api = context.read<SettingsApis>().contractors;
                          if (isEdit) {
                            await api.update(idOf(row)!, payload);
                          } else {
                            await api.create(payload);
                          }
                          if (!ctx.mounted) return;
                          Navigator.pop(ctx, true);
                        } on ApiException catch (e) {
                          if (!context.mounted) return;
                          setLocal(() {
                            for (final entry in apiFieldErrors(e).entries) {
                              fieldErrors.set(entry.key, entry.value);
                            }
                          });
                          showPmsSnack(context, formatApiErrorSummary(e), error: true);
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
      },
    );

    deferDisposeSheetControllers(sheetRoute, () {
      nameCtrl.dispose();
      contactCtrl.dispose();
      phoneCtrl.dispose();
      emailCtrl.dispose();
      locationCtrl.dispose();
    });
    if (saved == true && mounted) {
      showPmsSnack(
        context,
        isEdit ? 'Contractor updated' : 'Contractor created',
      );
      _load();
    }
  }

  Future<void> _importCsv() async {
    if (!_perms.can(_permission, 'create') && !_perms.isSuperAdmin) {
      showPmsSnack(context, 'No create permission', error: true);
      return;
    }
    final changed = await showMasterCsvImportSheet(
      context,
      title: 'Import contractors',
      hint: 'Columns: ${contractorImportHeaders.join(', ')}',
      onImport: (text) async {
        final sitesRes = await context.read<SettingsApis>().sites.list({
          'page': 1,
          'limit': 500,
        });
        final mapped = mapContractorImportRecords(text, sites: sitesRes.items);
        if (mapped.rows.isEmpty) {
          return (issues: mapped.issues, imported: 0);
        }
        final api = context.read<SettingsApis>().contractors;
        var ok = 0;
        for (final row in mapped.rows) {
          await api.create(row.payload);
          ok += 1;
        }
        return (issues: mapped.issues, imported: ok);
      },
    );
    if (changed == true) _load();
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    if (!_perms.can(_permission, 'delete') && !_perms.isSuperAdmin) {
      showPmsSnack(context, 'No delete permission', error: true);
      return;
    }
    final ok = await confirmAction(
      context,
      title: 'Delete contractor',
      message: 'Delete "${row['name'] ?? 'contractor'}"?',
      confirmLabel: 'Delete',
    );
    if (!ok) return;
    try {
      await context.read<SettingsApis>().contractors.delete(idOf(row)!);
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
        title: const Text('Contractors'),
        actions: [
          if (canCreate)
            IconButton(
              tooltip: 'Import CSV',
              onPressed: _importCsv,
              icon: const Icon(Icons.upload_file_rounded),
            ),
          SortMenuButton(
            choices: nameSortChoices('name', 'Contractor'),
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
            child: SettingsSearchField(
              controller: _searchCtrl,
              onSearch: () {
                setState(() {
                  _search = _searchCtrl.text.trim();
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
                      ? EmptyListBody(message: 'No contractors found')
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
                                title:
                                    Text(row['name']?.toString() ?? 'Contractor'),
                                subtitle: Text(
                                  [
                                    row['type']?.toString() ?? '',
                                    row['phone']?.toString() ?? '',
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
