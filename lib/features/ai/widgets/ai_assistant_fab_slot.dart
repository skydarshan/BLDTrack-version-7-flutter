import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/providers/auth_provider.dart';
import '../services/ai_model_manager.dart';
import 'ai_brand_mark.dart';

/// Draggable BldTrack AI entry point — tap opens chat, long-press and drag to move.
class AiAssistantFabSlot extends StatefulWidget {
  const AiAssistantFabSlot({super.key, required this.bottomInset});

  /// Used only for the default spot on first launch (above the bottom nav).
  final double bottomInset;

  @override
  State<AiAssistantFabSlot> createState() => _AiAssistantFabSlotState();
}

class _AiAssistantFabSlotState extends State<AiAssistantFabSlot> {
  static const _fabSize = 56.0;
  static const _edge = 8.0;
  static const _normXKey = 'ai_fab_norm_x';
  static const _normYKey = 'ai_fab_norm_y';

  var _warmed = false;
  double? _normX;
  double? _normY;
  Offset? _position;
  var _moving = false;
  Offset? _moveAnchor;

  @override
  void initState() {
    super.initState();
    _loadSavedPosition();
  }

  Future<void> _loadSavedPosition() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _normX = prefs.getDouble(_normXKey);
      _normY = prefs.getDouble(_normYKey);
    });
  }

  Future<void> _persistPosition(_Bounds bounds, Offset pos) async {
    final nx = bounds.normX(pos.dx);
    final ny = bounds.normY(pos.dy);
    _normX = nx;
    _normY = ny;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_normXKey, nx);
    await prefs.setDouble(_normYKey, ny);
  }

  _Bounds _bounds(Size size, EdgeInsets padding) =>
      _Bounds.from(size, padding, _fabSize, _edge);

  Offset _defaultOffset(Size size, _Bounds bounds) => Offset(
        bounds.minX,
        size.height - widget.bottomInset - _fabSize - _edge,
      );

  Offset _resolved(Size size, EdgeInsets padding) {
    final bounds = _bounds(size, padding);
    if (_position != null) return bounds.clamp(_position!);
    if (_normX != null && _normY != null) {
      return bounds.clamp(Offset(
        bounds.minX + _normX! * bounds.spanX,
        bounds.minY + _normY! * bounds.spanY,
      ));
    }
    return bounds.clamp(_defaultOffset(size, bounds));
  }

  void _openAi() {
    if (_moving) return;
    final path = GoRouterState.of(context).uri.path;
    if (path == '/ai') return;
    context.push('/ai');
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.status != AuthStatus.authenticated) {
      _warmed = false;
      return const SizedBox.shrink();
    }

    if (!_warmed) {
      _warmed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<AiModelManager>().ensureInitialized();
      });
    }

    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    final bounds = _bounds(size, padding);
    final pos = _resolved(size, padding);

    return Positioned(
      left: pos.dx,
      top: pos.dy,
      child: Material(
        type: MaterialType.transparency,
        elevation: 8,
        child: GestureDetector(
          onLongPressStart: (_) {
            _moveAnchor = pos;
            setState(() => _moving = true);
          },
          onLongPressMoveUpdate: (details) {
            if (!_moving || _moveAnchor == null) return;
            setState(() {
              _position = bounds.clamp(_moveAnchor! + details.offsetFromOrigin);
            });
          },
          onLongPressEnd: (_) {
            final saved = _position;
            setState(() => _moving = false);
            _moveAnchor = null;
            if (saved != null) {
              _persistPosition(bounds, saved);
            }
          },
          onLongPressCancel: () {
            setState(() => _moving = false);
            _moveAnchor = null;
          },
          child: IgnorePointer(
            ignoring: _moving,
            child: AiAssistantFab(onPressed: _openAi),
          ),
        ),
      ),
    );
  }
}

class _Bounds {
  const _Bounds({
    required this.minX,
    required this.minY,
    required this.maxX,
    required this.maxY,
  });

  final double minX;
  final double minY;
  final double maxX;
  final double maxY;

  double get spanX => (maxX - minX).clamp(1, double.infinity);
  double get spanY => (maxY - minY).clamp(1, double.infinity);

  factory _Bounds.from(Size size, EdgeInsets padding, double fab, double edge) {
    return _Bounds(
      minX: padding.left + edge,
      minY: padding.top + edge,
      maxX: size.width - padding.right - fab - edge,
      maxY: size.height - padding.bottom - fab - edge,
    );
  }

  Offset clamp(Offset p) => Offset(
        p.dx.clamp(minX, maxX),
        p.dy.clamp(minY, maxY),
      );

  double normX(double x) => ((x - minX) / spanX).clamp(0.0, 1.0);
  double normY(double y) => ((y - minY) / spanY).clamp(0.0, 1.0);
}