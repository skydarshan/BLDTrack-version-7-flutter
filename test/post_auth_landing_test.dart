import 'package:avidus_product/core/org/org_modules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const orgThree = {
    'modules': {
      'procurement': {'enabled': true},
      'inventory': {'enabled': true},
      'project_management': {'enabled': true},
    },
  };

  const orgOne = {
    'modules': {
      'procurement': {'enabled': true},
      'inventory': {'enabled': false},
      'project_management': {'enabled': false},
    },
  };

  test('postAuthLandingPath opens common hub when several modules enabled', () {
    expect(postAuthLandingPath(organization: orgThree), workspaceHubPath);
    expect(
      postAuthLandingPath(
        organization: orgThree,
        preferredWorkspace: 'project_management',
      ),
      workspaceHubPath,
    );
  });

  test('postAuthLandingPath opens module home when only one enabled', () {
    expect(postAuthLandingPath(organization: orgOne), '/home');
  });

  test('postAuthLandingPath skips hub when only one module enabled', () {
    expect(postAuthLandingPath(organization: orgOne), isNot(workspaceHubPath));
  });
}