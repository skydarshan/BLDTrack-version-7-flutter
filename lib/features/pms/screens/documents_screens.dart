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
import '../utils/dpr_format.dart';
import '../utils/labour_attendance_utils.dart';
import '../utils/site_options.dart';
import '../widgets/pickers.dart';
import '../widgets/pms_widgets.dart';

const _documentStatusLabels = {
  'draft': 'Draft',
  'for_review': 'For review',
  'approved': 'Approved',
  'issued_for_construction': 'Issued for construction',
};

String documentStatusLabel(String? status) =>
    _documentStatusLabels[status] ?? statusLabel(status);

class DocumentsBrowserScreen extends StatefulWidget {
  const DocumentsBrowserScreen({super.key});

  @override
  State<DocumentsBrowserScreen> createState() => _DocumentsBrowserScreenState();
}

class _DocumentsBrowserScreenState extends State<DocumentsBrowserScreen> {
  String _scopeType = 'organisation';
  String? _scopeId;
  String _scopeLabel = 'Organization';
  String? _folderId;
  String _folderLabel = 'All documents';
  List<OptionItem> _sites = const [];
  List<OptionItem> _projects = const [];
  List<Map<String, dynamic>> _folders = const [];

  bool _loading = true;
  bool _uploading = false;
  String? _error;
  List<Map<String, dynamic>> _docs = [];
  int _page = 1;
  bool _hasMore = false;
  final _searchCtrl = TextEditingController();
  String _search = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      _sites = await loadSiteOptions(context);
      final projects = await context.read<PmsServices>().projects.list({
        'limit': 100,
        'page': 1,
      });
      _projects = projects.items
          .map((p) => OptionItem(
                value: idOf(p) ?? '',
                label: p['project_name']?.toString() ?? labelOf(p),
              ))
          .where((o) => o.value.isNotEmpty)
          .toList();
    } catch (_) {}
    final query = GoRouterState.of(context).uri.queryParameters;
    if (query['scope'] == 'site' && query['id'] != null) {
      _scopeType = 'site';
      _scopeId = query['id'];
    }
    if (query['scope'] == 'project' && query['id'] != null) {
      _scopeType = 'project';
      _scopeId = query['id'];
    }
    await _loadFolders();
    final open = query['open'];
    if (open != null && open.isNotEmpty && mounted) {
      await context.push('/pms/documents/$open');
    }
  }

  Map<String, dynamic> _folderQuery() {
    if (_scopeType == 'site' && _scopeId != null) {
      return {'site': _scopeId, if (_folderId != null) 'parent': _folderId};
    }
    if (_scopeType == 'project' && _scopeId != null) {
      return {'project': _scopeId, if (_folderId != null) 'parent': _folderId};
    }
    return {if (_folderId != null) 'parent': _folderId};
  }

  Map<String, dynamic> _listQuery() {
    final base = <String, dynamic>{
      'page': _page,
      'limit': 20,
      if (_search.isNotEmpty) 'q': _search,
    };
    if (_scopeType == 'site' && _scopeId != null) {
      base['site'] = _scopeId;
    } else if (_scopeType == 'project' && _scopeId != null) {
      base['project'] = _scopeId;
    }
    if (_folderId != null && _folderId != 'all') base['folder'] = _folderId;
    return base;
  }

  Future<void> _loadFolders() async {
    try {
      final res = await context.read<PmsServices>().documents.folders(_folderQuery());
      final flat = <Map<String, dynamic>>[];
      void walk(List<Map<String, dynamic>> nodes, [int depth = 0]) {
        for (final node in nodes) {
          flat.add({...node, 'depth': depth});
          final kids = node['children'];
          if (kids is List) walk(asMapList(kids), depth + 1);
        }
      }
      walk(res.tree.isNotEmpty ? res.tree : res.folders);
      if (!mounted) return;
      setState(() => _folders = flat);
    } catch (_) {
      if (mounted) setState(() => _folders = const []);
    }
    await _loadDocs(reset: true);
  }

  Future<void> _loadDocs({bool reset = false}) async {
    if (!canDocument(context, 'read')) {
      setState(() => _loading = false);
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
      final res = await context.read<PmsServices>().documents.list(_listQuery());
      if (!mounted) return;
      setState(() {
        _docs = reset ? res.items : [..._docs, ...res.items];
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

  Future<void> _pickScope() async {
    final typeOptions = const [
      OptionItem(value: 'organisation', label: 'Organization'),
      OptionItem(value: 'site', label: 'Site'),
      OptionItem(value: 'project', label: 'Project'),
    ];
    final typePicked = await showOptionPicker(
      context,
      title: 'Scope',
      options: typeOptions,
      selected: _scopeType,
    );
    if (typePicked == null) return;
    String? nextId;
    String nextLabel = typePicked.label;
    if (typePicked.value == 'site') {
      final sitePicked = await showOptionPicker(
        context,
        title: 'Site',
        options: _sites,
      );
      if (sitePicked == null) return;
      nextId = sitePicked.value;
      nextLabel = sitePicked.label;
    } else if (typePicked.value == 'project') {
      final projectPicked = await showOptionPicker(
        context,
        title: 'Project',
        options: _projects,
      );
      if (projectPicked == null) return;
      nextId = projectPicked.value;
      nextLabel = projectPicked.label;
    }
    setState(() {
      _scopeType = typePicked.value;
      _scopeId = nextId;
      _scopeLabel = nextLabel;
      _folderId = null;
      _folderLabel = 'All documents';
    });
    await _loadFolders();
  }

  Future<void> _pickFolder() async {
    final options = [
      const OptionItem(value: '', label: 'All documents'),
      ..._folders.map((f) {
        final depth = (f['depth'] as num?)?.toInt() ?? 0;
        final pad = '${'  ' * depth}${f['name'] ?? f['title'] ?? 'Folder'}';
        return OptionItem(value: idOf(f) ?? '', label: pad);
      }),
    ];
    final picked = await showOptionPicker(
      context,
      title: 'Folder',
      options: options,
      selected: _folderId ?? '',
    );
    if (picked == null) return;
    setState(() {
      _folderId = picked.value.isEmpty ? null : picked.value;
      _folderLabel = picked.label.trim();
    });
    await _loadDocs(reset: true);
  }

  Future<void> _uploadDocument() async {
    if (!canDocument(context, 'create')) {
      showPmsSnack(context, 'You cannot upload documents', error: true);
      return;
    }
    final picked = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.any,
    );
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
      if (_scopeType == 'site' && _scopeId != null) links['site'] = _scopeId;
      if (_scopeType == 'project' && _scopeId != null) links['project'] = _scopeId;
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
      final created = await services.documents.create({
        'upload_id': uploadId,
        'name': file.name,
        if (_folderId != null && _folderId != 'all') 'folder': _folderId,
        if (_scopeType == 'site' && _scopeId != null) 'site': _scopeId,
        if (_scopeType == 'project' && _scopeId != null) 'project': _scopeId,
      });
      if (!mounted) return;
      showPmsSnack(context, 'Document uploaded');
      final newId = idOf(created);
      await _loadDocs(reset: true);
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

  @override
  Widget build(BuildContext context) {
    final org = context.watch<OrgSession>();
    if (!orgHasModule(org.organization, 'project_management', 'documents')) {
      return const Scaffold(
        appBar: ModernAppBar(title: 'Documents'),
        body: EmptyState(message: 'Documents module is not enabled.'),
      );
    }
    if (!canDocument(context, 'read')) {
      return const Scaffold(
        appBar: ModernAppBar(title: 'Documents'),
        body: EmptyState(message: 'You do not have permission to view documents.'),
      );
    }

    return Scaffold(
      appBar: ModernAppBar(
        title: 'Documents',
        actions: [
          PressScale(
            child: IconButton(
              tooltip: _scopeLabel,
              onPressed: _pickScope,
              icon: const Icon(Icons.layers_rounded),
            ),
          ),
          PressScale(
            child: IconButton(
              tooltip: _folderLabel,
              onPressed: _pickFolder,
              icon: const Icon(Icons.folder_rounded),
            ),
          ),
        ],
      ),
      floatingActionButton: canDocument(context, 'create')
          ? FloatingActionButton.extended(
              onPressed: _uploading ? null : _uploadDocument,
              icon: _uploading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.upload_file_rounded),
              label: Text(_uploading ? 'Uploading…' : 'Upload'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: AppTheme.filterPadding,
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search documents…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.arrow_forward_rounded),
                  onPressed: () {
                    setState(() => _search = _searchCtrl.text.trim());
                    _loadDocs(reset: true);
                  },
                ),
              ),
              onSubmitted: (_) {
                setState(() => _search = _searchCtrl.text.trim());
                _loadDocs(reset: true);
              },
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ErrorBanner(message: _error!, onRetry: () => _loadDocs(reset: true)),
            ),
          Expanded(
            child: _loading && _docs.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: () => _loadDocs(reset: true),
                    child: _docs.isEmpty
                        ? const EmptyListBody(message: 'No documents in this folder.')
                        : ListView.builder(
                            padding: AppTheme.pagePadding,
                            itemCount: _docs.length + (_hasMore ? 1 : 0),
                            itemBuilder: (_, i) {
                              if (i >= _docs.length) {
                                return TextButton(
                                  onPressed: () {
                                    _page += 1;
                                    _loadDocs();
                                  },
                                  child: const Text('Load more'),
                                );
                              }
                              final doc = _docs[i];
                              final id = idOf(doc);
                              return PressScale(
                                enabled: id != null,
                                child: ModernListCard(
                                  title: doc['name']?.toString() ?? 'Document',
                                  subtitle: [
                                    documentStatusLabel(doc['status']?.toString()),
                                    doc['kind']?.toString() ?? '',
                                  ].where((e) => e.isNotEmpty).join(' · '),
                                  icon: Icons.description_rounded,
                                  color: AppTheme.colorAt(i),
                                  trailing: StatusChip(status: doc['status']?.toString()),
                                  onTap: id == null
                                      ? null
                                      : () => context.push('/pms/documents/$id'),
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