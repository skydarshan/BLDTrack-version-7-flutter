import 'package:avidus_product/features/pms/utils/task_coordinator_options.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const org = {
    'project_management_config': {
      'task_approval': {
        'enabled': true,
        'steps': 2,
        'approvers': {'step1': 'role_ready'},
      },
    },
  };

  final users = [
    {'_id': 'u1', 'name': 'Himani', 'role': 'role_pm'},
    {'_id': 'u2', 'name': 'Yash', 'role': 'role_ready'},
  ];

  test('filterCoordinatorUsers keeps only Ready-for-completion role', () {
    final filtered = filterCoordinatorUsers(users, org);
    expect(filtered.map((u) => u['_id']), ['u2']);
  });

  test('pickEligibleCoordinatorId skips invalid project manager', () {
    final id = pickEligibleCoordinatorId(
      preferredId: 'u1',
      users: users,
      organization: org,
    );
    expect(id, 'u2');
  });

  test('coordinatorUsersForSite filters by role within site', () {
    final onSite = [
      {...users[0], 'sites': ['site-a']},
      {...users[1], 'sites': ['site-a']},
    ];
    final filtered = coordinatorUsersForSite(
      users: onSite,
      organization: org,
      siteId: 'site-a',
    );
    expect(filtered.map((u) => u['_id']), ['u2']);
  });

  test('coordinatorEligibilityError flags wrong role', () {
    expect(
      coordinatorEligibilityError(
        coordinatorId: 'u1',
        users: users,
        organization: org,
      ),
      isNotNull,
    );
    expect(
      coordinatorEligibilityError(
        coordinatorId: 'u2',
        users: users,
        organization: org,
      ),
      isNull,
    );
  });
}