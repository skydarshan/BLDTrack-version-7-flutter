import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/providers/auth_provider.dart';
import '../../settings/utils/permissions.dart';
import '../screens/structure_from_tasks_screen.dart';
import '../screens/tower_generate_screen.dart';
import '../services/pms_services.dart';
import '../utils/structure_access.dart';
import '../utils/structure_errors.dart';
import '../utils/structure_from_tasks.dart';
import '../utils/tower_generate.dart';
import '../widgets/pms_widgets.dart';
import 'structure_form_widgets.dart';

/// Empty progress / structure state (web `ProjectProgressModelPanel` §10.1).
class StructureSetupEmpty extends StatefulWidget {
  const StructureSetupEmpty({
    super.key,
    required this.projectId,
    required this.canCreate,
    this.canOpenStructure = false,
    this.onOpenStructure,
    this.onStructureReady,
  });

  final String projectId;
  final bool canCreate;
  final bool canOpenStructure;
  final VoidCallback? onOpenStructure;
  final VoidCallback? onStructureReady;

  @override
  State<StructureSetupEmpty> createState() => _StructureSetupEmptyState();
}

class _StructureSetupEmptyState extends State<StructureSetupEmpty> {
  Future<Object?> _previewFromTasks() async {
    try {
      final data = await context.read<PmsServices>().structure.fromTasks(
            widget.projectId,
            preview: true,
          );
      if (fromTasksPreviewAccepted(data)) return data;
      return readStructureError(
        ApiException(
          statusCode: 400,
          message: 'Nothing was detected in the task titles',
        ),
      );
    } on ApiException catch (e) {
      return readStructureError(e);
    }
  }

  Future<Object?> _commitFromTasks() async {
    try {
      return await context.read<PmsServices>().structure.fromTasks(
            widget.projectId,
            preview: false,
          );
    } on ApiException catch (e) {
      return readStructureError(e);
    }
  }

  Future<Object?> _previewTower(Map<String, dynamic> payload) async {
    try {
      final remote = await context.read<PmsServices>().structure.generateTower(
            widget.projectId,
            payload,
          );
      if (towerSpecPreview(remote)) return remote;
      return readStructureError(
        ApiException(statusCode: 400, message: 'Preview did not return a plan'),
      );
    } on ApiException catch (e) {
      return readStructureError(e);
    }
  }

  Future<Object?> _commitTower(Map<String, dynamic> payload) async {
    try {
      final remote = await context.read<PmsServices>().structure.generateTower(
            widget.projectId,
            payload,
            preview: false,
          );
      if (towerSpecCommit(remote)) return remote;
      return readStructureError(
        ApiException(statusCode: 400, message: 'Create did not complete'),
      );
    } on ApiException catch (e) {
      return readStructureError(e);
    }
  }

  Future<void> _fromTasks() async {
    final result = await openStructureFlow<Object?>(
      context,
      StructureFromTasksScreen(
        onPreview: _previewFromTasks,
        onCommit: _commitFromTasks,
      ),
    );
    if (!mounted || result == null) return;
    if (result is StructureApiError) {
      if (result.isNoAccess) {
        showPmsSnack(context, result.message, error: true);
      } else if (result.isNotFound) {
        showPmsSnack(context, result.notFoundMessage, error: true);
      } else {
        showPmsSnack(context, result.message, error: true);
      }
      return;
    }
    final data = result is Map ? Map<String, dynamic>.from(result) : const <String, dynamic>{};
    final created = asNum(data['created_nodes'])?.toInt() ?? 0;
    final linked = asNum(data['linked_tasks'])?.toInt() ?? 0;
    showPmsSnack(
      context,
      fromTasksResultMessage(createdNodes: created, linkedTasks: linked),
    );
    widget.onStructureReady?.call();
  }

  Future<void> _generate() async {
    final result = await openStructureFlow<Object?>(
      context,
      TowerGenerateScreen(
        onPreview: _previewTower,
        onCreate: _commitTower,
      ),
    );
    if (!mounted || result == null) return;
    if (result is StructureApiError) {
      showPmsSnack(context, result.message, error: true);
      return;
    }
    showPmsSnack(context, 'Tower added.');
    widget.onStructureReady?.call();
  }

  @override
  Widget build(BuildContext context) {
    final canCreate = widget.canCreate;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        const Icon(Icons.view_in_ar_outlined, size: 48, color: AppTheme.muted),
        const SizedBox(height: 12),
        const Text(
          'Set up this project\'s buildings and floors',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          canCreate
              ? 'The 3D model is drawn from the project structure. Generate a tower, build it from your task titles, or add each part by hand.'
              : 'No structure has been set up for this project yet.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.muted),
        ),
        if (canCreate) ...[
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _generate,
                icon: const Icon(Icons.auto_fix_high_outlined, size: 18),
                label: const Text('Generate a tower'),
              ),
              OutlinedButton(
                onPressed: _fromTasks,
                child: const Text('Build from task titles'),
              ),
              if (widget.canOpenStructure && widget.onOpenStructure != null)
                OutlinedButton(
                  onPressed: widget.onOpenStructure,
                  child: const Text('Add manually'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

bool userCanCreateStructure(BuildContext context) {
  final perms = Permissions(context.read<AuthProvider>().user);
  return canStructureAction(perms, 'create');
}