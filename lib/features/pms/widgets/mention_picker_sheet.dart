import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../utils/comment_mentions.dart';

/// Mobile @mention picker — search people (web mention menu).
Future<MentionUser?> showMentionPickerSheet(
  BuildContext context, {
  required List<MentionUser> users,
  String initialQuery = '',
}) {
  return showModalBottomSheet<MentionUser>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => MentionPickerSheet(
      users: users,
      initialQuery: initialQuery,
    ),
  );
}

class MentionPickerSheet extends StatefulWidget {
  const MentionPickerSheet({
    super.key,
    required this.users,
    this.initialQuery = '',
  });

  final List<MentionUser> users;
  final String initialQuery;

  @override
  State<MentionPickerSheet> createState() => _MentionPickerSheetState();
}

class _MentionPickerSheetState extends State<MentionPickerSheet> {
  late final TextEditingController _search;
  List<MentionUser> _filtered = const [];

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: widget.initialQuery);
    _apply();
    _search.addListener(_apply);
  }

  @override
  void dispose() {
    _search.removeListener(_apply);
    _search.dispose();
    super.dispose();
  }

  void _apply() {
    setState(() {
      _filtered = filterMentionUsers(widget.users, _search.text);
    });
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        minChildSize: 0.35,
        maxChildSize: 0.9,
        builder: (context, scrollController) {
          return Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Mention someone',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _search,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Type a name or email…',
                    prefixIcon: Icon(Icons.alternate_email),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No matching people',
                          style: TextStyle(color: AppTheme.muted),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollController,
                        itemCount: _filtered.length,
                        itemBuilder: (_, i) {
                          final u = _filtered[i];
                          return ListTile(
                            leading: CircleAvatar(
                              backgroundColor: AppTheme.brand.withValues(alpha: 0.12),
                              child: Text(
                                u.name.isNotEmpty ? u.name[0].toUpperCase() : '?',
                                style: const TextStyle(
                                  color: AppTheme.brand,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            title: Text(u.name),
                            subtitle: u.email.isNotEmpty
                                ? Text(u.email, style: const TextStyle(fontSize: 12))
                                : null,
                            onTap: () => Navigator.pop(context, u),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}