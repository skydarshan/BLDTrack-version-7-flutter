import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../utils/comment_mentions.dart';
import 'mention_picker_sheet.dart';

/// Comment field with @mention picker sheet (reliable on small screens).
class CommentMentionField extends StatefulWidget {
  const CommentMentionField({
    super.key,
    required this.controller,
    required this.users,
    this.enabled = true,
    this.hintText = 'Write a comment… Use @ to mention someone',
    this.minLines = 1,
    this.maxLines = 4,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final List<MentionUser> users;
  final bool enabled;
  final String hintText;
  final int minLines;
  final int maxLines;
  final bool autofocus;

  @override
  State<CommentMentionField> createState() => _CommentMentionFieldState();
}

class _CommentMentionFieldState extends State<CommentMentionField> {
  final FocusNode _focus = FocusNode();
  MentionQuery? _prevActive;
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant CommentMentionField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChanged);
      widget.controller.addListener(_onTextChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTextChanged);
    _focus.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (!widget.enabled || _sheetOpen) return;
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final caret = sel.isValid ? sel.extentOffset : text.length;
    final active = getActiveMentionQuery(text, caret);

    if (active != null && _prevActive == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openMentionSheet(active));
    }
    _prevActive = active;
    if (mounted) setState(() {});
  }

  Future<void> _openMentionSheet(MentionQuery active) async {
    if (!mounted || _sheetOpen || !widget.enabled) return;
    _sheetOpen = true;
    final picked = await showMentionPickerSheet(
      context,
      users: widget.users,
      initialQuery: active.query,
    );
    _sheetOpen = false;
  if (!mounted) return;
    _prevActive = null;
    if (picked != null) _insertMention(picked);
  }

  void _insertMention(MentionUser user) {
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final caret = sel.isValid ? sel.extentOffset : text.length;
    final inserted = insertMention(text, caret, user);
    widget.controller.value = TextEditingValue(
      text: inserted.value,
      selection: TextSelection.collapsed(offset: inserted.caret),
    );
    _focus.requestFocus();
  }

  MentionQuery? _currentActive() {
    final text = widget.controller.text;
    final sel = widget.controller.selection;
    final caret = sel.isValid ? sel.extentOffset : text.length;
    return getActiveMentionQuery(text, caret);
  }

  @override
  Widget build(BuildContext context) {
    final active = _currentActive();
    final inline = active != null && !_sheetOpen
        ? filterMentionUsers(widget.users, active.query)
        : const <MentionUser>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: widget.controller,
          focusNode: _focus,
          enabled: widget.enabled,
          autofocus: widget.autofocus,
          minLines: widget.minLines,
          maxLines: widget.maxLines,
          decoration: InputDecoration(
            hintText: widget.hintText,
            suffixIcon: widget.enabled && widget.users.isNotEmpty
                ? IconButton(
                    tooltip: 'Mention',
                    icon: const Icon(Icons.alternate_email, size: 20),
                    onPressed: () {
                      final text = widget.controller.text;
                      final next = '$text${text.endsWith(' ') || text.isEmpty ? '' : ' '}@';
                      widget.controller.value = TextEditingValue(
                        text: next,
                        selection: TextSelection.collapsed(offset: next.length),
                      );
                      final active = getActiveMentionQuery(next, next.length);
                      if (active != null) _openMentionSheet(active);
                    },
                  )
                : null,
          ),
          onChanged: (_) => _onTextChanged(),
          onTap: () {
            WidgetsBinding.instance.addPostFrameCallback((_) => _onTextChanged());
          },
        ),
        if (inline.isNotEmpty)
          Material(
            elevation: 6,
            borderRadius: BorderRadius.circular(8),
            child: ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: inline.length.clamp(0, 6),
              itemBuilder: (_, i) {
                final u = inline[i];
                return ListTile(
                  dense: true,
                  title: Text(u.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () => _insertMention(u),
                );
              },
            ),
          ),
        if (widget.users.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'No users available to mention',
              style: TextStyle(fontSize: 12, color: AppTheme.muted),
            ),
          ),
      ],
    );
  }
}