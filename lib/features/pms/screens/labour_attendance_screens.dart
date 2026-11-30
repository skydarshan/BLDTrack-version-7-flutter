import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
// ignore_for_file: use_build_context_synchronously
import '../../../core/network/api_helpers.dart';
import '../../../core/org/org_modules.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/modern_widgets.dart';
import '../../../core/widgets/motion.dart';
import '../../org/org_session.dart';
import '../../settings/services/settings_apis.dart';
import '../services/pms_services.dart';
import '../utils/dpr_format.dart';
import '../utils/labour_attendance_utils.dart';
import '../utils/site_options.dart';
import '../widgets/pickers.dart';
import '../widgets/pms_widgets.dart';

class LabourAttendanceListScreen extends StatefulWidget {
  const LabourAttendanceListScreen({super.key});

  @override
  State<LabourAttendanceListScreen> createState() => _LabourAttendanceListScreenState();
}

class _LabourAttendanceListScreenState extends State<LabourAttendanceListScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  int _page = 1;
  bool _hasMore = false;
  List<OptionItem> _sites = const [];
  String? _siteId;
  String _siteLabel = 'All sites';
  String? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap() async {
    try {
      _sites = await loadSiteOptions(context);
    } catch (_) {}
    if (_sites.length == 1) {
      _siteId = _sites.first.value;
      _siteLabel = _sites.first.label;
    }
    final open = GoRouterState.of(context).uri.queryParameters['open'];
    await _load(reset: true);
    if (open != null && open.isNotEmpty && mounted) {
      await context.push('/pms/attendance/$open');
      if (mounted) _load(reset: true);
    }
  }

  Future<void> _load({bool reset = false}) async {
    if (!canLabourAttendance(context, 'read')) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (reset) {
      _page = 1;
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await context.read<PmsServices>().labour.listAttendance({
        'page': _page,
        'limit': 20,
        'site': _siteId,
        'status': _status,
        'sortBy': 'attendance_date',
        'sortOrder': 'desc',
      });
      if (!mounted) return;
      setState(() {
        _items = reset ? res.items : [..._items, ...res.items];
        _hasMore = attendanceHasNextPage(res.pagination, _page);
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

  Future<void> _pickStatus() async {
    const options = [
      OptionItem(value: '', label: 'All statuses'),
      OptionItem(value: 'draft', label: 'Draft'),
      OptionItem(value: 'pending', label: 'Pending approval'),
      OptionItem(value: 'approved', label: 'Approved'),
      OptionItem(value: 'revision_requested', label: 'Sent back'),
    ];
    final picked = await showOptionPicker(
      context,
      title: 'Status',
      options: options,
      selected: _status ?? '',
    );
    if (picked == null) return;
    setState(() => _status = picked.value.isEmpty ? null : picked.value);
    await _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    final org = context.watch<OrgSession>();
    if (!orgHasModule(org.organization, 'project_management', 'attendance')) {
      return const Scaffold(
        appBar: ModernAppBar(title: 'Site attendance'),
        body: EmptyState(message: 'Attendance is not enabled for this organization.'),
      );
    }
    if (!canLabourAttendance(context, 'read') && !canLabourAttendance(context, 'create')) {
      return const Scaffold(
        appBar: ModernAppBar(title: 'Site attendance'),
        body: EmptyState(message: 'You do not have permission to view attendance sheets.'),
      );
    }

    return Scaffold(
      appBar: ModernAppBar(
        title: 'Site attendance',
        actions: [
          if (canAccessLabourAttendanceApprovals(context))
            PressScale(
              child: IconButton(
                tooltip: 'Approvals',
                onPressed: () => context.push('/pms/attendance/approvals'),
                icon: const Icon(Icons.fact_check_rounded),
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
          PressScale(
            child: IconButton(
              tooltip: 'Status filter',
              onPressed: _pickStatus,
              icon: const Icon(Icons.filter_list_rounded),
            ),
          ),
        ],
      ),
      floatingActionButton: canLabourAttendance(context, 'create')
          ? FloatingActionButton(
              onPressed: () async {
                final changed = await context.push('/pms/attendance/new');
                if (changed == true && mounted) _load(reset: true);
              },
              child: const Icon(Icons.add),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: _loading && _items.isEmpty
            ? const CenteredScrollLoader()
            : CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (_error != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: ErrorBanner(message: _error!, onRetry: () => _load(reset: true)),
                      ),
                    ),
                  if (_items.isEmpty && !_loading)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: EmptyState(message: 'No attendance sheets for these filters.'),
                    )
                  else
                    SliverPadding(
                      padding: AppTheme.pagePadding,
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, i) {
                            final row = _items[i];
                            final id = idOf(row);
                            final headcount = row['headcount_total'] ?? row['total_headcount'];
                            return PressScale(
                              enabled: id != null,
                              child: ModernListCard(
                                title: formatDprDate(row['attendance_date']),
                                subtitle: [
                                  dprSiteLabel(row['site']),
                                  attendanceStatusLabel(row['status']?.toString()),
                                  if (headcount != null) '$headcount workers',
                                ].join(' · '),
                                icon: Icons.groups_rounded,
                                color: AppTheme.colorAt(i),
                                trailing: StatusChip(status: row['status']?.toString()),
                                onTap: id == null
                                    ? null
                                    : () async {
                                        final changed = await context.push('/pms/attendance/$id');
                                        if (changed == true && mounted) _load(reset: true);
                                      },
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
                ],
              ),
      ),
    );
  }
}

class LabourAttendanceEditorScreen extends StatefulWidget {
  const LabourAttendanceEditorScreen({super.key, this.sheetId});

  final String? sheetId;

  @override
  State<LabourAttendanceEditorScreen> createState() => _LabourAttendanceEditorScreenState();
}

class _LabourAttendanceEditorScreenState extends State<LabourAttendanceEditorScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _sheetId;
  String _status = 'draft';
  String? _siteId;
  String _siteLabel = 'Select site';
  DateTime _date = DateTime.now();
  List<OptionItem> _sites = const [];
  List<Map<String, dynamic>> _lines = [emptyAttendanceLine()];
  final _remarks = TextEditingController();

  bool get _isNew => _sheetId == null;

  bool get _editable =>
      _status == 'draft' || _status == 'revision_requested' || _isNew;

  @override
  void initState() {
    super.initState();
    _sheetId = widget.sheetId;
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      _sites = await loadSiteOptions(context);
    } catch (_) {}
    if (_sheetId != null) {
      await _loadSheet();
    } else {
      if (_sites.length == 1) {
        _siteId = _sites.first.value;
        _siteLabel = _sites.first.label;
      }
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadSheet() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final sheet = await context.read<PmsServices>().labour.getAttendance(_sheetId!);
      final lines = attendanceSheetToForm(sheet);
      if (!mounted) return;
      setState(() {
        _status = sheet['status']?.toString() ?? 'draft';
        _siteId = idOf(sheet['site']);
        _siteLabel = dprSiteLabel(sheet['site']);
        _date = parseApiDate(sheet['attendance_date']) ?? DateTime.now();
        _lines = lines.isEmpty ? [emptyAttendanceLine()] : lines;
        _remarks.text = sheet['remarks']?.toString() ?? '';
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

  Map<String, dynamic> _payload() => {
        'site': _siteId,
        'attendance_date': apiDay(_date),
        'lines': sheetLinesToPayload(_lines),
        if (_remarks.text.trim().isNotEmpty) 'remarks': _remarks.text.trim(),
      };

  Future<void> _save() async {
    if (_siteId == null || _siteId!.isEmpty) {
      showPmsSnack(context, 'Select a site', error: true);
      return;
    }
    if (sheetLinesToPayload(_lines).isEmpty) {
      showPmsSnack(context, 'Add at least one labour line with headcount', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final api = context.read<PmsServices>().labour;
      if (_sheetId == null) {
        final saved = await api.createAttendance(_payload());
        _sheetId = idOf(saved);
      } else if (canLabourAttendance(context, 'update')) {
        await api.updateAttendance(_sheetId!, _payload());
      } else {
        throw ApiException(message: 'You cannot update this sheet.');
      }
      if (!mounted) return;
      showPmsSnack(context, 'Attendance saved');
      context.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (_sheetId == null) {
      await _save();
      return;
    }
    if (!canLabourAttendance(context, 'submit')) return;
    setState(() => _busy = true);
    try {
      await context.read<PmsServices>().labour.submitAttendance(
        _sheetId!,
        data: _payload(),
      );
      if (!mounted) return;
      showPmsSnack(context, 'Submitted for approval');
      context.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editLine(int index) async {
    final row = Map<String, dynamic>.from(_lines[index]);
    final tradeCtrl = TextEditingController(text: row['trade']?.toString() ?? '');
    final contractorCtrl = TextEditingController(text: row['contractor_name']?.toString() ?? '');
    final headcountCtrl = TextEditingController(text: row['headcount']?.toString() ?? '');
    final remarksCtrl = TextEditingController(text: row['remarks']?.toString() ?? '');
    var category = row['category']?.toString() ?? 'unskilled';
    var contractorId = row['contractor']?.toString() ?? '';
    var projectId = row['project']?.toString() ?? '';
    var projectLabel = row['project_label']?.toString() ?? '';

    List<OptionItem> contractors = const [];
    List<OptionItem> trades = const [];
    List<OptionItem> projects = const [];
    try {
      final settings = context.read<SettingsApis>();
      final labour = context.read<PmsServices>().labour;
      final contractorRows = await settings.contractors.listAll({'limit': 100});
      contractors = contractorRows
          .map((c) => OptionItem(value: idOf(c) ?? '', label: labelOf(c)))
          .where((o) => o.value.isNotEmpty)
          .toList();
      final tradeRes = await labour.listTrades({'limit': 100, 'page': 1});
      trades = tradeRes.items
          .map((t) => OptionItem(
                value: t['name']?.toString() ?? labelOf(t),
                label: t['name']?.toString() ?? labelOf(t),
              ))
          .where((o) => o.value.isNotEmpty)
          .toList();
      if (_siteId != null && _siteId!.isNotEmpty) {
        final projectRes = await context.read<PmsServices>().projects.list({
          'site': _siteId,
          'limit': 100,
          'page': 1,
        });
        projects = projectRes.items
            .map((p) => OptionItem(
                  value: idOf(p) ?? '',
                  label: p['project_name']?.toString() ?? labelOf(p),
                ))
            .where((o) => o.value.isNotEmpty)
            .toList();
      }
    } catch (_) {}

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Labour line', style: AppTheme.titleMedium),
                    const SizedBox(height: 8),
                    if (projects.isNotEmpty)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Project'),
                        subtitle: Text(projectLabel.isEmpty ? 'Optional' : projectLabel),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () async {
                          final picked = await showOptionPicker(
                            ctx,
                            title: 'Project',
                            options: [
                              const OptionItem(value: '', label: 'None'),
                              ...projects,
                            ],
                            selected: projectId,
                          );
                          if (picked == null) return;
                          setLocal(() {
                            projectId = picked.value;
                            projectLabel = picked.value.isEmpty ? '' : picked.label;
                          });
                        },
                      ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Trade'),
                      subtitle: Text(
                        tradeCtrl.text.trim().isEmpty ? 'Select or type a trade' : tradeCtrl.text,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: trades.isEmpty
                          ? null
                          : () async {
                              final picked = await showOptionPicker(
                                ctx,
                                title: 'Trade',
                                options: trades,
                                selected: tradeCtrl.text,
                              );
                              if (picked == null) return;
                              setLocal(() => tradeCtrl.text = picked.value);
                            },
                    ),
                    TextField(
                      controller: tradeCtrl,
                      decoration: const InputDecoration(labelText: 'Trade name'),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Contractor'),
                      subtitle: Text(
                        contractorCtrl.text.trim().isEmpty
                            ? 'Select or type a contractor'
                            : contractorCtrl.text,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: contractors.isEmpty
                          ? null
                          : () async {
                              final picked = await showOptionPicker(
                                ctx,
                                title: 'Contractor',
                                options: contractors,
                                selected: contractorId,
                              );
                              if (picked == null) return;
                              setLocal(() {
                                contractorId = picked.value;
                                contractorCtrl.text = picked.label;
                              });
                            },
                    ),
                    TextField(
                      controller: contractorCtrl,
                      decoration: const InputDecoration(labelText: 'Contractor name'),
                    ),
                    TextField(
                      controller: headcountCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(labelText: 'Headcount *'),
                    ),
                    DropdownButtonFormField<String>(
                      // Controlled field inside StatefulBuilder; `value` is required.
                      // ignore: deprecated_member_use
                      value: category,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: const [
                        DropdownMenuItem(value: 'unskilled', child: Text('Unskilled')),
                        DropdownMenuItem(value: 'skilled', child: Text('Skilled')),
                        DropdownMenuItem(value: 'semi_skilled', child: Text('Semi-skilled')),
                        DropdownMenuItem(value: 'supervisor', child: Text('Supervisor')),
                      ],
                      onChanged: (v) => setLocal(() => category = v ?? 'unskilled'),
                    ),
                    TextField(
                      controller: remarksCtrl,
                      decoration: const InputDecoration(labelText: 'Remarks'),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (saved == true) {
      setState(() {
        _lines[index] = {
          ...row,
          'project': projectId,
          'project_label': projectLabel,
          'trade': tradeCtrl.text.trim(),
          'contractor': contractorId,
          'contractor_name': contractorCtrl.text.trim(),
          'headcount': headcountCtrl.text.trim(),
          'category': category,
          'remarks': remarksCtrl.text.trim(),
        };
      });
    }
    tradeCtrl.dispose();
    contractorCtrl.dispose();
    headcountCtrl.dispose();
    remarksCtrl.dispose();
  }

  Future<void> _pickSite() async {
    if (!_isNew) return;
    final picked = await showOptionPicker(
      context,
      title: 'Site',
      options: _sites,
      selected: _siteId ?? '',
    );
    if (picked == null) return;
    setState(() {
      _siteId = picked.value;
      _siteLabel = picked.label;
    });
  }

  Future<void> _pickDate() async {
    if (!_editable || !_isNew) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      lastDate: DateTime.now(),
      firstDate: DateTime(2020),
    );
    if (picked != null) setState(() => _date = picked);
  }

  @override
  Widget build(BuildContext context) {
    final title = _isNew ? 'New attendance' : 'Attendance sheet';
    if (_loading) {
      return Scaffold(
        appBar: ModernAppBar(title: title),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: ModernAppBar(
        title: title,
        actions: [
          if (!_isNew) StatusChip(status: _status),
        ],
      ),
      body: _error != null
          ? Center(child: ErrorBanner(message: _error!, onRetry: _loadSheet))
          : ListView(
              padding: AppTheme.pagePadding,
              children: [
                ModernListCard(
                  title: _siteLabel,
                  subtitle: formatCalendarDate(_date),
                  icon: Icons.apartment_rounded,
                  color: AppTheme.brand,
                  onTap: _editable ? _pickSite : null,
                ),
                const SizedBox(height: 8),
                if (_editable && _isNew)
                  PressScale(
                    child: OutlinedButton.icon(
                      onPressed: _pickDate,
                      icon: const Icon(Icons.event_rounded),
                      label: Text(formatCalendarDate(_date)),
                    ),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('Lines', style: AppTheme.titleSmall),
                    const Spacer(),
                    Text(
                      '${totalAttendanceHeadcount(_lines)} workers',
                      style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                    ),
                  ],
                ),
                for (var i = 0; i < _lines.length; i++) ...[
                  PressScale(
                    child: ModernListCard(
                      title: (_lines[i]['trade']?.toString() ?? '').isNotEmpty
                          ? _lines[i]['trade']!.toString()
                          : 'Line ${i + 1}',
                      subtitle: [
                        if ((_lines[i]['contractor_name']?.toString() ?? '').isNotEmpty)
                          _lines[i]['contractor_name']!.toString(),
                        if ((_lines[i]['headcount']?.toString() ?? '').isNotEmpty)
                          '${_lines[i]['headcount']} workers',
                        _lines[i]['category']?.toString() ?? '',
                      ].where((e) => e.isNotEmpty).join(' · '),
                      icon: Icons.engineering_rounded,
                      color: AppTheme.colorAt(i),
                      onTap: _editable ? () => _editLine(i) : null,
                    ),
                  ),
                ],
                if (_editable) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _lines.add(emptyAttendanceLine())),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add line'),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _remarks,
                  enabled: _editable,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Remarks',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 80),
              ],
            ),
      bottomNavigationBar: _editable
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(
                  children: [
                    if (canLabourAttendance(context, 'create') ||
                        canLabourAttendance(context, 'update'))
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy ? null : _save,
                          child: const Text('Save draft'),
                        ),
                      ),
                    const SizedBox(width: 8),
                    if (canLabourAttendance(context, 'submit'))
                      Expanded(
                        child: FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Text('Submit'),
                        ),
                      ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}

class LabourAttendanceApprovalsScreen extends StatefulWidget {
  const LabourAttendanceApprovalsScreen({super.key});

  @override
  State<LabourAttendanceApprovalsScreen> createState() =>
      _LabourAttendanceApprovalsScreenState();
}

class _LabourAttendanceApprovalsScreenState extends State<LabourAttendanceApprovalsScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  int _page = 1;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(reset: true));
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _page = 1;
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await context.read<PmsServices>().labour.pendingApprovals({
        'page': _page,
        'limit': 20,
      });
      if (!mounted) return;
      setState(() {
        _items = reset ? res.items : [..._items, ...res.items];
        _hasMore = attendanceHasNextPage(res.pagination, _page);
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

  Future<void> _approve(Map<String, dynamic> row) async {
    final id = idOf(row);
    if (id == null || !canActOnLabourAttendanceApproval(context, row)) return;
    final remarksCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Approve attendance'),
        content: TextField(
          controller: remarksCtrl,
          decoration: const InputDecoration(labelText: 'Remarks (optional)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await context.read<PmsServices>().labour.approveAttendance(
        id,
        data: remarksCtrl.text.trim().isNotEmpty
            ? {'remarks': remarksCtrl.text.trim()}
            : const {},
      );
      showPmsSnack(context, 'Attendance approved');
      _load(reset: true);
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      remarksCtrl.dispose();
    }
  }

  Future<void> _decline(Map<String, dynamic> row) async {
    final id = idOf(row);
    if (id == null) return;
    final remarksCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send back'),
        content: TextField(
          controller: remarksCtrl,
          decoration: const InputDecoration(labelText: 'What needs fixing? *'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send back'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (remarksCtrl.text.trim().isEmpty) {
      showPmsSnack(context, 'Remarks are required', error: true);
      remarksCtrl.dispose();
      return;
    }
    try {
      await context.read<PmsServices>().labour.declineAttendance(
        id,
        {'remarks': remarksCtrl.text.trim()},
      );
      showPmsSnack(context, 'Sent back for revision');
      _load(reset: true);
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      remarksCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!canAccessLabourAttendanceApprovals(context)) {
      return const Scaffold(
        appBar: ModernAppBar(title: 'Attendance approvals'),
        body: EmptyState(
          message: 'Your role is not set as an attendance approver in organization settings.',
        ),
      );
    }

    return Scaffold(
      appBar: const ModernAppBar(title: 'Attendance approvals'),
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
                    const EmptyState(message: 'No attendance sheets waiting on you.'),
                  for (var i = 0; i < _items.length; i++)
                    ModernListCard(
                      title: formatDprDate(_items[i]['attendance_date']),
                      subtitle: [
                        dprSiteLabel(_items[i]['site']),
                        personName(_items[i]['prepared_by'] ?? _items[i]['submitted_by']),
                      ].join(' · '),
                      icon: Icons.groups_rounded,
                      color: AppTheme.colorAt(i),
                      onTap: () async {
                        final id = idOf(_items[i]);
                        if (id != null) await context.push('/pms/attendance/$id');
                      },
                      trailing: canActOnLabourAttendanceApproval(context, _items[i])
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Approve',
                                  onPressed: () => _approve(_items[i]),
                                  icon: const Icon(Icons.check_circle_outline),
                                ),
                                IconButton(
                                  tooltip: 'Send back',
                                  onPressed: () => _decline(_items[i]),
                                  icon: const Icon(Icons.undo_rounded),
                                ),
                              ],
                            )
                          : null,
                    ),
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