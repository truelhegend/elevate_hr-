import 'package:flutter_test/flutter_test.dart';

import 'package:elevate_hr/core/data/models/report.dart';
import 'package:elevate_hr/core/data/models/user.dart';
import 'package:elevate_hr/features/reports/report_routing.dart';

void main() {
  group('Report parsing', () {
    test('reads the inbox payload shape', () {
      final report = Report.fromJson({
        'id': 'r1',
        'title': 'Marketing attendance',
        'reportType': 'ATTENDANCE',
        'periodStart': '2026-12-01',
        'periodEnd': '2026-12-06',
        'department': 'Marketing',
        'summary': {
          'metrics': {'Present': 10, 'Absent': 1},
          'columns': ['Name', 'Status'],
          'rows': [
            {'Name': 'Ashley Thomas', 'Status': 'PRESENT'},
          ],
        },
        'notes': 'Week one',
        'status': 'SENT',
        'createdAt': '2026-12-06T08:30:00.000Z',
        'senderId': 'u2',
        'senderName': 'Emily Davis',
        'senderRole': 'DEPARTMENT_MANAGER',
        'senderDepartment': 'Marketing',
        'recipientId': 'u1',
        'recipientName': 'James Wilson',
      });

      expect(report.type, ReportType.attendance);
      expect(report.isUnread, isTrue);
      expect(report.metrics['Present'], 10);
      expect(report.columns, ['Name', 'Status']);
      expect(report.rows.single['Name'], 'Ashley Thomas');
      expect(report.department, 'Marketing');
    });

    test('falls back to the custom type for unknown values', () {
      expect(ReportType.parse('SOMETHING'), ReportType.custom);
      expect(ReportType.parse(null), ReportType.custom);
    });

    test('reads the report request payload shape', () {
      final request = ReportRequest.fromJson({
        'id': 'q1',
        'title': 'Monthly HR headcount',
        'notes': 'Per department',
        'status': 'PENDING',
        'createdAt': '2026-12-06T08:30:00.000Z',
        'updatedAt': '2026-12-06T08:30:00.000Z',
        'requestedById': 'u2',
        'requestedByName': 'James Wilson',
        'requestedByRole': 'SENIOR_MANAGER',
        'requestedFromId': 'u3',
        'requestedFromName': 'Sarah Johnson',
      });

      expect(request.isPending, isTrue);
      expect(request.requestedByName, 'James Wilson');
      expect(request.notes, 'Per department');
    });
  });

  group('Report routing', () {
    test('department managers can only send to their senior manager', () {
      final emily = _user('u2', UserRole.departmentManager, managerId: 'u1');
      final james = _user('u1', UserRole.seniorManager);
      final other = _user('u4', UserRole.seniorManager);

      expect(ReportRouting.canSend(emily, james), isTrue);
      expect(ReportRouting.canSend(emily, other), isFalse);
      expect(ReportRouting.canRequest(emily, james), isTrue);
    });

    test('CEO and senior managers report in one direction only', () {
      final ceo = _user('ceo', UserRole.ceo);
      final senior = _user('u1', UserRole.seniorManager);

      expect(ReportRouting.canSend(ceo, senior), isTrue);
      expect(ReportRouting.canSend(senior, ceo), isTrue);
      expect(
        ReportRouting.canSend(ceo, _user('e1', UserRole.employee)),
        isFalse,
      );
      expect(
        ReportRouting.canSend(senior, _user('e1', UserRole.employee)),
        isFalse,
      );
    });

    test('HR sends to senior managers and requests from them', () {
      final hr = _user('hr', UserRole.admin, department: 'Human Resources');
      final senior = _user('u1', UserRole.seniorManager);

      expect(ReportRouting.canSend(hr, senior), isTrue);
      expect(ReportRouting.canRequest(hr, senior), isFalse);
      expect(ReportRouting.canRequest(senior, hr), isTrue);
    });

    test('employees do not use the report flow', () {
      final employee = _user('e1', UserRole.employee);
      expect(ReportRouting.canUseReports(employee), isFalse);
      expect(
        ReportRouting.canSend(employee, _user('u1', UserRole.ceo)),
        isFalse,
      );
    });
  });
}

User _user(
  String id,
  UserRole role, {
  String? managerId,
  String department = 'Engineering',
}) {
  return User(
    id: id,
    firstName: 'Test',
    lastName: id,
    email: '$id@elevatehr.com',
    employeeId: id,
    department: department,
    position: 'Member',
    role: role,
    managerId: managerId,
  );
}
