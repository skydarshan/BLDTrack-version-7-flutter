import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/org/org_modules.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/modern_widgets.dart';
import '../../../core/widgets/motion.dart';
import '../../org/org_session.dart';
import '../services/pms_services.dart';
import '../utils/documents_utils.dart';
import '../utils/dpr_format.dart';
import '../utils/labour_attendance_utils.dart';
import '../utils/mobile_tab_access.dart';
import '../utils/site_options.dart';
import '../widgets/pickers.dart';
import '../widgets/pms_widgets.dart';

String documentStatusLabel(String? status) =>
    documentStatusLabels[status] ?? statusLabel(status);

/// Documents browser — mobile layout aligned with web `DocumentsPage.jsx`.
class DocumentsBrowserScreen extends StatefulWidget {
  const DocumentsBrowserScreen({super.key});

  @override
  State<DocumentsBrowserScreen> createState() => _DocumentsBrowserScreenState();
}

class _DocumentsBrowserScreenState extends State<DocumentsBrowserScreen> {
  DocumentScope _scope = const DocumentScope(type: 'organisation');
  String _scopeCaption = 'Organisation-wide';
  String? _projectSiteId;
  List<OptionItem> _sites = const [];
  List<Map<String, dynamic>> _projects = const [];

  List<Map<String, dynamic>> _tree = const [];
  final Set<String> _collapsedRoots = {};
  String _selectedFolder = 'all';

  bool _treeLoading = true;
  bool _listLoading = true;
  bool _uploading = false;
  bool _applyingTemplate = false;
  String? _error;

  List<Map<String, dynamic>> _docs = const [];
  Map<String, dynamic>? _pagination;
  int _page = 1;
  static const _pageSize = 20;

  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  Timer? _searchDebounce;
  bool _searchInside = false;
  String _kind = '';
  String _status = '';
  String _expiryFilter = '';
  bool _sheetsView = false;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      final next = _searchCtrl.text.trim();
      if (next == _searchQuery) return;
      setState(() => _searchQuery = next);
      _loadDocs(reset: true);
    });
  }

  String? _projectSiteIdOf(Map<String, dynamic> project) {
    final site = project['site'];
    if (site is Map) return idOf(site);
    return site?.toString();
  }

  Future<void> _bootstrap() async {
    try {
      _sites = await loadSiteOptions(context);
      if (!mounted) return;
      final projects = await context.read<PmsServices>().projects.list({
        'limit': 100,
        'page': 1,
        'sortBy': 'project_name',
        'sortOrder': 'asc',
      });
      if (!mounted) return;
      _projects = projects.items;
    } catch (_) {}

    if (!mounted) return;
    final query = GoRouterState.of(context).uri.queryParameters;
    final scopeRaw = query['scope'];
    if (scopeRaw != null && scopeRaw.isNotEmpty) {
      if (scopeRaw == 'site' && query['id'] != null) {
        _scope = DocumentScope(type: 'site', id: query['id']);
      } else if (scopeRaw == 'project' && query['id'] != null) {
        _scope = DocumentScope(type: 'project', id: query['id']);
      } else {
        _scope = parseDocumentScope(scopeRaw);
      }
    }
    _syncScopeCaption();
    if (_scope.isProject && _scope.id != null) {
      for (final project in _projects) {
        if (idOf(project) == _scope.id) {
          _projectSiteId = _projectSiteIdOf(project);
          break;
        }
      }
    }
    if (query['view'] == 'sheets') _sheetsView = true;
    if (mounted) setState(() {});
    await _loadFolders();
    final open = query['open'];
    if (open != null && open.isNotEmpty && mounted) {
      await context.push('/pms/documents/$open');
    }
  }

  void _syncScopeCaption() {
    if (_scope.isProject && _scope.id != null) {
      final project = _projects.firstWhere(
        (p) => idOf(p) == _scope.id,
        orElse: () => const {},
      );
      _scopeCaption = project['project_name']?.toString() ?? 'Project';
      return;
    }
    if (_scope.isSite && _scope.id != null) {
      final site = _sites.firstWhere(
        (s) => s.value == _scope.id,
        orElse: () => const OptionItem(value: '', label: 'Site'),
      );
      _scopeCaption = site.label;
      return;
    }
    _scopeCaption = 'Organisation-wide';
  }

  List<Map<String, dynamic>> get _projectsForSite {
    if (_projectSiteId == null || _projectSiteId!.isEmpty) return _projects;
    return _projects
        .where((p) => _projectSiteIdOf(p) == _projectSiteId)
        .toList();
  }

  String get _folderTitle {
    if (_selectedFolder == 'all') return 'All documents';
    if (_selectedFolder == 'none') return 'Not in a folder';
    return _findFolderName(_tree, _selectedFolder) ?? 'Folder';
  }

  String? _findFolderName(List<Map<String, dynamic>> nodes, String id) {
        for (final node in nodes) {
      if (idOf(node) == id) return node['name']?.toString();
          final kids = node['children'];
      if (kids is List) {
        final found = _findFolderName(asMapList(kids), id);
        if (found != null) return found;
      }
    }
    return null;
  }

  int? get _totalCount => (_pagination?['totalCount'] as num?)?.toInt();

  Future<void> _loadFolders() async {
    setState(() => _treeLoading = true);
    try {
      final res = await context
          .read<PmsServices>()
          .documents
          .folders(documentFolderQuery(_scope));
      if (!mounted) return;
      setState(() {
        _tree = res.tree.isNotEmpty ? res.tree : res.folders;
        _treeLoading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _tree = const [];
        _treeLoading = false;
      });
      showPmsSnack(context, 'Could not load folders', error: true);
    }
    await _loadDocs(reset: true);
  }

  Future<void> _loadDocs({bool reset = false}) async {
    if (!canViewDocumentsDesk(context)) {
      if (mounted) {
        setState(() {
          _listLoading = false;
          _docs = const [];
        });
      }
      return;
    }
    if (reset) {
      _page = 1;
      setState(() {
        _listLoading = true;
        _error = null;
      });
    }
    try {
      final expirySoon = _expiryFilter == 'soon';
      final expired = _expiryFilter == 'expired';
      final query = documentListQuery(
        _scope,
        _selectedFolder,
        q: _searchQuery,
        kind: _kind,
        status: _status,
        page: _page,
        limit: _pageSize,
        expired: expired,
        expiringWithinDays: expirySoon ? 30 : null,
      );
      final api = context.read<PmsServices>().documents;
      final res = _searchInside && _searchQuery.isNotEmpty
          ? await api.search(query)
          : await api.list(query);
      if (!mounted) return;
      setState(() {
        _docs = res.items;
        _pagination = res.pagination;
        _listLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _docs = const [];
        _pagination = null;
        _listLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load documents. Pull down to retry.';
        _docs = const [];
        _pagination = null;
        _listLoading = false;
      });
    }
  }

  Future<void> _refreshAll() async {
    await _loadFolders();
  }

  Future<void> _changeScopeLevel(String level) async {
    if (level == 'organisation') {
      setState(() {
        _scope = const DocumentScope(type: 'organisation');
        _projectSiteId = null;
        _selectedFolder = 'all';
        _syncScopeCaption();
      });
      await _loadFolders();
      return;
    }
    if (level == 'site') {
      if (_sites.isEmpty) return;
      final site = _sites.first;
      setState(() {
        _scope = DocumentScope(type: 'site', id: site.value);
        _projectSiteId = null;
        _selectedFolder = 'all';
        _syncScopeCaption();
      });
      await _loadFolders();
      return;
    }
    if (_sites.isEmpty || _projects.isEmpty) return;
    OptionItem siteWithProject = _sites.first;
    for (final s in _sites) {
      if (_projects.any((p) => _projectSiteIdOf(p) == s.value)) {
        siteWithProject = s;
        break;
      }
    }
    final siteId = siteWithProject.value;
    final project = _projects.firstWhere(
      (p) => _projectSiteIdOf(p) == siteId,
      orElse: () => _projects.first,
    );
    setState(() {
      _projectSiteId = siteId;
      _scope = DocumentScope(type: 'project', id: idOf(project));
      _selectedFolder = 'all';
      _syncScopeCaption();
    });
    await _loadFolders();
  }

  Future<void> _pickSiteScope() async {
    final picked = await showOptionPicker(
        context,
        title: 'Site',
        options: _sites,
      selected: _scope.id,
    );
    if (picked == null) return;
    setState(() {
      _scope = DocumentScope(type: 'site', id: picked.value);
      _projectSiteId = null;
      _selectedFolder = 'all';
      _syncScopeCaption();
    });
    await _loadFolders();
  }

  Future<void> _pickProjectSite() async {
    final picked = await showOptionPicker(
        context,
      title: 'Site for project documents',
      options: _sites,
      selected: _projectSiteId,
    );
    if (picked == null) return;
    final project = _projectsForSite.isNotEmpty
        ? _projectsForSite.first
        : _projects.firstWhere(
            (p) => _projectSiteIdOf(p) == picked.value,
            orElse: () => const {},
          );
    setState(() {
      _projectSiteId = picked.value;
      if (project.isNotEmpty) {
        _scope = DocumentScope(type: 'project', id: idOf(project));
      }
      _selectedFolder = 'all';
      _syncScopeCaption();
    });
    await _loadFolders();
  }

  Future<void> _pickProject() async {
    final options = _projectsForSite
        .map((p) => OptionItem(
              value: idOf(p) ?? '',
              label: p['project_name']?.toString() ?? labelOf(p),
            ))
        .where((o) => o.value.isNotEmpty)
        .toList();
    if (options.isEmpty) {
      showPmsSnack(context, 'No projects on this site', error: true);
      return;
    }
    final picked = await showOptionPicker(
      context,
      title: 'Project',
      options: options,
      selected: _scope.id,
    );
    if (picked == null) return;
    setState(() {
      _scope = DocumentScope(type: 'project', id: picked.value);
      _selectedFolder = 'all';
      _syncScopeCaption();
    });
    await _loadFolders();
  }

  Future<void> _applyTemplate() async {
    setState(() => _applyingTemplate = true);
    try {
      final res = await context
          .read<PmsServices>()
          .documents
          .applyFolderTemplate(documentTemplateTarget(_scope));
      final created = (res['created'] as num?)?.toInt() ?? 0;
      showPmsSnack(
        context,
        created > 0
            ? '$created standard folder${created == 1 ? '' : 's'} added'
            : 'Standard folders are already in place',
      );
      await _loadFolders();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _applyingTemplate = false);
    }
  }

  Future<void> _createFolder() async {
    if (!canCreateDocumentsDesk(context)) return;
    final nameCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New folder'),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: 'Folder name'),
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, nameCtrl.text.trim().isNotEmpty),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    final name = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (ok != true || name.isEmpty) return;
    try {
      final body = {...documentFolderPlacement(_scope), 'name': name};
      final created = await context.read<PmsServices>().documents.createFolder(body);
      showPmsSnack(context, 'Folder created');
      final folderId = idOf(created);
      if (folderId != null) {
        setState(() => _selectedFolder = folderId);
      }
      await _loadFolders();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    }
  }

  Future<void> _uploadDocument() async {
    if (!canCreateDocumentsDesk(context)) {
      showPmsSnack(context, 'You cannot upload documents', error: true);
      return;
    }
    final picked = await FilePicker.platform.pickFiles(withData: true, type: FileType.any);
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      showPmsSnack(context, 'Could not read the selected file', error: true);
      return;
    }
    setState(() => _uploading = true);
    try {
      final services = context.read<PmsServices>();
      final links = <String, dynamic>{};
      if (_scope.isSite) links['site'] = _scope.id;
      if (_scope.isProject) links['project'] = _scope.id;
      final uploaded = await services.uploads.uploadBytes(
        purpose: 'document',
        fileName: file.name,
        bytes: Uint8List.fromList(bytes),
        links: links.isEmpty ? null : links,
      );
      final uploadId = idOf(uploaded) ?? uploaded['upload_id']?.toString();
      if (uploadId == null || uploadId.isEmpty) {
        throw ApiException(message: 'Upload completed but no file id was returned');
      }
      final body = <String, dynamic>{
        'upload_id': uploadId,
        'name': file.name,
      };
      if (_selectedFolder != 'all' && _selectedFolder != 'none') {
        body['folder'] = _selectedFolder;
      }
      if (_scope.isSite) body['site'] = _scope.id;
      if (_scope.isProject) body['project'] = _scope.id;
      final created = await services.documents.create(body);
      if (!mounted) return;
      showPmsSnack(context, 'Document uploaded');
      final newId = idOf(created);
      await _loadDocs(reset: true);
      await _loadFolders();
      if (newId != null && mounted) {
        await context.push('/pms/documents/$newId');
      }
    } on ApiException catch (e) {
      if (mounted) showPmsSnack(context, e.message, error: true);
    } catch (e) {
      if (mounted) showPmsSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _showUnfiled() async {
    showPmsSnack(context, 'File attachment linking is available on web for now');
  }

  void _selectFolder(String id) {
    setState(() => _selectedFolder = id);
    _loadDocs(reset: true);
  }

  List<Map<String, dynamic>> get _drawingDocs =>
      _docs.where((d) => d['kind']?.toString() == 'drawing').toList();

  bool get _hasActiveFilters =>
      _searchQuery.isNotEmpty || _kind.isNotEmpty || _status.isNotEmpty;

  int get _totalPages {
    final raw = (_pagination?['totalPages'] as num?)?.toInt();
    if (raw == null || raw < 1) return 1;
    return raw > 9999 ? 9999 : raw;
  }

  @override
  Widget build(BuildContext context) {
    final org = context.watch<OrgSession>();
    final orgLoaded = org.organization != null;
    final deskEnabled = org.hasModule('project_management', 'documents') ||
        orgHasLegacyDocuments(org.organization);

    if (orgLoaded && !deskEnabled) {
      return const Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: ModernAppBar(title: 'Documents'),
        body: EmptyState(message: 'Documents module is not enabled.'),
      );
    }
    if (orgLoaded && !canViewDocumentsDesk(context)) {
      return const Scaffold(
        backgroundColor: AppTheme.surface,
        appBar: ModernAppBar(title: 'Documents'),
        body: EmptyState(message: 'You do not have permission to view documents.'),
      );
    }

    final canCreate = canCreateDocumentsDesk(context);
    final visibleDocs = _sheetsView ? _drawingDocs : _docs;

    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: ModernAppBar(
        title: 'Documents',
        actions: [
          if (canCreate)
            IconButton(
              tooltip: 'Upload',
              onPressed: _uploading ? null : _uploadDocument,
              icon: _uploading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.cloud_upload_outlined),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: AppTheme.accent,
        onRefresh: _refreshAll,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: AppTheme.pagePadding,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.folder_rounded, color: AppTheme.accent, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Documents', style: AppTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        'Drawings, approvals, contracts and reports, filed by organisation, site or project.',
                        style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (org.loading && !orgLoaded)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (canCreate) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _showUnfiled,
                    icon: const Icon(Icons.attach_file, size: 18),
                    label: const Text('File attachment'),
                  ),
                  FilledButton.icon(
                    onPressed: _uploading ? null : _uploadDocument,
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.accent),
                    icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                    label: Text(_uploading ? 'Uploading…' : 'Upload'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            _DocumentsToolbarCard(
                  scope: _scope,
                  scopeCaption: _scopeCaption,
                  sites: _sites,
                  projectsForSite: _projectsForSite,
                  projectSiteId: _projectSiteId,
                  searchCtrl: _searchCtrl,
                  searchInside: _searchInside,
                  kind: _kind,
                  status: _status,
                  expiryFilter: _expiryFilter,
                  onScopeLevel: _changeScopeLevel,
                  onPickSite: _pickSiteScope,
                  onPickProjectSite: _pickProjectSite,
                  onPickProject: _pickProject,
                  onSearchInside: (v) {
                    setState(() => _searchInside = v);
                    _loadDocs(reset: true);
                  },
                  onKind: (v) {
                    setState(() => _kind = v);
                    _loadDocs(reset: true);
                  },
                  onStatus: (v) {
                    setState(() => _status = v);
                    _loadDocs(reset: true);
                  },
                  onExpiry: (v) {
                    setState(() => _expiryFilter = v);
                    _loadDocs(reset: true);
                  },
                ),
            const SizedBox(height: 12),
            _buildFolderPanel(canCreate),
            const SizedBox(height: 12),
            _buildMainPanel(canCreate, visibleDocs),
          ],
        ),
      ),
    );
  }

  Widget _buildFolderPanel(bool canCreate) {
    return _DocSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'FOLDERS',
                style: AppTheme.labelMedium.copyWith(
                  color: AppTheme.muted,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              const Spacer(),
              if (canCreate)
                IconButton(
                  tooltip: 'New folder',
                  visualDensity: VisualDensity.compact,
                  onPressed: _createFolder,
                  icon: Icon(Icons.create_new_folder_outlined, color: AppTheme.accent, size: 22),
                ),
            ],
          ),
          if (_treeLoading && _tree.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            _DocumentFolderTree(
              tree: _tree,
              selected: _selectedFolder,
              collapsed: _collapsedRoots,
              onToggle: (id) {
                setState(() {
                  if (_collapsedRoots.contains(id)) {
                    _collapsedRoots.remove(id);
                  } else {
                    _collapsedRoots.add(id);
                  }
                });
              },
              onSelect: _selectFolder,
            ),
          if (canCreate) ...[
            const Divider(height: 24),
            if (!_treeLoading && _tree.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'No folders here yet. Start from the standard set or add your own.',
                  style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                ),
              ),
            OutlinedButton.icon(
              onPressed: _applyingTemplate ? null : _applyTemplate,
              icon: const Icon(Icons.grid_view_rounded, size: 18),
              label: Text(_applyingTemplate ? 'Adding…' : 'Add standard folders'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMainPanel(bool canCreate, List<Map<String, dynamic>> visibleDocs) {
    return _DocSurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_folderTitle, style: AppTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        [
                          _scopeCaption,
                          if (_totalCount != null)
                            '${_totalCount!} document${_totalCount == 1 ? '' : 's'}',
                        ].join(' · '),
                        style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
                _DocViewToggle(
                  sheetsView: _sheetsView,
                  onList: () => setState(() => _sheetsView = false),
                  onSheets: () {
                    setState(() {
                      _sheetsView = true;
                      if (_kind.isEmpty) _kind = 'drawing';
                    });
                    _loadDocs(reset: true);
                  },
                ),
                if (_listLoading)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: ErrorBanner(message: _error!, onRetry: () => _loadDocs(reset: true)),
            ),
          if (_listLoading && visibleDocs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (!_listLoading && visibleDocs.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
              child: Column(
                children: [
                  Icon(Icons.description_outlined, size: 48, color: AppTheme.muted.withValues(alpha: 0.6)),
                  const SizedBox(height: 12),
                  Text(
                    _sheetsView
                        ? 'No drawing sheets here'
                        : (_hasActiveFilters ? 'No documents match' : 'No documents yet'),
                    style: AppTheme.titleSmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _hasActiveFilters
                        ? 'Try another search or clear the filters.'
                        : canCreate
                            ? 'Upload files here; each one becomes a document with its own revision history.'
                            : 'Documents filed here will show up in this list.',
                    style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                    textAlign: TextAlign.center,
                  ),
                  if (canCreate && !_hasActiveFilters && !_sheetsView) ...[
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _uploading ? null : _uploadDocument,
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: const Text('Upload'),
                    ),
                  ],
                ],
              ),
            )
          else if (_sheetsView)
            ...visibleDocs.map((d) => _DrawingSheetTile(
                  doc: d,
                  onOpen: () {
                    final id = idOf(d);
                    if (id != null) context.push('/pms/documents/$id');
                  },
                ))
          else
            ...visibleDocs.map((d) => _DocumentListTile(
                  doc: d,
                  onTap: () {
                    final id = idOf(d);
                    if (id != null) context.push('/pms/documents/$id');
                  },
                )),
          if (_totalPages > 1)
            ListPaginationRow(
              page: _page,
              totalPages: _totalPages,
              onPrev: _page > 1
                  ? () {
                      setState(() => _page -= 1);
                      _loadDocs();
                    }
                  : null,
              onNext: _page < _totalPages
                  ? () {
                      setState(() => _page += 1);
                      _loadDocs();
                    }
                  : null,
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _DocSurfaceCard extends StatelessWidget {
  const _DocSurfaceCard({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      child: child,
    );
  }
}

class _DocumentsToolbarCard extends StatelessWidget {
  const _DocumentsToolbarCard({
    required this.scope,
    required this.scopeCaption,
    required this.sites,
    required this.projectsForSite,
    required this.projectSiteId,
    required this.searchCtrl,
    required this.searchInside,
    required this.kind,
    required this.status,
    required this.expiryFilter,
    required this.onScopeLevel,
    required this.onPickSite,
    required this.onPickProjectSite,
    required this.onPickProject,
    required this.onSearchInside,
    required this.onKind,
    required this.onStatus,
    required this.onExpiry,
  });

  final DocumentScope scope;
  final String scopeCaption;
  final List<OptionItem> sites;
  final List<Map<String, dynamic>> projectsForSite;
  final String? projectSiteId;
  final TextEditingController searchCtrl;
  final bool searchInside;
  final String kind;
  final String status;
  final String expiryFilter;
  final ValueChanged<String> onScopeLevel;
  final VoidCallback onPickSite;
  final VoidCallback onPickProjectSite;
  final VoidCallback onPickProject;
  final ValueChanged<bool> onSearchInside;
  final ValueChanged<String> onKind;
  final ValueChanged<String> onStatus;
  final ValueChanged<String> onExpiry;

  String get _scopeLevelLabel {
    if (scope.isSite) return 'Site';
    if (scope.isProject) return 'Project';
    return 'Organisation-wide';
  }

  @override
  Widget build(BuildContext context) {
    return _DocSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _FilterChipButton(
                label: _scopeLevelLabel,
                onTap: () => _showScopeLevelSheet(context),
              ),
              if (scope.isSite)
                _FilterChipButton(label: scopeCaption, onTap: onPickSite),
              if (scope.isProject) ...[
                _FilterChipButton(
                  label: sites
                          .where((s) => s.value == projectSiteId)
                          .map((s) => s.label)
                          .firstOrNull ??
                      'Select site',
                  onTap: onPickProjectSite,
                ),
                _FilterChipButton(
                  label: scopeCaption,
                  onTap: onPickProject,
                ),
              ],
              _FilterChipButton(
                label: kind.isEmpty
                    ? 'All types'
                    : '${documentKindLabels[kind] ?? kind}s',
                onTap: () => _showKindSheet(context),
              ),
              _FilterChipButton(
                label: status.isEmpty
                    ? 'Any status'
                    : (documentStatusLabels[status] ?? status),
                onTap: () => _showStatusSheet(context),
              ),
              _FilterChipButton(
                label: expiryFilter == 'soon'
                    ? 'Expiring in 30 days'
                    : expiryFilter == 'expired'
                        ? 'Expired'
                        : 'Any expiry',
                onTap: () => _showExpirySheet(context),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: searchCtrl,
            decoration: InputDecoration(
              hintText: searchInside
                  ? 'Search names and text inside PDFs'
                  : 'Search by name, number or file',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Inside PDFs', style: TextStyle(fontSize: 14)),
            value: searchInside,
            onChanged: onSearchInside,
          ),
        ],
      ),
    );
  }

  Future<void> _showScopeLevelSheet(BuildContext context) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('Organisation-wide'),
              onTap: () => Navigator.pop(ctx, 'organisation'),
            ),
            ListTile(
              title: const Text('Site'),
              enabled: sites.isNotEmpty,
              onTap: () => Navigator.pop(ctx, 'site'),
            ),
            ListTile(
              title: const Text('Project'),
              enabled: sites.isNotEmpty && projectsForSite.isNotEmpty,
              onTap: () => Navigator.pop(ctx, 'project'),
            ),
          ],
        ),
      ),
    );
    if (picked != null) onScopeLevel(picked);
  }

  Future<void> _showKindSheet(BuildContext context) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: const Text('All types'), onTap: () => Navigator.pop(ctx, '')),
            for (final entry in documentKindLabels.entries)
              ListTile(
                title: Text('${entry.value}s'),
                onTap: () => Navigator.pop(ctx, entry.key),
              ),
          ],
        ),
      ),
    );
    if (picked != null) onKind(picked);
  }

  Future<void> _showStatusSheet(BuildContext context) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: const Text('Any status'), onTap: () => Navigator.pop(ctx, '')),
            for (final entry in documentStatusLabels.entries)
              ListTile(
                title: Text(entry.value),
                onTap: () => Navigator.pop(ctx, entry.key),
              ),
          ],
        ),
      ),
    );
    if (picked != null) onStatus(picked);
  }

  Future<void> _showExpirySheet(BuildContext context) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: const Text('Any expiry'), onTap: () => Navigator.pop(ctx, '')),
            ListTile(
              title: const Text('Expiring in 30 days'),
              onTap: () => Navigator.pop(ctx, 'soon'),
            ),
            ListTile(title: const Text('Expired'), onTap: () => Navigator.pop(ctx, 'expired')),
          ],
        ),
      ),
    );
    if (picked != null) onExpiry(picked);
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        visualDensity: VisualDensity.compact,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.expand_more, size: 18),
        ],
      ),
    );
  }
}

class _DocViewToggle extends StatelessWidget {
  const _DocViewToggle({
    required this.sheetsView,
    required this.onList,
    required this.onSheets,
  });

  final bool sheetsView;
  final VoidCallback onList;
  final VoidCallback onSheets;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: AppTheme.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ToggleSegment(label: 'List', active: !sheetsView, onTap: onList),
          _ToggleSegment(label: 'Sheet cards', active: sheetsView, onTap: onSheets),
        ],
      ),
    );
  }
}

class _ToggleSegment extends StatelessWidget {
  const _ToggleSegment({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppTheme.brandLight : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: active ? AppTheme.accent : AppTheme.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _DocumentFolderTree extends StatelessWidget {
  const _DocumentFolderTree({
    required this.tree,
    required this.selected,
    required this.collapsed,
    required this.onToggle,
    required this.onSelect,
  });

  final List<Map<String, dynamic>> tree;
  final String selected;
  final Set<String> collapsed;
  final ValueChanged<String> onToggle;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _FolderRow(
          label: 'All documents',
          icon: Icons.collections_bookmark_outlined,
          selected: selected == 'all',
          depth: 0,
          onTap: () => onSelect('all'),
        ),
        ...tree.map((n) => _FolderNode(
              node: n,
              depth: 0,
              selected: selected,
              collapsed: collapsed,
              onToggle: onToggle,
              onSelect: onSelect,
            )),
        _FolderRow(
          label: 'Not in a folder',
          icon: Icons.drive_file_move_outline,
          selected: selected == 'none',
          depth: 0,
          onTap: () => onSelect('none'),
        ),
      ],
    );
  }
}

class _FolderNode extends StatelessWidget {
  const _FolderNode({
    required this.node,
    required this.depth,
    required this.selected,
    required this.collapsed,
    required this.onToggle,
    required this.onSelect,
  });

  final Map<String, dynamic> node;
  final int depth;
  final String selected;
  final Set<String> collapsed;
  final ValueChanged<String> onToggle;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final id = idOf(node) ?? '';
    final kids = node['children'];
    final children = kids is List ? asMapList(kids) : const <Map<String, dynamic>>[];
    final hasKids = children.isNotEmpty;
    final expanded = !collapsed.contains(id);
    final isDrawing = node['default_kind']?.toString() == 'drawing';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FolderRow(
          label: node['name']?.toString() ?? 'Folder',
          icon: isDrawing
              ? Icons.architecture_outlined
              : (expanded ? Icons.folder_open_outlined : Icons.folder_outlined),
          selected: selected == id,
          depth: depth,
          count: (node['document_count'] as num?)?.toInt(),
          hasChildren: hasKids,
          expanded: expanded,
          onToggle: hasKids ? () => onToggle(id) : null,
          onTap: () => onSelect(id),
        ),
        if (hasKids && expanded)
          ...children.map((c) => _FolderNode(
                node: c,
                depth: depth + 1,
                selected: selected,
                collapsed: collapsed,
                onToggle: onToggle,
                onSelect: onSelect,
              )),
      ],
    );
  }
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({
    required this.label,
    required this.icon,
    required this.selected,
    required this.depth,
    required this.onTap,
    this.count,
    this.hasChildren = false,
    this.expanded = true,
    this.onToggle,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final int depth;
  final VoidCallback onTap;
  final int? count;
  final bool hasChildren;
  final bool expanded;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppTheme.brandLight : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(4 + depth * 12.0, 2, 4, 2),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: hasChildren
                    ? IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(maxWidth: 28, maxHeight: 28),
                        iconSize: 18,
                        onPressed: onToggle,
                        icon: Icon(expanded ? Icons.expand_more : Icons.chevron_right),
                      )
                    : null,
              ),
              Icon(icon, size: 18, color: selected ? AppTheme.accent : AppTheme.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? AppTheme.accent : AppTheme.primary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (count != null && count! > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text('$count', style: const TextStyle(fontSize: 11, color: AppTheme.muted)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentRevChip extends StatelessWidget {
  const _DocumentRevChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F3FF),
        border: Border.all(color: const Color(0xFFDDD6FE)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Color(0xFF6D28D9),
        ),
      ),
    );
  }
}

class _DocumentListTile extends StatelessWidget {
  const _DocumentListTile({required this.doc, required this.onTap});

  final Map<String, dynamic> doc;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rev = doc['current_revision'];
    final revMap = rev is Map ? Map<String, dynamic>.from(rev) : null;
    final revLabel = doc['revision_label']?.toString() ?? revMap?['label']?.toString() ?? '—';
    final isDrawing = doc['kind']?.toString() == 'drawing';
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isDrawing ? Icons.grid_view_rounded : Icons.description_outlined,
              color: AppTheme.accent,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(doc['name']?.toString() ?? 'Document', style: AppTheme.titleSmall.copyWith(fontSize: 14)),
                  if (revMap?['file_name'] != null &&
                      revMap!['file_name'].toString() != doc['name']?.toString())
                    Text(
                      revMap['file_name'].toString(),
                      style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _DocumentRevChip(label: revLabel),
                      StatusChip(
                        status: doc['status']?.toString(),
                        label: documentStatusLabel(doc['status']?.toString()),
                      ),
                      if (revMap?['size_bytes'] != null)
                        Text(
                          formatDocumentBytes(revMap!['size_bytes'] as num),
                          style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppTheme.muted),
          ],
        ),
      ),
    );
  }
}

class _DrawingSheetTile extends StatelessWidget {
  const _DrawingSheetTile({required this.doc, required this.onOpen});

  final Map<String, dynamic> doc;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final rev = doc['current_revision'];
    final revMap = rev is Map ? Map<String, dynamic>.from(rev) : null;
    final revLabel = doc['revision_label']?.toString() ?? revMap?['label']?.toString() ?? '—';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onOpen,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.border),
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.grid_view_rounded, color: AppTheme.accent, size: 28),
                const SizedBox(height: 8),
                Text(doc['name']?.toString() ?? 'Drawing', style: AppTheme.titleSmall),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    _DocumentRevChip(label: revLabel),
                    Text(
                      documentStatusLabel(doc['status']?.toString()),
                      style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                    ),
                  ],
                ),
                if (revMap?['file_name'] != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    revMap!['file_name'].toString(),
                    style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    FilledButton.tonal(onPressed: onOpen, child: const Text('Open sheet')),
                    TextButton(onPressed: onOpen, child: const Text('Details')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DocumentDetailScreen extends StatefulWidget {
  const DocumentDetailScreen({super.key, required this.documentId});

  final String documentId;

  @override
  State<DocumentDetailScreen> createState() => _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends State<DocumentDetailScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _doc;
  List<Map<String, dynamic>> _revisions = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<PmsServices>().documents;
      final doc = await api.getById(widget.documentId);
      final revisions = await api.revisions(widget.documentId);
      if (!mounted) return;
      setState(() {
        _doc = doc;
        _revisions = revisions;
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

  Future<void> _download(Map<String, dynamic> revision) async {
    final revId = idOf(revision);
    if (revId == null) return;
    try {
      final data = await context.read<PmsServices>().documents.revisionDownload(
        widget.documentId,
        revId,
      );
      final download = data['download'];
      final url = download is Map ? download['url']?.toString() : null;
      if (url == null || url.isEmpty) {
        showPmsSnack(context, 'Download URL not available', error: true);
        return;
      }
      final uri = Uri.parse(url);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    }
  }

  Future<void> _setStatus(String status) async {
    if (!canDocument(context, 'approve') && status != 'draft') return;
    final remarksCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Set status: ${documentStatusLabel(status)}'),
        content: TextField(
          controller: remarksCtrl,
          decoration: const InputDecoration(labelText: 'Remarks'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await context.read<PmsServices>().documents.setStatus(
        widget.documentId,
        {
          'status': status,
          if (remarksCtrl.text.trim().isNotEmpty) 'remarks': remarksCtrl.text.trim(),
        },
      );
      showPmsSnack(context, 'Status updated');
      _load();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      remarksCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    return Scaffold(
      appBar: ModernAppBar(
        title: doc?['name']?.toString() ?? 'Document',
        actions: [
          if (doc != null) StatusChip(status: doc['status']?.toString()),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: ErrorBanner(message: _error!, onRetry: _load))
              : doc == null
                  ? const EmptyState(message: 'Document not found')
                  : ListView(
                      padding: AppTheme.pagePadding,
                      children: [
                        ModernListCard(
                          title: doc['name']?.toString() ?? '—',
                          subtitle: [
                            documentStatusLabel(doc['status']?.toString()),
                            doc['kind']?.toString() ?? '',
                          ].join(' · '),
                          icon: Icons.description_rounded,
                          color: AppTheme.brand,
                        ),
                        const SizedBox(height: 12),
                        Text('Revisions', style: AppTheme.titleSmall),
                        if (_revisions.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('No revisions yet', style: TextStyle(color: AppTheme.muted)),
                          )
                        else
                          for (var i = 0; i < _revisions.length; i++)
                            ModernListCard(
                              title: _revisions[i]['label']?.toString() ??
                                  'R${_revisions[i]['revision_number'] ?? i}',
                              subtitle: formatDprDateTime(
                                _revisions[i]['createdAt'] ?? _revisions[i]['created_at'],
                              ),
                              icon: Icons.history_rounded,
                              color: AppTheme.colorAt(i),
                              trailing: IconButton(
                                tooltip: 'Download',
                                onPressed: () => _download(_revisions[i]),
                                icon: const Icon(Icons.download_rounded),
                              ),
                            ),
                        if (canDocument(context, 'approve')) ...[
                          const SizedBox(height: 16),
                          FilledButton(
                            onPressed: () => _setStatus('approved'),
                            child: const Text('Approve'),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: () => _setStatus('draft'),
                            child: const Text('Send back to draft'),
                          ),
                        ],
                      ],
                    ),
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    final i = iterator;
    if (!i.moveNext()) return null;
    return i.current;
  }
}