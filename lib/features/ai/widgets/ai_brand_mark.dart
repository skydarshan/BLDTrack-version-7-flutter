import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// BldTrack AI mark: the app's building glyph on the brand gradient with a
/// spark, so the assistant reads as part of BldTrack rather than a generic bot.
class AiBrandMark extends StatelessWidget {
  const AiBrandMark({super.key, this.size = 56, this.elevated = false});

  final double size;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final radius = size * 0.32;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppTheme.brandGradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1.2),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: AppTheme.brand.withValues(alpha: 0.38),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.apartment_rounded, color: Colors.white, size: size * 0.46),
          Positioned(
            top: size * 0.13,
            right: size * 0.13,
            child: Icon(
              Icons.auto_awesome,
              color: const Color(0xFFFDE68A),
              size: size * 0.26,
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating entry point to the assistant, shown on every signed-in screen.
class AiAssistantFab extends StatefulWidget {
  const AiAssistantFab({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  State<AiAssistantFab> createState() => _AiAssistantFabState();
}

class _AiAssistantFabState extends State<AiAssistantFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _glow.stop();
    } else if (!_glow.isAnimating) {
      _glow.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Open BldTrack AI assistant. Long press and drag to move the icon.',
      child: AnimatedBuilder(
        animation: _glow,
        builder: (context, child) {
          final t = Curves.easeInOut.transform(_glow.value);
          return DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.accent.withValues(alpha: 0.22 + 0.18 * t),
                  blurRadius: 14 + 10 * t,
                  spreadRadius: 1 + 2 * t,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: child,
          );
        },
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onPressed,
            borderRadius: BorderRadius.circular(18),
            child: const AiBrandMark(size: 56),
          ),
        ),
      ),
    );
  }
}
