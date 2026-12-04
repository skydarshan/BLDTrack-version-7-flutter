import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/modern_widgets.dart';
import '../services/pms_services.dart';
import '../widgets/pms_widgets.dart';

class DocumentDetailScreen extends StatefulWidget {
  const DocumentDetailScreen({super.key, required this.documentId});

  final String documentId;

  @override
  State<DocumentDetailScreen> createState() => _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends State<DocumentDetailScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _bundle;
  String? _openUrl;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _openUrl = null;
    });
    try {
      final data = await context.read<PmsServices>().documents.latestRevision(
            widget.documentId,
            params: {'disposition': 'inline'},
          );
      if (!mounted) return;
      final download = data['download'];
      String? url;
      if (download is Map) {
        url = download['url']?.toString();
      }
      setState(() {
        _bundle = data;
        _openUrl = url;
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

  Future<void> _openFile() async {
    final url = _openUrl;
    if (url == null || url.isEmpty) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) showPmsSnack(context, 'Could not open file', error: true);
    }
  }

  Future<void> _setStatus(String status) async {
    setState(() => _busy = true);
    try {
      await context.read<PmsServices>().documents.setStatus(
            widget.documentId,
            {'status': status, 'remarks': ''},
          );
      if (mounted) {
        showPmsSnack(context, 'Status updated');
        await _load();
      }
    } on ApiException catch (e) {
      if (mounted) showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final doc = _bundle?['document'];
    final docMap = doc is Map ? Map<String, dynamic>.from(doc) : const <String, dynamic>{};
    final name = docMap['name']?.toString() ?? 'Document';
    final status = docMap['status']?.toString() ?? '';

    return Scaffold(
      extendBody: true,
      appBar: ModernAppBar(title: name, animateTitle: true),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: AppTheme.pagePadding,
              children: [
                if (_error != null) Text(_error!, style: const TextStyle(color: AppTheme.danger)),
                ListTile(
                  title: const Text('Status'),
                  subtitle: Text(status.isEmpty ? '—' : status),
                ),
                FilledButton.icon(
                  onPressed: _openUrl == null ? null : _openFile,
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Open latest revision'),
                ),
                const SizedBox(height: 16),
                if (status == 'for_review') ...[
                  FilledButton(
                    onPressed: _busy ? null : () => _setStatus('approved'),
                    child: const Text('Approve'),
                  ),
                  OutlinedButton(
                    onPressed: _busy ? null : () => _setStatus('draft'),
                    child: const Text('Send back to draft'),
                  ),
                ],
              ],
            ),
    );
  }
}