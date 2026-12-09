// Task schedule helpers for forms — mirrors web `taskDateBounds.js`.

class TaskDateBounds {
  const TaskDateBounds({
    this.projectMin = '',
    this.projectMax = '',
    this.parentMin = '',
    this.parentMax = '',
    this.min = '',
    this.max = '',
  });

  final String projectMin;
  final String projectMax;
  final String parentMin;
  final String parentMax;
  final String min;
  final String max;
}

String taskToYmd(dynamic value) {
  if (value == null) return '';
  final raw = value.toString();
  final match = RegExp(r'^\d{4}-\d{2}-\d{2}').firstMatch(raw);
  if (match != null) return raw.substring(0, 10);
  final d = DateTime.tryParse(raw);
  if (d == null) return '';
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

String _maxYmd(Iterable<String> values) {
  final dates = values.where((v) => v.isNotEmpty).toList()..sort();
  return dates.isEmpty ? '' : dates.last;
}

String _minYmd(Iterable<String> values) {
  final dates = values.where((v) => v.isNotEmpty).toList()..sort();
  return dates.isEmpty ? '' : dates.first;
}

TaskDateBounds resolveTaskDateBounds({
  Map<String, dynamic>? project,
  Map<String, dynamic>? parent,
}) {
  final timeline = project?['timeline'];
  final projectMin = timeline is Map
      ? taskToYmd(timeline['start_date'])
      : taskToYmd(project?['start_date']);
  final projectMax = timeline is Map
      ? taskToYmd(timeline['end_date'])
      : taskToYmd(project?['end_date']);
  final parentMin = taskToYmd(parent?['start_date']);
  final parentMax = taskToYmd(parent?['due_date']);
  return TaskDateBounds(
    projectMin: projectMin,
    projectMax: projectMax,
    parentMin: parentMin,
    parentMax: parentMax,
    min: _maxYmd([projectMin, parentMin]),
    max: _minYmd([projectMax, parentMax]),
  );
}

String taskDateBoundsHint(TaskDateBounds? bounds) {
  if (bounds == null) return '';
  final parts = <String>[];
  if (bounds.parentMin.isNotEmpty || bounds.parentMax.isNotEmpty) {
    parts.add(
      'Parent: ${bounds.parentMin.isEmpty ? '…' : bounds.parentMin} → '
      '${bounds.parentMax.isEmpty ? '…' : bounds.parentMax}',
    );
  }
  if (bounds.projectMin.isNotEmpty || bounds.projectMax.isNotEmpty) {
    parts.add(
      'Project: ${bounds.projectMin.isEmpty ? '…' : bounds.projectMin} → '
      '${bounds.projectMax.isEmpty ? '…' : bounds.projectMax}',
    );
  }
  return parts.join(' · ');
}

void validateTaskDatesAgainstBounds({
  required String? startDate,
  required String? dueDate,
  required TaskDateBounds bounds,
  required void Function(String field, String? message) setError,
}) {
  final start = taskToYmd(startDate);
  final due = taskToYmd(dueDate);
  final min = bounds.min;
  final max = bounds.max;

  if (start.isNotEmpty && due.isNotEmpty && due.compareTo(start) < 0) {
    setError('dueDate', 'Due date cannot be before start date');
  }
  if (start.isNotEmpty && min.isNotEmpty && start.compareTo(min) < 0) {
    if (bounds.parentMin.isNotEmpty && start.compareTo(bounds.parentMin) < 0) {
      setError('startDate', 'Cannot be before parent start (${bounds.parentMin})');
    } else if (bounds.projectMin.isNotEmpty && start.compareTo(bounds.projectMin) < 0) {
      setError('startDate', 'Cannot be before project start (${bounds.projectMin})');
    } else {
      setError('startDate', 'Cannot be before $min');
    }
  }
  if (due.isNotEmpty && max.isNotEmpty && due.compareTo(max) > 0) {
    if (bounds.parentMax.isNotEmpty && due.compareTo(bounds.parentMax) > 0) {
      setError('dueDate', 'Cannot be after parent due date (${bounds.parentMax})');
    } else if (bounds.projectMax.isNotEmpty && due.compareTo(bounds.projectMax) > 0) {
      setError('dueDate', 'Cannot be after project end (${bounds.projectMax})');
    } else {
      setError('dueDate', 'Cannot be after $max');
    }
  }
  if (start.isNotEmpty && max.isNotEmpty && start.compareTo(max) > 0) {
    setError('startDate', 'Cannot be after $max');
  }
  if (due.isNotEmpty && min.isNotEmpty && due.compareTo(min) < 0) {
    setError('dueDate', 'Cannot be before $min');
  }
}