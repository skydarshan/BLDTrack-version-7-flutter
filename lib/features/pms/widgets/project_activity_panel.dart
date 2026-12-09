import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Overview activity — Comments / Gallery / History (web `ProjectActivityPanel`).
class ProjectActivityPanel extends StatefulWidget {
  const ProjectActivityPanel({
    super.key,
    required this.commentsChild,
    required this.galleryChild,
    required this.historyChild,
    this.commentsCount = 0,
    this.onSubTabChanged,
  });

  final Widget commentsChild;
  final Widget galleryChild;
  final Widget historyChild;
  final int commentsCount;
  final ValueChanged<int>? onSubTabChanged;

  @override
  State<ProjectActivityPanel> createState() => _ProjectActivityPanelState();
}

class _ProjectActivityPanelState extends State<ProjectActivityPanel>
    with SingleTickerProviderStateMixin {
  late final TabController _inner;

  @override
  void initState() {
    super.initState();
    _inner = TabController(length: 3, vsync: this);
    _inner.addListener(_notifySubTab);
  }

  void _notifySubTab() {
    if (_inner.indexIsChanging) return;
    widget.onSubTabChanged?.call(_inner.index);
  }

  @override
  void dispose() {
    _inner.removeListener(_notifySubTab);
    _inner.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.commentsCount;
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Text(
              'Activity',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ),
          TabBar(
            controller: _inner,
            labelColor: AppTheme.brand,
            unselectedLabelColor: AppTheme.muted,
            indicatorColor: AppTheme.brand,
            isScrollable: true,
            tabs: [
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Comments'),
                    if (count > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.brand.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$count',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.brand,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Tab(text: 'Gallery'),
              const Tab(text: 'History'),
            ],
          ),
          SizedBox(
            height: MediaQuery.sizeOf(context).height.clamp(420, 640).toDouble(),
            child: TabBarView(
              controller: _inner,
              children: [
                widget.commentsChild,
                widget.galleryChild,
                widget.historyChild,
              ],
            ),
          ),
        ],
      ),
    );
  }
}