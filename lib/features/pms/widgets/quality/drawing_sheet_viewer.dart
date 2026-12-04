import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_helpers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../services/pms_services.dart';
import '../../widgets/pms_widgets.dart';

bool _isImageType(String? contentType, String? fileName) {
  if ((contentType ?? '').startsWith('image/')) return true;
  return RegExp(r'\.(png|jpe?g|gif|webp|heic|heif)$', caseSensitive: false).hasMatch(fileName ?? '');
}

/// Drawing sheet with optional click-to-pin — mirrors `DrawingSheetViewer.jsx`.
Future<void> showDrawingSheetViewer(
  BuildContext context, {
  required String documentId,
  bool canPin = false,
  String? linkSnagId,
  void Function(Map<String, dynamic> pin, Map<String, dynamic>? ctx)? onPinned,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _DrawingSheetViewer(
      documentId: documentId,
      canPin: canPin,
      linkSnagId: linkSnagId,
      onPinned: onPinned,
    ),
  );
}

class _DrawingSheetViewer extends StatefulWidget {
  const _DrawingSheetViewer({
    required this.documentId,
    required this.canPin,
    this.linkSnagId,
    this.onPinned,
  });

  final String documentId;
  final bool canPin;
  final String? linkSnagId;
  final void Function(Map<String, dynamic> pin, Map<String, dynamic>? ctx)? onPinned;

  @override
  State<_DrawingSheetViewer> createState() => _DrawingSheetViewerState();
}

class _DrawingSheetViewerState extends State<_DrawingSheetViewer> {
  bool _loading = true;
  bool _busy = false;
  bool _pinMode = false;
  Map<String, dynamic>? _doc;
  Map<String, dynamic>? _revision;
  String _downloadUrl = '';
  List<Map<String, dynamic>> _pins = const [];

  @override
  void initState() {
    super.initState();
    _pinMode = widget.linkSnagId != null;
    _load();
  }

  Map<String, dynamic>? _pickRevision(Map<String, dynamic> doc) {
    final revs = doc['revisions'];
    if (revs is! List || revs.isEmpty) return null;
    final currentId = doc['current_revision'];
    final currentStr = currentId is Map
        ? (currentId['_id'] ?? currentId['id'])?.toString()
        : currentId?.toString();
    for (final r in revs) {
      if (r is Map && currentStr != null && (r['_id'] ?? r['id'])?.toString() == currentStr) {
        return Map<String, dynamic>.from(r);
      }
    }
    for (final r in revs) {
      if (r is Map && r['is_current'] == true) return Map<String, dynamic>.from(r);
    }
    if (revs.first is Map) return Map<String, dynamic>.from(revs.first as Map);
    return null;
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final docs = context.read<PmsServices>().documents;
      final doc = await docs.getById(widget.documentId);
      final rev = _pickRevision(doc);
      if (!mounted) return;
      setState(() {
        _doc = doc;
        _revision = rev;
      });
      if (rev == null) {
        setState(() {
          _downloadUrl = '';
          _pins = const [];
          _loading = false;
        });
        return;
      }
      final docId = idOf(doc) ?? widget.documentId;
      final revId = idOf(rev)!;
      final dl = await docs.revisionDownload(docId, revId, params: {'disposition': 'inline'});
      List<Map<String, dynamic>> pins = const [];
      try {
        pins = await docs.pins(docId, revId);
      } catch (_) {}
      if (!mounted) return;
      final url = dl['download'] is Map
          ? (dl['download'] as Map)['url']?.toString()
          : dl['url']?.toString();
      setState(() {
        _downloadUrl = url ?? '';
        _pins = pins;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      showPmsSnack(context, e.message, error: true);
      Navigator.pop(context);
    }
  }

  Future<void> _placePin(double x, double y) async {
    if (!widget.canPin || _doc == null || _revision == null || _busy) return;
    setState(() => _busy = true);
    try {
      final docId = idOf(_doc)!;
      final revId = idOf(_revision)!;
      final body = <String, dynamic>{
        'x': x.clamp(0.0, 1.0),
        'y': y.clamp(0.0, 1.0),
      };
      if (widget.linkSnagId != null) body['snag'] = widget.linkSnagId;
      final pin = await context.read<PmsServices>().documents.createPin(docId, revId, body);
      if (!mounted) return;
      setState(() => _pins = [..._pins, pin]);
      showPmsSnack(context, 'Pin placed');
      widget.onPinned?.call(pin, {'document': _doc, 'revision': _revision});
      if (widget.linkSnagId != null) setState(() => _pinMode = false);
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onTapImage(TapDownDetails details, BoxConstraints constraints) {
    if (!_pinMode || !widget.canPin) return;
    final w = constraints.maxWidth;
    final h = constraints.maxHeight;
    if (w <= 0 || h <= 0) return;
    final x = details.localPosition.dx / w;
    final y = details.localPosition.dy / h;
    _placePin(x, y);
  }

  @override
  Widget build(BuildContext context) {
    final rev = _revision;
    final imageMode = rev != null &&
        _isImageType(rev['content_type']?.toString(), rev['file_name']?.toString());
    final title = _doc?['name']?.toString() ?? 'Drawing sheet';

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 0.98,
      builder: (_, scroll) => Material(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(
                children: [
                  Expanded(child: Text(title, style: AppTheme.titleMedium)),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                ],
              ),
            ),
            if (widget.canPin)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    FilledButton.tonal(
                      onPressed: imageMode ? () => setState(() => _pinMode = !_pinMode) : null,
                      child: Text(_pinMode ? 'Click sheet to pin' : 'Pin location'),
                    ),
                    if (_busy) ...[
                      const SizedBox(width: 12),
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ],
                  ],
                ),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      controller: scroll,
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (imageMode && _downloadUrl.isNotEmpty)
                          LayoutBuilder(
                            builder: (ctx, constraints) {
                              return GestureDetector(
                                onTapDown: _pinMode ? (d) => _onTapImage(d, constraints) : null,
                                child: Stack(
                                  children: [
                                    Image.network(
                                      _downloadUrl,
                                      fit: BoxFit.contain,
                                      loadingBuilder: (_, child, progress) =>
                                          progress == null ? child : const LinearProgressIndicator(),
                                    ),
                                    ..._pins.map((pin) {
                                      final px = (pin['x'] as num?)?.toDouble() ?? 0;
                                      final py = (pin['y'] as num?)?.toDouble() ?? 0;
                                      return Positioned(
                                        left: px * constraints.maxWidth - 8,
                                        top: py * 200 - 8,
                                        child: const Icon(Icons.location_on, color: AppTheme.danger),
                                      );
                                    }),
                                  ],
                                ),
                              );
                            },
                          )
                        else if (_downloadUrl.isNotEmpty)
                          Text(
                            'Click-to-pin works on image sheets. Open the file on web for PDF/CAD.',
                            style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                          )
                        else
                          Text('No revision available for this drawing.', style: AppTheme.bodySmall),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}