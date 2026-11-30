import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../models/ai_chat_message.dart';
import 'ai_brand_mark.dart';
import 'ai_markdown.dart';

class AiMessageBubble extends StatelessWidget {
  const AiMessageBubble({super.key, required this.message, this.activity});

  final AiChatMessage message;

  /// Status shown while the assistant's reply is still empty.
  final String? activity;

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.sizeOf(context).width * 0.82;
    if (message.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(maxWidth: maxWidth),
          margin: const EdgeInsets.only(left: 48, bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            gradient: AppTheme.brandGradient,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: SelectableText(
            message.text,
            style: AppTheme.bodySmall.copyWith(color: Colors.white, fontSize: 14.5, height: 1.4),
          ),
        ),
      );
    }

    final waiting = message.text.isEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, right: 24),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AiBrandMark(size: 30),
          const SizedBox(width: 8),
          Flexible(
            child: GestureDetector(
              onLongPress: waiting ? null : () => _copy(context),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: message.isError ? const Color(0xFFFFF1F2) : Colors.white,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(6),
                    topRight: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                    bottomRight: Radius.circular(18),
                  ),
                  border: Border.all(
                    color: message.isError ? const Color(0xFFFECDD3) : AppTheme.border,
                  ),
                  boxShadow: AppTheme.cardShadow,
                ),
                child: waiting
                    ? _Typing(label: activity ?? 'Thinking…')
                    : MarkdownBody(
                        data: repairMarkdownTables(message.text),
                        softLineBreak: true,
                        styleSheet: _style(context),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: message.text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Answer copied')));
  }

  MarkdownStyleSheet _style(BuildContext context) {
    final base = MarkdownStyleSheet.fromTheme(Theme.of(context));
    final body = AppTheme.bodySmall.copyWith(
      color: message.isError ? AppTheme.danger : AppTheme.primary,
      fontSize: 14.5,
      height: 1.45,
    );
    return base.copyWith(
      p: body,
      listBullet: body,
      strong: body.copyWith(fontWeight: FontWeight.w700),
      h1: AppTheme.titleMedium,
      h2: AppTheme.titleMedium,
      h3: AppTheme.titleSmall,
      tableHead: body.copyWith(fontWeight: FontWeight.w700, fontSize: 13),
      tableBody: body.copyWith(fontSize: 13),
      tableBorder: TableBorder.all(color: AppTheme.border, borderRadius: BorderRadius.circular(8)),
      // Intrinsic widths keep words whole; the package then scrolls wide tables sideways.
      tableColumnWidth: const IntrinsicColumnWidth(),
      tableScrollbarThumbVisibility: true,
      tableHeadCellsDecoration: const BoxDecoration(color: AppTheme.brandLight),
      tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      code: body.copyWith(
        fontFamily: 'monospace',
        fontSize: 13,
        backgroundColor: AppTheme.brandLight,
      ),
      blockquoteDecoration: BoxDecoration(
        color: AppTheme.brandLight,
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }
}

class _Typing extends StatefulWidget {
  const _Typing({required this.label});

  final String label;

  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _c,
          builder: (context, _) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 3; i++)
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: AppTheme.brand.withValues(
                      alpha: 0.25 + 0.75 * _pulse((_c.value + i * 0.2) % 1),
                    ),
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            widget.label,
            style: AppTheme.bodySmall.copyWith(color: AppTheme.muted),
          ),
        ),
      ],
    );
  }

  static double _pulse(double t) => t < 0.5 ? t * 2 : (1 - t) * 2;
}
