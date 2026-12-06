import 'package:flutter_test/flutter_test.dart';

import 'package:elevate_hr/core/data/models/user.dart';

void main() {
  group('UserRole parsing', () {
    test('parses both management tiers', () {
      expect(
        User.fromJson({..._profile, 'role': 'SENIOR_MANAGER'}).role,
        UserRole.seniorManager,
      );
      expect(
        User.fromJson({..._profile, 'role': 'DEPARTMENT_MANAGER'}).role,
        UserRole.departmentManager,
      );
    });

    test('keeps backwards compatibility with the old MANAGER role', () {
      expect(
        User.fromJson({..._profile, 'role': 'MANAGER'}).role,
        UserRole.departmentManager,
      );
    });

    test('serializes the enum using the database labels', () {
      final senior = User.fromJson({..._profile, 'role': 'SENIOR_MANAGER'});
      final department = User.fromJson({
        ..._profile,
        'role': 'DEPARTMENT_MANAGER',
      });

      expect(senior.toJson()['role'], 'SENIOR_MANAGER');
      expect(department.toJson()['role'], 'DEPARTMENT_MANAGER');
    });

    test('exposes tier capabilities', () {
      expect(UserRole.employee.isManagement, isFalse);
      expect(UserRole.departmentManager.isManagement, isTrue);
      expect(UserRole.departmentManager.isSeniorManagement, isFalse);
      expect(UserRole.seniorManager.isSeniorManagement, isTrue);
      expect(UserRole.ceo.isSeniorManagement, isTrue);
      expect(UserRole.admin.isHr, isTrue);
      expect(UserRole.employee.canPostAnnouncements, isFalse);
      expect(UserRole.seniorManager.canPostAnnouncements, isTrue);
    });
  });
}

const _profile = {
  'id': '00000000-0000-0000-0000-000000000001',
  'first_name': 'Test',
  'last_name': 'User',
  'email': 'test@elevatehr.com',
  'employee_id': 'EMP999',
  'department': 'Engineering',
  'position': 'Engineer',
};
