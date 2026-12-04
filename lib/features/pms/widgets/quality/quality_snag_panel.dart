import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_helpers.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../app/app_services.dart';
import '../../services/pms_services.dart';
import '../../utils/labour_attendance_utils.dart';
import '../../utils/quality_desk.dart';
import '../../widgets/media_widgets.dart';
import '../../widgets/pms_widgets.dart';
import 'drawing_sheet_viewer.dart';
import 'snag_edit_modal.dart';

/// Selected snag — photos and drawing pin — mirrors `QualitySnagPanel.jsx`.
class QualitySnagPanel extends StatefulWidget {
  const QualitySnagPanel({
    super.key,
    required this.projectId,
    required this.snag,
    required this.canUpdate,
    this.canApprove = false,
    required this.onChanged,
  });

  final String projectId;
  final Map<String, dynamic> snag;
  final bool canUpdate;
  final bool canApprove;
  final VoidCallback onChanged;

  @override
  State<QualitySnagPanel> createState() => _QualitySnagPanelState();
}

class _QualitySnagPanelState extends State<QualitySnagPanel> {
  bool _busy = false;
  bool _pickDrawing = false;
  String _sheetId = '';
  List<Map<String, dynamic>> _drawings = const [];

  @override
  void didUpdateWidget(covariant QualitySnagPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (idOf(oldWidget.snag) != idOf(widget.snag)) {
      _pickDrawing = false;
      _sheetId = '';
    }
  }

  List<dynamic> get _photos {
    final raw = widget.snag['photos'];
    return raw is List ? raw : const [];
  }

  Map<String, dynamic>? get _pin {
    final pin = widget.snag['pin'];
    if (pin is! Map) return null;
    if (pin['document'] != null || pin['pin'] != null) return Map<String, dynamic>.from(pin);
    return null;
  }

  bool get _canPin => canPinDrawing(context) || widget.canUpdate;

  Future<void> _loadDrawings() async {
    try {
      final res = await context.read<PmsServices>().documents.list({
        'project': widget.projectId,
        'kind': 'drawing',
        'limit': 50,
      });
      if (!mounted) return;
      setState(() => _drawings = res.items);
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
      setState(() => _drawings = const []);
    }
  }

  Future<void> _appendPhoto() async {
    if (!widget.canUpdate || _busy) return;
    final files = await pickGalleryPhotos(allowMultiple: false);
    if (files.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      final file = files.first;
      final result = await context.read<AppServices>().directUpload.uploadBytes(
            purpose: 'image',
            bytes: file.bytes,
            fileName: file.filename,
            contentType: file.contentType ?? 'image/jpeg',
          );
      final record = result.record ?? {};
      final url = record['url'] ?? record['download_url'] ?? record['public_url'];
      if (url == null || url.toString().isEmpty) {
        showPmsSnack(context, 'Could not attach photo', error: true);
        return;
      }
      final next = [
        ..._photos.map((p) => p is String ? {'url': p} : p),
        {
          'url': url,
          'name': record['file_name'] ?? record['name'] ?? file.filename,
        },
      ];
      final snagId = idOf(widget.snag)!;
      await context.read<PmsServices>().quality.updateSnag(
            widget.projectId,
            snagId,
            {'photos': next},
          );
      showPmsSnack(context, 'Photo attached');
      widget.onChanged();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } catch (_) {
      showPmsSnack(context, 'Could not attach photo', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearPin() async {
    if (!widget.canUpdate || _busy) return;
    setState(() => _busy = true);
    try {
      await context.read<PmsServices>().quality.updateSnag(
            widget.projectId,
            idOf(widget.snag)!,
            {'pin': null},
          );
      showPmsSnack(context, 'Pin cleared');
      widget.onChanged();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _onPinned(Map<String, dynamic> createdPin, Map<String, dynamic>? ctx) async {
    if (!widget.canUpdate) return;
    try {
      final pinBody = {
        'pin': {
          'document': idOf(ctx?['document']) ?? createdPin['document'],
          'revision': idOf(ctx?['revision']) ?? createdPin['revision'],
          'pin': idOf(createdPin) ?? createdPin['_id'],
          'x': createdPin['x'],
          'y': createdPin['y'],
        },
      };
      await context.read<PmsServices>().quality.updateSnag(
            widget.projectId,
            idOf(widget.snag)!,
            pinBody,
          );
      widget.onChanged();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    }
  }

  void _openLightbox(String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: Stack(
          children: [
            InteractiveViewer(child: Image.network(url, fit: BoxFit.contain)),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _docIdFromPin(Map<String, dynamic> pin) {
    final doc = pin['document'];
    if (doc is Map) return idOf(doc) ?? '';
    return doc?.toString() ?? '';
  }

  String _userLabel(dynamic entry) {
    if (entry == null) return '';
    if (entry is String) return entry;
    if (entry is Map) return entry['name']?.toString() ?? entry['email']?.toString() ?? '';
    return '';
  }

  String _formatWhen(dynamic value) {
    if (value == null) return '';
    final d = DateTime.tryParse(value.toString());
    if (d == null) return '';
    return '${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _editSnag() async {
    if (!widget.canUpdate || _busy) return;
    final status = widget.snag['status']?.toString() ?? '';
    if (status != 'open') {
      showPmsSnack(context, 'Only open snags can be edited', error: true);
      return;
    }
    final saved = await showSnagEditModal(
      context,
      projectId: widget.projectId,
      snag: widget.snag,
    );
    if (saved != null) widget.onChanged();
  }

  Future<void> _removePhoto(int index) async {
    if (!widget.canUpdate || _busy) return;
    setState(() => _busy = true);
    try {
      final next = <dynamic>[
        for (var i = 0; i < _photos.length; i++)
          if (i != index) _photos[i] is String ? {'url': _photos[i]} : _photos[i],
      ];
      await context.read<PmsServices>().quality.updateSnag(
            widget.projectId,
            idOf(widget.snag)!,
            {'photos': next},
          );
      showPmsSnack(context, 'Photo removed');
      widget.onChanged();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markFixed() async {
    if (!widget.canUpdate || _busy) return;
  if (widget.snag['status']?.toString() != 'open') return;
    if (_photos.isEmpty) {
      showPmsSnack(context, 'Add a photo before marking fixed', error: true);
      return;
    }
    final remarks = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mark snag fixed'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'A photo is already attached. Optionally add remarks for the approver.',
              style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: remarks,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Remarks (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send for approval'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) {
      remarks.dispose();
      return;
    }
    final trimmed = remarks.text.trim();
    remarks.dispose();
    setState(() => _busy = true);
    try {
      await context.read<PmsServices>().quality.markSnagFixed(
            widget.projectId,
            idOf(widget.snag)!,
            data: trimmed.isEmpty ? const {} : {'remarks': trimmed},
          );
      showPmsSnack(context, 'Snag marked fixed — sent for approval');
      widget.onChanged();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    if (!widget.canApprove || _busy) return;
    setState(() => _busy = true);
    try {
      await context.read<PmsServices>().quality.approveSnag(widget.projectId, idOf(widget.snag)!);
      showPmsSnack(context, 'Snag approved');
      widget.onChanged();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decline() async {
    if (!widget.canApprove || _busy) return;
    final remarks = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send snag back'),
        content: TextField(
          controller: remarks,
          minLines: 3,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'What needs to be fixed?'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send back'),
          ),
        ],
      ),
    );
    if (go != true || !mounted) {
      remarks.dispose();
      return;
    }
    final text = remarks.text.trim();
    remarks.dispose();
    if (text.isEmpty) {
      showPmsSnack(context, 'Add remarks before sending back', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<PmsServices>().quality.declineSnag(
            widget.projectId,
            idOf(widget.snag)!,
            {'remarks': text},
          );
      showPmsSnack(context, 'Snag sent back to open');
      widget.onChanged();
    } on ApiException catch (e) {
      showPmsSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final snag = widget.snag;
    final pin = _pin;
    final floor = snag['floor']?.toString() ?? '—';
    final unit = snag['unit']?.toString() ?? '—';
    final status = snag['status']?.toString() ?? '';
    final approval = snag['approval'];
    final approvalMap = approval is Map ? Map<String, dynamic>.from(approval) : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(snag['title']?.toString() ?? 'Snag', style: AppTheme.titleMedium),
                    Text(
                      '$floor · $unit · $status',
                      style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                    ),
                  ],
                ),
              ),
              if (widget.canUpdate && status == 'open')
                IconButton(
                  tooltip: 'Edit snag',
                  onPressed: _busy ? null : _editSnag,
                  icon: const Icon(Icons.edit_outlined),
                ),
            ],
          ),
          if ((snag['description']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(snag['description']!.toString()),
          ],
          if ((snag['decline_remarks']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Sent back: ${snag['decline_remarks']}',
              style: TextStyle(color: AppTheme.danger, fontSize: 13),
            ),
          ],
          if (snag['fixed_at'] != null || snag['fixed_by'] != null) ...[
            const SizedBox(height: 4),
            Text(
              'Marked fixed${_userLabel(snag['fixed_by']).isNotEmpty ? ' by ${_userLabel(snag['fixed_by'])}' : ''}'
              '${snag['fixed_at'] != null ? ' · ${_formatWhen(snag['fixed_at'])}' : ''}',
              style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
            ),
          ],
          if (approvalMap != null &&
              (approvalMap['approved_at'] != null || approvalMap['approved_by'] != null)) ...[
            const SizedBox(height: 4),
            Text(
              'Approved${_userLabel(approvalMap['approved_by']).isNotEmpty ? ' by ${_userLabel(approvalMap['approved_by'])}' : ''}'
              '${approvalMap['approved_at'] != null ? ' · ${_formatWhen(approvalMap['approved_at'])}' : ''}',
              style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (status == 'open' && widget.canUpdate)
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.accent),
                  onPressed: _busy ? null : _markFixed,
                  child: const Text('Mark fixed (send for approval)'),
                ),
              if (status == 'fixed' && widget.canApprove) ...[
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.success),
                  onPressed: _busy ? null : _approve,
                  child: const Text('Approve'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : _decline,
                  child: const Text('Send back'),
                ),
              ],
              if (status == 'fixed' && !widget.canApprove)
                Text(
                  'Waiting for quality approval.',
                  style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                ),
              if (status == 'approved' || status == 'closed')
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDF4),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: const Text(
                    'Approved',
                    style: TextStyle(color: Color(0xFF15803D), fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text('Area photos', style: AppTheme.titleSmall),
              const Spacer(),
              if (_busy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _photos.length; i++)
                () {
                  final url = photoUrlFromEntry(_photos[i]);
                  if (url.isEmpty) return const SizedBox.shrink();
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      InkWell(
                        onTap: () => _openLightbox(url),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            url,
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              width: 72,
                              height: 72,
                              color: AppTheme.surface,
                              alignment: Alignment.center,
                              child: const Icon(Icons.broken_image_outlined, size: 28),
                            ),
                          ),
                        ),
                      ),
                      if (widget.canUpdate)
                        Positioned(
                          top: -6,
                          right: -6,
                          child: Material(
                            color: AppTheme.card,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _busy ? null : () => _removePhoto(i),
                              child: const Padding(
                                padding: EdgeInsets.all(2),
                                child: Icon(Icons.close, size: 16, color: AppTheme.danger),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                }(),
            ],
          ),
          if (_photos.isEmpty)
            Text(
              'No photos yet. Pin the problem area with a picture.',
              style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
            ),
          if (widget.canUpdate) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : _appendPhoto,
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
              label: const Text('Add photo'),
            ),
          ],
          const SizedBox(height: 16),
          Text('Location on drawing', style: AppTheme.titleSmall),
          const SizedBox(height: 8),
          if (pin != null) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F3FF),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    qualityPinPositionLabel(pin),
                    style: const TextStyle(color: Color(0xFF6D28D9), fontWeight: FontWeight.w600),
                  ),
                ),
                if (_docIdFromPin(pin).isNotEmpty)
                  OutlinedButton(
                    onPressed: () {
                      _sheetId = _docIdFromPin(pin);
                      showDrawingSheetViewer(
                        context,
                        documentId: _sheetId,
                        canPin: _canPin,
                        linkSnagId: idOf(snag),
                        onPinned: _onPinned,
                      );
                    },
                    child: const Text('Open sheet'),
                  ),
                if (widget.canUpdate)
                  OutlinedButton(
                    onPressed: _busy ? null : _clearPin,
                    child: const Text('Clear pin'),
                  ),
              ],
            ),
          ] else
            Text('No drawing pin yet.', style: AppTheme.bodySmall.copyWith(color: AppTheme.muted)),
          if (_canPin) ...[
            const SizedBox(height: 8),
            if (!_pickDrawing)
              OutlinedButton(
                onPressed: () async {
                  setState(() => _pickDrawing = true);
                  await _loadDrawings();
                },
                child: const Text('Pin on drawing'),
              )
            else ...[
              Text('Choose a project drawing', style: AppTheme.bodySmall),
              const SizedBox(height: 4),
              DropdownButtonFormField<String>(
                value: _sheetId.isEmpty ? null : _sheetId,
                decoration: const InputDecoration(hintText: 'Select drawing…'),
                items: [
                  for (final d in _drawings)
                    DropdownMenuItem(
                      value: idOf(d),
                      child: Text(
                        [
                          d['name']?.toString() ?? 'Drawing',
                          if ((d['revision_label']?.toString() ?? '').isNotEmpty)
                            d['revision_label']!.toString(),
                        ].join(' · '),
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v == null || v.isEmpty) return;
                  setState(() => _sheetId = v);
                  showDrawingSheetViewer(
                    context,
                    documentId: v,
                    canPin: _canPin,
                    linkSnagId: idOf(snag),
                    onPinned: _onPinned,
                  );
                },
              ),
              if (_drawings.isEmpty)
                Text(
                  'No drawings on this project yet.',
                  style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
                ),
            ],
          ],
        ],
      ),
    );
  }
}