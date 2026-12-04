import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../utils/progress_model_3d.dart';
import '../utils/progress_model_grid.dart';
import '../utils/progress_model_view.dart';

const _selectColor = Color(0xFF7C3AED);
const _edgeColor = Color(0xFF94A3B8);
const _stageBg = Color(0xFFF8FAFC);

/// On-device 3D progress model (parity with web `ProgressModelViewer.jsx`).
class ProgressModel3DView extends StatefulWidget {
  const ProgressModel3DView({
    super.key,
    required this.model,
    required this.nodes,
    required this.legend,
    required this.onPartTap,
    this.selectedId = '',
    this.buildingFilter = '',
    this.maxLevel,
    this.height = 360,
  });

  final Map<String, dynamic>? model;
  final Map<String, Map<String, dynamic>> nodes;
  final List<Map<String, dynamic>> legend;
  final ValueChanged<String> onPartTap;
  final String selectedId;
  final String buildingFilter;
  final num? maxLevel;
  final double height;

  @override
  State<ProgressModel3DView> createState() => _ProgressModel3DViewState();
}

class _ProgressModel3DViewState extends State<ProgressModel3DView> {
  double _yaw = 0.65;
  double _pitch = 0.35;
  double _scale = 1.0;
  Offset _panBase = Offset.zero;
  double _yawBase = 0;
  double _pitchBase = 0;

  void _resetCamera() {
    setState(() {
      _yaw = 0.65;
      _pitch = 0.35;
      _scale = 1.0;
    });
  }

  List<ModelBoxPart> get _parts => modelBoxParts(
        widget.model,
        buildingFilter: widget.buildingFilter,
        maxLevel: widget.maxLevel,
      );

  Color _partColor(ModelBoxPart part) {
    final n = widget.nodes[part.nodeId];
    final raw = n?['color']?.toString();
    if (raw != null && raw.isNotEmpty) {
      final v = colorValueFromHex(raw);
      if (v != null) return Color(v);
    }
    final status = n?['status']?.toString() ?? 'no_tasks';
    final fallback = colorValueFromHex(legendColor(widget.legend, status) ?? gridFallbackColor);
    return Color(fallback ?? 0xFFE5E7EB);
  }

  double _partOpacity(ModelBoxPart part) {
    final n = widget.nodes[part.nodeId];
    if (part.isCore) return 0.55;
    if (n == null || n['status']?.toString() == 'no_tasks') return 0.55;
    return 1;
  }

  bool _isSelected(ModelBoxPart part) {
    final id = widget.selectedId;
    if (id.isEmpty) return false;
    return id == part.nodeId || id == part.floorId || id == part.buildingId;
  }

  @override
  Widget build(BuildContext context) {
    final parts = _parts;
    if (parts.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: const Center(child: Text('No 3D layout for this project yet.')),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _resetCamera,
            icon: const Icon(Icons.center_focus_strong_outlined, size: 18),
            label: const Text('Reset view'),
          ),
        ),
        SizedBox(
          height: widget.height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                onScaleStart: (d) {
                  _panBase = d.focalPoint;
                  _yawBase = _yaw;
                  _pitchBase = _pitch;
                },
                onScaleUpdate: (d) {
                  setState(() {
                    _scale = (_scale * d.scale).clamp(0.35, 4.0);
                    final delta = d.focalPoint - _panBase;
                    _yaw = _yawBase + delta.dx * 0.01;
                    _pitch = (_pitchBase + delta.dy * 0.01).clamp(-1.2, 1.2);
                  });
                },
                onTapUp: (d) {
                  final hit = _hitTest(d.localPosition, Size(constraints.maxWidth, widget.height), parts);
                  widget.onPartTap(hit ?? '');
                },
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ColoredBox(
                    color: _stageBg,
                    child: CustomPaint(
                      size: Size(constraints.maxWidth, widget.height),
                      painter: _ModelPainter(
                        parts: parts,
                        colorFor: _partColor,
                        opacityFor: _partOpacity,
                        isSelected: _isSelected,
                        yaw: _yaw,
                        pitch: _pitch,
                        scale: _scale,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'Drag to rotate · Pinch to zoom · Tap a block for tasks',
            style: TextStyle(fontSize: 12, color: AppTheme.muted),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  String? _hitTest(Offset tap, Size size, List<ModelBoxPart> parts) {
    final painter = _ModelPainter(
      parts: parts,
      colorFor: _partColor,
      opacityFor: _partOpacity,
      isSelected: _isSelected,
      yaw: _yaw,
      pitch: _pitch,
      scale: _scale,
    );
    String? bestId;
    var bestDist = double.infinity;
    for (final part in parts) {
      final center = painter.projectPoint(
        part.centerX,
        part.centerY,
        part.centerZ,
        size,
      );
      final dist = (center - tap).distance;
      if (dist < math.max(24, part.width * painter.unitScale) && dist < bestDist) {
        bestDist = dist;
        bestId = part.nodeId;
      }
    }
    return bestId;
  }
}

class _ProjPoint {
  const _ProjPoint(this.offset, this.depth);

  final Offset offset;
  final double depth;
}

class _ModelPainter extends CustomPainter {
  _ModelPainter({
    required this.parts,
    required this.colorFor,
    required this.opacityFor,
    required this.isSelected,
    required this.yaw,
    required this.pitch,
    required this.scale,
  });

  final List<ModelBoxPart> parts;
  final Color Function(ModelBoxPart) colorFor;
  final double Function(ModelBoxPart) opacityFor;
  final bool Function(ModelBoxPart) isSelected;
  final double yaw;
  final double pitch;
  final double scale;

  double _unitScale = 1;
  Offset _center = Offset.zero;
  Size _size = Size.zero;

  Offset projectPoint(double x, double y, double z, Size size) {
    _size = size;
    _computeFit();
    return _project(x, y, z).offset;
  }

  _ProjPoint _project(double x, double y, double z) {
    final (vx, vy, vz) = _transform(x, y, z);
    return _ProjPoint(
      Offset(_center.dx + vx * _unitScale, _center.dy - vy * _unitScale),
      vz,
    );
  }

  void _computeFit() {
    final bounds = modelBounds(parts);
    if (bounds == null) {
      _unitScale = 1;
      _center = Offset(_size.width / 2, _size.height * 0.55);
      return;
    }
    final spanX = bounds.maxX - bounds.minX;
    final spanY = bounds.maxY - bounds.minY;
    final spanZ = bounds.maxZ - bounds.minZ;
    final extent = math.max(spanX, math.max(spanY, spanZ * 0.7));
    _unitScale = (_size.shortestSide * 0.72 / math.max(extent, 6)) * scale;
    final cx = (bounds.minX + bounds.maxX) / 2;
    final cy = (bounds.minY + bounds.maxY) / 2;
    final cz = (bounds.minZ + bounds.maxZ) / 2;
    final (vx, vy, _) = _transform(cx, cy, cz);
    _center = Offset(_size.width / 2 - vx * _unitScale, _size.height * 0.56 + vy * _unitScale);
  }

  (double, double, double) _transform(double x, double y, double z) {
    final cy = math.cos(yaw);
    final sy = math.sin(yaw);
    final rx = x * cy - z * sy;
    final rz = x * sy + z * cy;
    final cx = math.cos(pitch);
    final sx = math.sin(pitch);
    final ry = y * cx - rz * sx;
    final vz = y * sx + rz * cx;
    return (rx, ry, vz);
  }

  @override
  void paint(Canvas canvas, Size size) {
    _size = size;
    _computeFit();

    final ground = Paint()..color = const Color(0xFFE2E8F0);
    canvas.drawRect(Rect.fromLTWH(0, size.height * 0.78, size.width, size.height * 0.22), ground);

    final faces = <_Face>[];
    for (final part in parts) {
      final color = colorFor(part).withValues(alpha: opacityFor(part));
      final selected = isSelected(part);
      final outline = selected ? _selectColor : _edgeColor;
      faces.addAll(_boxFaces(part, color, outline, selected));
    }
    faces.sort((a, b) => a.depth.compareTo(b.depth));
    for (final face in faces) {
      canvas.drawPath(face.path, face.fill);
      canvas.drawPath(face.path, face.stroke);
    }
  }

  List<_Face> _boxFaces(ModelBoxPart p, Color fillColor, Color strokeColor, bool selected) {
    final x0 = p.minX;
    final y0 = p.minY;
    final z0 = p.minZ;
    final x1 = p.minX + p.width;
    final y1 = p.minY + p.height;
    final z1 = p.minZ + p.depth;
    final corners = <(double, double, double)>[
      (x0, y0, z0),
      (x1, y0, z0),
      (x1, y1, z0),
      (x0, y1, z0),
      (x0, y0, z1),
      (x1, y0, z1),
      (x1, y1, z1),
      (x0, y1, z1),
    ];
    final proj = corners.map((c) => _project(c.$1, c.$2, c.$3)).toList();
    Offset off(int i) => proj[i].offset;
    double depth(int a, int b, int c) => (proj[a].depth + proj[b].depth + proj[c].depth) / 3;

    _Face make(List<int> idx, double shade) {
      final path = Path()
        ..moveTo(off(idx[0]).dx, off(idx[0]).dy)
        ..lineTo(off(idx[1]).dx, off(idx[1]).dy)
        ..lineTo(off(idx[2]).dx, off(idx[2]).dy)
        ..lineTo(off(idx[3]).dx, off(idx[3]).dy)
        ..close();
      final fill = Paint()
        ..color = Color.lerp(fillColor, Colors.black, shade * 0.15) ?? fillColor
        ..style = PaintingStyle.fill;
      final stroke = Paint()
        ..color = strokeColor
        ..strokeWidth = selected ? 1.6 : 0.8
        ..style = PaintingStyle.stroke;
      return _Face(path, fill, stroke, depth(idx[0], idx[1], idx[2]));
    }

    return [
      make([0, 1, 2, 3], 0.08),
      make([4, 5, 6, 7], 0.0),
      make([0, 1, 5, 4], 0.14),
      make([2, 3, 7, 6], 0.18),
      make([1, 2, 6, 5], 0.22),
      make([3, 0, 4, 7], 0.12),
    ];
  }

  @override
  bool shouldRepaint(covariant _ModelPainter oldDelegate) {
    return oldDelegate.yaw != yaw ||
        oldDelegate.pitch != pitch ||
        oldDelegate.scale != scale ||
        oldDelegate.parts != parts;
  }

  double get unitScale => _unitScale;
}

class _Face {
  _Face(this.path, this.fill, this.stroke, this.depth);

  final Path path;
  final Paint fill;
  final Paint stroke;
  final double depth;
}