import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../utils/comment_mentions.dart';

/// Renders comment text with highlighted @mentions.
class CommentBodyText extends StatelessWidget {
  const CommentBodyText({
    super.key,
    required this.body,
    this.users = const [],
    this.style,
    this.mentionStyle,
    this.maxLines,
  });

  final String body;
  final List<MentionUser> users;
  final TextStyle? style;
  final TextStyle? mentionStyle;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyMedium;
    final mention = mentionStyle ??
        base?.copyWith(
          color: AppTheme.brand,
          fontWeight: FontWeight.w700,
        );
    final segments = parseCommentBodyForDisplay(body, users);
    if (segments.isEmpty) return const SizedBox.shrink();

    return Text.rich(
      TextSpan(
        children: [
          for (final seg in segments)
            if (seg.isMention)
              TextSpan(text: '@${seg.value}', style: mention)
            else
              TextSpan(text: seg.value, style: base),
        ],
      ),
      maxLines: maxLines,
    );
  }
}