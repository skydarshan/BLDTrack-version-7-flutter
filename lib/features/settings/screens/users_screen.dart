import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/widgets/sort_menu.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/form_validation_helpers.dart';
import '../../../core/utils/form_validators.dart';
import '../../../core/utils/phone_input.dart';
import '../../auth/providers/auth_provider.dart';
import '../../pms/widgets/pickers.dart';
import '../../pms/widgets/pms_widgets.dart';
import '../services/settings_apis.dart';
import '../utils/permissions.dart';
import '../utils/user_management.dart';
import 'settings_form_widgets.dart';

String _statusLabel(String? status) {
  switch (status) {
    case 'inactive':
      return 'Inactive';
    case 'suspended':
      return 'Suspended';
    case 'active':
      return 'Active';
    default:
      return '';
  }
}

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  static const _permission = 'user';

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
  String? get _selfId => context.read<AuthProvider>().user?.id;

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
      final api = context.read<SettingsApis>();
      final res = await api.users.list({
        'page': _page,
        'limit': 20,
        'search': _search,
        'sortBy': _sortBy,
        'sortOrder': _sortOrder,
      });
      if (!mounted) return;
      setState(() {
        _items = filterUsersForManagement(res.items);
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

  Future<List<OptionItem>> _loadRoles() async {
    final rows = await context.read<SettingsApis>().roles.listAll({
      'sortBy': 'name',
      'sortOrder': 'asc',
    });
    return mapToOptions(
      filterRolesForManagement(rows),
      labelOfRow: (r) => r['name']?.toString() ?? 'Role',
    );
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
    if (isEdit && !canManageUserRecord(row)) {
      showPmsSnack(
        context,
        'Super Admin user cannot be edited from User Management',
        error: true,
      );
      return;
    }
    if (isEdit && !_perms.can(_permission, 'update') && !_perms.isSuperAdmin) {
      showPmsSnack(context, 'No update permission', error: true);
      return;
    }
    if (!isEdit && !_perms.can(_permission, 'create') && !_perms.isSuperAdmin) {
      showPmsSnack(context, 'No create permission', error: true);
      return;
    }

    final nameCtrl = TextEditingController(text: row?['name']?.toString() ?? '');
    final phoneCtrl = TextEditingController(text: row?['phone']?.toString() ?? '');
    final emailCtrl = TextEditingController(text: row?['email']?.toString() ?? '');
    final passwordCtrl = TextEditingController();
    String? roleId = refId(row?['role']);
    String roleLabel = row?['role'] is Map
        ? (row!['role']['name']?.toString() ?? '')
        : '';
    var siteIds = idsFromRefs(row?['sites']);
    final rawStatus = row?['status']?.toString();
    var status = rawStatus == 'inactive' || rawStatus == 'suspended'
        ? rawStatus!
        : 'active';

    List<OptionItem> roleOptions = const [];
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
              Future.wait([_loadRoles(), _loadSites()]).then((lists) {
                if (!ctx.mounted) return;
                setLocal(() {
                  roleOptions = lists[0];
                  siteOptions = lists[1];
                  if (roleId != null && roleId!.isNotEmpty && roleLabel.isEmpty) {
                    final match = roleOptions.where((o) => o.value == roleId);
                    if (match.isNotEmpty) roleLabel = match.first.label;
                  }
                });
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
                      isEdit ? 'Edit User' : 'Add User',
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
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      decoration: InputDecoration(
                        labelText: 'Email *',
                        errorText: fieldErrors['email'],
                      ),
                      onChanged: (_) => setLocal(() {
                        fieldErrors.set(
                          'email',
                          FormValidators.email(emailCtrl.text),
                        );
                      }),
                    ),
                    const SizedBox(height: 8),
                    PasswordTextField(
                      controller: passwordCtrl,
                      labelText: isEdit ? 'Password (optional)' : 'Password *',
                      errorText: fieldErrors['password'],
                      validateStrength: true,
                    ),
                    const SizedBox(height: 8),
                    PickerField(
                      label: 'Role',
                      required: true,
                      valueLabel: roleLabel,
                      errorText: fieldErrors['role'],
                      onTap: () async {
                        final picked = await showOptionPicker(
                          context,
                          title: 'Select role',
                          options: roleOptions,
                          selected: roleId,
                        );
                        if (picked == null) return;
                        setLocal(() {
                          roleId = picked.value;
                          roleLabel = picked.label;
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    MultiSelectField(
                      label: 'Sites',
                      options: siteOptions,
                      selectedIds: siteIds,
                      onChanged: (ids) => setLocal(() => siteIds = ids),
                    ),
                    const SizedBox(height: 8),
                    PickerField(
                      label: 'Status',
                      required: true,
                      valueLabel: status == 'inactive'
                          ? 'Inactive'
                          : status == 'suspended'
                              ? 'Suspended'
                              : 'Active',
                      onTap: () async {
                        final picked = await showOptionPicker(
                          context,
                          title: 'User status',
                          options: const [
                            OptionItem(value: 'active', label: 'Active'),
                            OptionItem(value: 'inactive', label: 'Inactive'),
                            OptionItem(value: 'suspended', label: 'Suspended'),
                          ],
                          selected: status,
                        );
                        if (picked == null) return;
                        setLocal(() => status = picked.value);
                      },
                    ),
                    FilledButton(
                      onPressed: () async {
                        fieldErrors.clear();
                        fieldErrors.set('name', requiredText(nameCtrl.text, 'Name'));
                        fieldErrors.set(
                          'phone',
                          FormValidators.indiaPhone(phoneCtrl.text, 'Phone number'),
                        );
                        fieldErrors.set(
                          'email',
                          FormValidators.email(emailCtrl.text),
                        );
                        if (!isEdit) {
                          fieldErrors.set('password', FormValidators.strongPassword(passwordCtrl.text));
                        } else if (passwordCtrl.text.trim().isNotEmpty) {
                          fieldErrors.set('password', FormValidators.strongPassword(passwordCtrl.text));
                        }
                        fieldErrors.set('role', requiredSelection(roleId, 'Role'));
                        if (fieldErrors.hasErrors) {
                          setLocal(() {});
                          showPmsSnack(context, fieldErrors.messages.first, error: true);
                          return;
                        }
                        final payload = <String, dynamic>{
                          'name': nameCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
                          'email': emailCtrl.text.trim().toLowerCase(),
                          'role': roleId,
                          'sites': siteIds,
                          'status': status,
                        };
                        final pwd = passwordCtrl.text;
                        if (!isEdit) {
                          payload['password'] = pwd;
                        } else if (pwd.trim().isNotEmpty) {
                          payload['password'] = pwd;
                        }
                        try {
                          final api = context.read<SettingsApis>().users;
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
      phoneCtrl.dispose();
      emailCtrl.dispose();
      passwordCtrl.dispose();
    });
    if (saved == true && mounted) {
      showPmsSnack(context, isEdit ? 'User updated' : 'User created');
      _load();
    }
  }

  Future<void> _delete(Map<String, dynamic> row) async {
    if (!canManageUserRecord(row)) {
      showPmsSnack(
        context,
        'Super Admin user cannot be deleted from User Management',
        error: true,
      );
      return;
    }
    if (!_perms.can(_permission, 'delete') && !_perms.isSuperAdmin) {
      showPmsSnack(context, 'No delete permission', error: true);
      return;
    }
    final id = idOf(row);
    if (id != null && _selfId != null && id == _selfId) {
      showPmsSnack(context, 'You cannot delete your own account', error: true);
      return;
    }
    final ok = await confirmAction(
      context,
      title: 'Delete user',
      message: 'Delete "${row['name'] ?? 'user'}"?',
      confirmLabel: 'Delete',
    );
    if (!ok) return;
    try {
      await context.read<SettingsApis>().users.delete(id!);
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
        title: const Text('Users'),
        actions: [
          SortMenuButton(
            choices: nameSortChoices('name', 'Name'),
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
                      ? EmptyListBody(message: 'No users found')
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
                            final roleName = labelOf(
                              row['role'] ?? row['roleName'],
                              fallback: '',
                            );
                            final isSelf =
                                idOf(row) != null && idOf(row) == _selfId;
                            return Card(
                              child: ListTile(
                                title: Text(row['name']?.toString() ?? 'User'),
                                subtitle: Text(
                                  [
                                    row['email']?.toString() ?? '',
                                    if (roleName != null && roleName.isNotEmpty)
                                      roleName,
                                    _statusLabel(row['status']?.toString()),
                                  ].where((e) => e.isNotEmpty).join(' · '),
                                ),
                                trailing: canManageUserRecord(row)
                                    ? PopupMenuButton<String>(
                                        onSelected: (v) {
                                          if (v == 'edit') _openForm(row: row);
                                          if (v == 'delete') _delete(row);
                                        },
                                        itemBuilder: (_) => [
                                          if (_perms.can(
                                                  _permission, 'update') ||
                                              _perms.isSuperAdmin)
                                            const PopupMenuItem(
                                              value: 'edit',
                                              child: Text('Edit'),
                                            ),
                                          if ((!isSelf) &&
                                              (_perms.can(
                                                      _permission, 'delete') ||
                                                  _perms.isSuperAdmin))
                                            const PopupMenuItem(
                                              value: 'delete',
                                              child: Text(
                                                'Delete',
                                                style: TextStyle(
                                                    color: AppTheme.danger),
                                              ),
                                            ),
                                        ],
                                      )
                                    : null,
                                onTap: canManageUserRecord(row)
                                    ? () => _openForm(row: row)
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
