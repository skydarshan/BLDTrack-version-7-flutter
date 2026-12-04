import 'package:avidus_product/features/pms/utils/constraints.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 11, 13, 10);
  Map<String, dynamic> due(int year, int month, int day) => {
        'due_date': DateTime(year, month, day).toIso8601String(),
      };

  test('matchesDueFilter splits rows into next 7 days, later and no due date', () {
    expect(matchesDueFilter(due(2026, 11, 13), 'week', now), isTrue);
    expect(matchesDueFilter(due(2026, 11, 20), 'week', now), isTrue);
    expect(matchesDueFilter(due(2026, 11, 21), 'week', now), isFalse);
    expect(matchesDueFilter(due(2026, 11, 21), 'later', now), isTrue);
    expect(matchesDueFilter(due(2026, 11, 10), 'week', now), isFalse);
    expect(matchesDueFilter(const {}, 'none', now), isTrue);
    expect(matchesDueFilter(due(2026, 11, 15), 'none', now), isFalse);
    expect(matchesDueFilter(const {}, '', now), isTrue);
  });

  test('countConstraints counts statuses and overdue for one task', () {
    expect(
      countConstraints(const [
        {'status': 'open', 'is_overdue': true},
        {'status': 'open'},
        {'status': 'in_progress'},
        {'status': 'resolved'},
      ]),
      {'open': 2, 'in_progress': 1, 'resolved': 1, 'closed': 0, 'overdue': 1},
    );
  });

  test('constraintSaveBody matches the web create and edit payload', () {
    expect(
      constraintSaveBody(form: {
        'description': '  Material not on site  ',
        'title': '',
        'type': 'material',
        'status': 'open',
        'due_date': '',
        'owner': '',
        'task': '',
        'structure_node': '',
        'resolution_remarks': '',
      }),
      {'description': 'Material not on site', 'type': 'material', 'status': 'open'},
    );

    expect(
      constraintSaveBody(
        form: {
          'description': 'Still blocked',
          'title': '',
          'type': 'other',
          'status': 'resolved',
          'due_date': '',
          'owner': '',
          'task': 'task-1',
          'structure_node': '',
          'resolution_remarks': 'Cleared',
        },
        editing: {
          '_id': 'c1',
          'resolution': {'remarks': ''},
        },
      ),
      {
        'description': 'Still blocked',
        'type': 'other',
        'status': 'resolved',
        'title': '',
        'due_date': null,
        'owner': null,
        'task': 'task-1',
        'structure_node': null,
        'resolution_remarks': 'Cleared',
      },
    );
  });

  test('canRaiseTaskConstraint follows the task row rules', () {
    final task = {
      'status': 'in_progress',
      'project': 'p1',
      'coordinator': 'user-1',
    };
    expect(
      canRaiseTaskConstraint(task, userId: 'other', canCreate: false),
      isFalse,
    );
    expect(
      canRaiseTaskConstraint(task, userId: 'user-1', canCreate: false),
      isTrue,
    );
    expect(
      canRaiseTaskConstraint(task, userId: 'other', canCreate: true),
      isTrue,
    );
    expect(
      canRaiseTaskConstraint(
        {'status': 'cancelled', 'project': 'p1'},
        userId: 'user-1',
        canCreate: true,
      ),
      isFalse,
    );
  });
}
