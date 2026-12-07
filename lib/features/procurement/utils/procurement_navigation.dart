import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Pops when the route was pushed; otherwise [fallbackRoute] via `go` (no stale edit stack).
void leaveProcurementFlow(
  BuildContext context, {
  bool result = true,
  String? fallbackRoute,
}) {
  if (context.canPop()) {
    context.pop(result);
    return;
  }
  if (fallbackRoute != null && fallbackRoute.isNotEmpty) {
    context.go(fallbackRoute);
  }
}

void goPoDetailAfterSubmit(BuildContext context, String poId) {
  context.go('/procurement/po/$poId');
}

void leaveRateComparativeAfterDecision(
  BuildContext context, {
  required bool fromRateApprovalsInbox,
}) {
  final route = fromRateApprovalsInbox
      ? '/procurement/rate-approvals'
      : '/procurement/rc';
  // Always replace the editor route — `pop` alone often leaves the same screen on the stack.
  context.go(route);
}