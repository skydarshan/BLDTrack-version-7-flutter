import 'package:flutter/material.dart';

import '../../../core/network/api_helpers.dart';
import '../../../core/theme/app_theme.dart';
import '../utils/comment_mentions.dart';
import '../widgets/comment_body_text.dart';
import '../widgets/comment_mention_field.dart';
import '../widgets/media_widgets.dart';
import 'pms_widgets.dart';

/// Project/task comments — compose on top, @mentions (web `CommentsSection`).
class ProjectCommentsSection extends StatelessWidget {
  const ProjectCommentsSection({
    super.key,
    required this.comments,
    required this.mentionUsers,
    required this.controller,
    required this.busy,
    required this.canComment,
    required this.restrictedMessage,
    required this.authInitial,
    required this.onSend,
    required this.onEdit,
    required this.onDelete,
    required this.owns,
    this.error,
    this.onRetry,
    this.composeHint = 'Write a site update or @mention the team…',
  });

  final List<Map<String, dynamic>> comments;
  final List<MentionUser> mentionUsers;
  final TextEditingController controller;
  final bool busy;
  final bool canComment;
  final String restrictedMessage;
  final String authInitial;
  final VoidCallback onSend;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final ValueChanged<Map<String, dynamic>> onDelete;
  final bool Function(Map<String, dynamic> row) owns;
  final String? error;
  final VoidCallback? onRetry;
  final String composeHint;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: ErrorBanner(message: error!, onRetry: busy ? null : onRetry),
          ),
        if (canComment)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Avatar(label: authInitial),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CommentMentionField(
                        controller: controller,
                        users: mentionUsers,
                        enabled: !busy,
                        hintText: composeHint,
                        minLines: 2,
                        maxLines: 5,
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: busy ? null : onSend,
                          icon: busy
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.send, size: 16),
                          label: const Text('Send'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else if (restrictedMessage.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: _RestrictedBanner(message: restrictedMessage),
          ),
        Expanded(
          child: comments.isEmpty
              ? const Center(
                  child: Text(
                    'No comments yet',
                    style: TextStyle(color: AppTheme.muted),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  itemCount: comments.length,
                  itemBuilder: (context, i) {
                    final row = comments[i];
                    final users = mentionUsersForComment(mentionUsers, row);
                    return _CommentTile(
                      row: row,
                      mentionUsers: users,
                      mine: owns(row),
                      busy: busy,
                      onEdit: () => onEdit(row),
                      onDelete: () => onDelete(row),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.row,
    required this.mentionUsers,
    required this.mine,
    required this.busy,
    required this.onEdit,
    required this.onDelete,
  });

  final Map<String, dynamic> row;
  final List<MentionUser> mentionUsers;
  final bool mine;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final photos = row['photos'] is List ? row['photos'] as List : const [];
    final body = row['body']?.toString().trim() ?? '';
    final author = labelOf(row['created_by']);
    final initial = author.isNotEmpty ? author[0].toUpperCase() : '?';

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Avatar(label: initial),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: DefaultTextStyle.of(context).style,
                          children: [
                            TextSpan(
                              text: author,
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            TextSpan(
                              text:
                                  '  ·  ${formatDateTime(row['updatedAt'] ?? row['createdAt'])}',
                              style: const TextStyle(
                                color: AppTheme.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (mine)
                      PopupMenuButton<String>(
                        enabled: !busy,
                        onSelected: (value) {
                          if (value == 'edit') onEdit();
                          if (value == 'delete') onDelete();
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete', style: TextStyle(color: AppTheme.danger)),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                if (body.isEmpty && photos.isEmpty)
                  const Text('—', style: TextStyle(color: AppTheme.muted))
                else if (body.isNotEmpty)
                  CommentBodyText(body: body, users: mentionUsers),
                if (body.isEmpty && photos.isNotEmpty)
                  const Text('Photo comment', style: TextStyle(color: AppTheme.muted)),
                for (final photo in photos)
                  if (attachmentUrl(photo).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => openAttachment(context, attachmentUrl(photo)),
                        child: Text(attachmentName(photo)),
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 18,
      backgroundColor: AppTheme.brand.withValues(alpha: 0.15),
      child: Text(
        label,
        style: const TextStyle(
          color: AppTheme.brand,
          fontWeight: FontWeight.w800,
          fontSize: 14,
        ),
      ),
    );
  }
}

class _RestrictedBanner extends StatelessWidget {
  const _RestrictedBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.border.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lock_outline, size: 18, color: AppTheme.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 13, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}