import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../utils/progress_model_plan.dart';
import '../utils/progress_model_view.dart';

/// Drawing-style top-down floor plan (parity with web ProgressModelPlanViewer).
class ProgressModelPlanView extends StatelessWidget {
  const ProgressModelPlanView({
    super.key,
    required this.layout,
    required this.nodes,
    required this.legend,
    required this.onPartTap,
    this.selectedId = '',
  });

  final PlanLayout layout;
  final Map<String, Map<String, dynamic>> nodes;
  final List<Map<String, dynamic>> legend;
  final ValueChanged<String> onPartTap;
  final String selectedId;

  @override
  Widget build(BuildContext context) {
    if (layout.buildings.isEmpty && layout.external.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'No floor layout to draw yet.',
          style: TextStyle(color: AppTheme.muted),
        ),
      );
    }
    return ListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final building in layout.buildings) ...[
          Text(
            building.name,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final floor in building.floors) ...[
            _FloorPlanSheet(
              floor: floor,
              nodes: nodes,
              legend: legend,
              selectedId: selectedId,
              onPartTap: onPartTap,
            ),
            const SizedBox(height: 12),
          ],
        ],
        if (layout.external.isNotEmpty) ...[
          const Text(
            'External areas',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final part in layout.external)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _SimplePlan(
                parts: [part],
                minX: part.x - 0.5,
                minZ: part.z - 0.5,
                spanW: math.max(part.width + 1, 8),
                spanD: math.max(part.depth + 1, 6),
                nodes: nodes,
                legend: legend,
                selectedId: selectedId,
                onPartTap: onPartTap,
              ),
            ),
        ],
      ],
    );
  }
}

class _FloorPlanSheet extends StatelessWidget {
  const _FloorPlanSheet({
    required this.floor,
    required this.nodes,
    required this.legend,
    required this.selectedId,
    required this.onPartTap,
  });

  final PlanFloor floor;
  final Map<String, Map<String, dynamic>> nodes;
  final List<Map<String, dynamic>> legend;
  final String selectedId;
  final ValueChanged<String> onPartTap;

  @override
  Widget build(BuildContext context) {
    final level = floor.level;
    final head = level != null ? 'Level ${formatLevel(level)}' : floor.name;
  return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(head, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        if (floor.name.isNotEmpty && level != null)
          Text(floor.name, style: const TextStyle(color: AppTheme.muted, fontSize: 12)),
        const SizedBox(height: 6),
        _SimplePlan(
          parts: floor.parts,
          cores: floor.cores,
          minX: floor.minX,
          minZ: floor.minZ,
          spanW: floor.spanW,
          spanD: floor.spanD,
          footprintW: floor.footprintW,
          footprintD: floor.footprintD,
          nodes: nodes,
          legend: legend,
          selectedId: selectedId,
          onPartTap: onPartTap,
        ),
      ],
    );
  }
}

class _SimplePlan extends StatelessWidget {
  const _SimplePlan({
    required this.parts,
    required this.minX,
    required this.minZ,
    required this.spanW,
    required this.spanD,
    required this.nodes,
    required this.legend,
    required this.selectedId,
    required this.onPartTap,
    this.cores = const [],
    this.footprintW,
    this.footprintD,
  });

  final List<PlanPart> parts;
  final List<PlanPart> cores;
  final double minX;
  final double minZ;
  final double spanW;
  final double spanD;
  final double? footprintW;
  final double? footprintD;
  final Map<String, Map<String, dynamic>> nodes;
  final List<Map<String, dynamic>> legend;
  final String selectedId;
  final ValueChanged<String> onPartTap;

  @override
  Widget build(BuildContext context) {
    final aspect = spanW / spanD;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: AspectRatio(
        aspectRatio: aspect.clamp(0.45, 2.8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scale = constraints.maxWidth / spanW;
            return Stack(
              children: [
                CustomPaint(
                  size: Size(constraints.maxWidth, constraints.maxHeight),
                  painter: _FloorPlanPainter(
                    parts: parts,
                    cores: cores,
                    minX: minX,
                    minZ: minZ,
                    scale: scale,
                    nodes: nodes,
                    legend: legend,
                    selectedId: selectedId,
                    footprintW: footprintW,
                    footprintD: footprintD,
                  ),
                ),
                for (final part in [...parts, ...cores])
                  _TapRegion(
                    part: part,
                    minX: minX,
                    minZ: minZ,
                    scale: scale,
                    onTap: () => onPartTap(part.id),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TapRegion extends StatelessWidget {
  const _TapRegion({
    required this.part,
    required this.minX,
    required this.minZ,
    required this.scale,
    required this.onTap,
  });

  final PlanPart part;
  final double minX;
  final double minZ;
  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final left = (part.x - minX) * scale;
    final top = (part.z - minZ) * scale;
    return Positioned(
      left: left,
      top: top,
      width: part.width * scale,
      height: part.depth * scale,
      child: Material(
        color: Colors.transparent,
        child: InkWell(onTap: onTap),
      ),
    );
  }
}

class _FloorPlanPainter extends CustomPainter {
  _FloorPlanPainter({
    required this.parts,
    required this.cores,
    required this.minX,
    required this.minZ,
    required this.scale,
    required this.nodes,
    required this.legend,
    required this.selectedId,
    this.footprintW,
    this.footprintD,
  });

  final List<PlanPart> parts;
  final List<PlanPart> cores;
  final double minX;
  final double minZ;
  final double scale;
  final Map<String, Map<String, dynamic>> nodes;
  final List<Map<String, dynamic>> legend;
  final String selectedId;
  final double? footprintW;
  final double? footprintD;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFF94A3B8)
      ..strokeWidth = 1;

    if (footprintW != null && footprintD != null && footprintW! > 0) {
      final r = Rect.fromLTWH(
        (0 - minX) * scale,
        (0 - minZ) * scale,
        footprintW! * scale,
        footprintD! * scale,
      );
      canvas.drawRect(r, edge);
    }

    void drawPart(PlanPart part, {bool faded = false}) {
      if (part.id.isEmpty) return;
      final rect = Rect.fromLTWH(
        (part.x - minX) * scale,
        (part.z - minZ) * scale,
        part.width * scale,
        part.depth * scale,
      );
      final node = nodes[part.id];
      final empty = node == null || node['status']?.toString() == 'no_tasks';
      final color = paintNodeColor(part.id, nodes, legend);
      final fill = Paint()
        ..style = PaintingStyle.fill
        ..color = color.withValues(alpha: faded || empty ? 0.55 : 1);
      canvas.drawRect(rect, fill);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..color = part.id == selectedId ? const Color(0xFF7C3AED) : const Color(0xFF94A3B8)
        ..strokeWidth = part.id == selectedId ? 2 : 1;
      canvas.drawRect(rect, stroke);

      if (part.label.isNotEmpty && rect.width > 28 && rect.height > 20) {
        final tp = TextPainter(
          text: TextSpan(
            text: part.label,
            style: TextStyle(
              color: _textOn(color),
              fontSize: (rect.shortestSide * 0.22).clamp(8, 14),
              fontWeight: FontWeight.w600,
            ),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(maxWidth: rect.width - 4);
        tp.paint(
          canvas,
          Offset(rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2),
        );
      }
    }

    for (final part in parts) {
      drawPart(part);
    }
    for (final core in cores) {
      drawPart(core, faded: true);
    }
  }

  Color _textOn(Color bg) {
    final luminance = bg.computeLuminance();
    return luminance > 0.62 ? const Color(0xFF1E293B) : Colors.white;
  }

  @override
  bool shouldRepaint(covariant _FloorPlanPainter old) =>
      old.parts != parts ||
      old.cores != cores ||
      old.selectedId != selectedId ||
      old.nodes != nodes;
}