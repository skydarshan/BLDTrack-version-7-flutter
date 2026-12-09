import 'package:avidus_product/features/settings/utils/user_management.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hides super admin role users from management list', () {
    final users = [
      {'name': 'John', 'role': {'name': 'Super Admin'}, 'email': 'john@test.com'},
      {'name': 'Ritu', 'role': {'name': 'Site Engineer'}, 'email': 'ritu@test.com'},
    ];
    final visible = filterUsersForManagement(users);
    expect(visible.length, 1);
    expect(visible.first['email'], 'ritu@test.com');
  });

  test('hides super admin role from roles management list', () {
    final roles = [
      {'name': 'Super Admin', '_id': '1'},
      {'name': 'Site Manager', '_id': '2'},
    ];
    final visible = filterRolesForManagement(roles);
    expect(visible.length, 1);
    expect(visible.first['name'], 'Site Manager');
  });

  test('masks super admin role label in profile UI', () {
    expect(
      displayRoleLabelForUi(roleName: 'Super Admin'),
      'Administrator',
    );
    expect(
      displayRoleLabelForUi(role: {'name': 'Site Manager'}),
      'Site Manager',
    );
  });

  test('canManageUserRecord rejects super admin', () {
    expect(
      canManageUserRecord({'roleName': 'Super Admin'}),
      isFalse,
    );
    expect(
      canManageUserRecord({'role': {'name': 'Super Admin'}}),
      isFalse,
    );
    expect(
      canManageUserRecord({'role': {'name': 'Coordinator'}}),
      isTrue,
    );
  });
}