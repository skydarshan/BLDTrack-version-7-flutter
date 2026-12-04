import 'package:flutter/foundation.dart';

import '../../core/config/mobile_feature_flags.dart';
import 'services/pms_services.dart';

/// Unified **Actions** inbox badge (`/pms/actions`) plus task-tab badge (`/pms/approvals`).
class ApprovalsInboxBadge extends ChangeNotifier {
  ApprovalsInboxBadge(this._pms);

  final PmsServices _pms;
  int _count = 0;
  int _taskTabCount = 0;
  bool _refreshing = false;
  bool _queued = false;

  /// All pending approval types (DPR, documents, procurement, …).
  int get count => _count;

  /// Step 1 + Step 2 task completion queues only (matches Task Approvals tab).
  int get taskTabCount => _taskTabCount;

  static const _actionsInboxTypes =
      'dpr,task_completion,document,snag,attendance,requisition_request,rate_comparative';

  Future<void> refresh() async {
    if (_refreshing) {
      _queued = true;
      return;
    }
    do {
      _queued = false;
      _refreshing = true;
      try {
        final taskCountFuture =
            _pms.approvals.inboxCount(types: 'task_completion');
        final inboxFuture = MobileFeatureFlags.approvalsInboxEnabled
            ? _pms.approvals.inboxCount(types: _actionsInboxTypes)
            : Future<int>.value(0);
        final results = await Future.wait<int>([taskCountFuture, inboxFuture]);
        _taskTabCount = results[0];
        _count = results[1];
      } catch (_) {
        _taskTabCount = 0;
        _count = 0;
      }
      _refreshing = false;
      notifyListeners();
    } while (_queued);
  }
}