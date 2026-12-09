/// Schedule helpers (web `taskSchedule.js`).

String? delayedByLabel(Map<String, dynamic>? task) {
  final days = task?['delayed_by_days'];
  if (days is! num || days <= 0) return null;
  final n = days.toInt();
  return 'Delayed by $n day${n == 1 ? '' : 's'}';
}

bool isBehindPlan(Map<String, dynamic>? task) {
  final expected = task?['expected_progress'];
  if (expected == null || expected == '') return false;
  final current = (task?['current_progress'] is num)
      ? (task!['current_progress'] as num).toDouble()
      : 0.0;
  final exp = expected is num ? expected.toDouble() : double.tryParse('$expected');
  return exp != null && current < exp;
}

bool isTaskOverdue(Map<String, dynamic>? task) {
  if (task == null || task['due_date'] == null) return false;
  final status = task['status']?.toString() ?? '';
  if (status == 'completed' || status == 'cancelled') return false;
  final due = DateTime.tryParse(task['due_date'].toString());
  if (due == null) return false;
  final endOfDue = DateTime(due.year, due.month, due.day, 23, 59, 59, 999);
  return endOfDue.isBefore(DateTime.now());
}

int? taskOverdueDays(Map<String, dynamic>? task) {
  if (!isTaskOverdue(task)) return null;
  final due = DateTime.tryParse(task!['due_date'].toString());
  if (due == null) return null;
  final endOfDue = DateTime(due.year, due.month, due.day, 23, 59, 59, 999);
  final days = DateTime.now().difference(endOfDue).inDays;
  return days > 0 ? days : 1;
}

String? formatTaskOverdueLabel(Map<String, dynamic>? task) {
  final days = taskOverdueDays(task);
  if (days == null) return null;
  return '$days day${days == 1 ? '' : 's'} overdue';
}