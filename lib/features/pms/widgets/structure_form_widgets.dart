import 'package:flutter/material.dart';

import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../utils/structure_access.dart';

const structureNamePlaceholders = <String, String>{
  'building': 'Tower A',
  'unit': '501A',
  'common_area': 'Lobby',
  'core': 'Lift 1',
  'external_area': 'Clubhouse',
};

const structureCategorySuggestions = <String, List<String>>{
  'unit': ['1BHK', '2BHK', '3BHK', '4BHK', 'Studio'],
  'common_area': ['Lobby', 'Corridor', 'Staircase', 'Lift lobby'],
  'core': ['Lift', 'Staircase', 'Shaft'],
  'building': ['Residential', 'Commercial', 'Clubhouse'],
  'external_area': ['Clubhouse', 'Parking', 'Landscape'],
};

/// Full-screen structure flows (apply template, generate tower, etc.).
class StructureFlowScaffold extends StatelessWidget {
  const StructureFlowScaffold({
    super.key,
    required this.title,
    this.subtitle,
  required this.onClose,
    this.busy = false,
    this.leadingIcon,
    required this.body,
    this.footer,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onClose;
  final bool busy;
  final IconData? leadingIcon;
  final Widget body;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        backgroundColor: AppTheme.card,
        surfaceTintColor: AppTheme.card,
        elevation: 0,
        scrolledUnderElevation: 1,
        leading: IconButton(
          tooltip: 'Close',
          onPressed: busy ? null : onClose,
          icon: const Icon(Icons.close),
        ),
        title: Row(
          children: [
            if (leadingIcon != null) ...[
              Icon(leadingIcon, color: AppTheme.brand, size: 22),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: const TextStyle(fontSize: 12, color: AppTheme.muted, fontWeight: FontWeight.w500),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: body),
          if (footer != null) footer!,
        ],
      ),
    );
  }
}

Future<T?> openStructureFlow<T>(BuildContext context, Widget screen) {
  return Navigator.of(context).push<T>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => screen,
    ),
  );
}

class StructureFormSection extends StatelessWidget {
  const StructureFormSection({super.key, required this.title, this.child});

  final String title;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Row(
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: AppTheme.brand,
            ),
          ),
          if (child != null) ...[const SizedBox(width: 8), child!],
        ],
      ),
    );
  }
}

class StructureBulletList extends StatelessWidget {
  const StructureBulletList({super.key, required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final line in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 7, right: 10),
                  child: Icon(Icons.circle, size: 6, color: AppTheme.muted),
                ),
                Expanded(child: Text(line, style: const TextStyle(height: 1.4))),
              ],
            ),
          ),
      ],
    );
  }
}

class StructureFlowFooter extends StatelessWidget {
  const StructureFlowFooter({
    super.key,
    required this.hint,
    required this.primaryLabel,
    this.secondaryLabel = 'Cancel',
    this.onPrimary,
    this.onSecondary,
    this.primaryEnabled = true,
    this.primaryButtonKey,
  });

  final String hint;
  final String primaryLabel;
  final String secondaryLabel;
  final VoidCallback? onPrimary;
  final VoidCallback? onSecondary;
  final bool primaryEnabled;
  final Key? primaryButtonKey;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.card,
      elevation: 8,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hint.isNotEmpty)
                Text(
                  hint,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.muted),
                ),
              if (hint.isNotEmpty) const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onSecondary,
                      child: Text(secondaryLabel),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: primaryButtonKey,
                      onPressed: primaryEnabled ? onPrimary : null,
                      child: Text(primaryLabel),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Color structureTypeColor(String type) {
  return switch (type) {
    'building' => AppTheme.brand,
    'floor' => AppTheme.info,
    'unit' => AppTheme.success,
    'common_area' => const Color(0xFF0EA5E9),
    'core' => AppTheme.warning,
    'external_area' => AppTheme.orange,
    _ => AppTheme.muted,
  };
}

class StructureTypeChip extends StatelessWidget {
  const StructureTypeChip({super.key, required this.type});

  final String type;

  @override
  Widget build(BuildContext context) {
    final color = structureTypeColor(type);
    final label = structureNodeTypeLabels[type] ?? type;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.softBg(color),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

class StructureLocationTree extends StatelessWidget {
  const StructureLocationTree({
    super.key,
    required this.nodes,
    required this.selected,
    required this.onToggle,
    this.maxHeight = 320,
  });

  final List<Map<String, dynamic>> nodes;
  final Set<String> selected;
  final void Function(String id, String type) onToggle;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    if (nodes.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: AppTheme.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'This project has no structure yet. Add buildings and floors in the Structure tab first.',
          style: TextStyle(color: AppTheme.muted),
        ),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: AppTheme.border),
        borderRadius: BorderRadius.circular(12),
        color: AppTheme.card,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 6),
          shrinkWrap: true,
          itemCount: nodes.length,
          itemBuilder: (context, i) {
            final node = nodes[i];
            final id = idOf(node);
            if (id == null || id.isEmpty) return const SizedBox.shrink();
            final type = node['type']?.toString() ?? '';
            final depth = asNum(node['depth'])?.toInt() ?? 0;
            final isBuilding = type == 'building';
            final name = node['name']?.toString().trim();
            final label = name?.isNotEmpty == true
                ? name!
                : (node['label']?.toString() ?? 'Node');
            final category = node['category']?.toString().trim() ?? '';
            final on = selected.contains(id);
            return Material(
              color: on ? AppTheme.brandLight.withValues(alpha: 0.55) : Colors.transparent,
              child: InkWell(
                onTap: isBuilding ? null : () => onToggle(id, type),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(8 + depth * 14.0, 4, 8, 4),
                  child: Row(
                    children: [
                      Checkbox(
                        value: on,
                        onChanged: isBuilding
                            ? null
                            : (_) => onToggle(id, type),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                      Expanded(
                        child: Text(
                          label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: isBuilding ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (category.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Text(
                          category,
                          style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                        ),
                      ],
                      const SizedBox(width: 6),
                      StructureTypeChip(type: type),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

int countTemplateTaskTree(dynamic tasks) {
  if (tasks is! List) return 0;
  var n = tasks.length;
  for (final raw in tasks) {
    if (raw is Map) n += countTemplateTaskTree(raw['children']);
  }
  return n;
}