import '../../core/data/models/user.dart';

/// Client mirror of the report routing rules in `20261207093000_reports.sql`.
///
/// The database remains authoritative; this only decides who appears in the
/// recipient picker so the UI never offers an action that would be rejected.
class ReportRouting {
  ReportRouting._();

  static bool canSend(User me, User peer) {
    if (me.id == peer.id) return false;

    switch (me.role) {
      case UserRole.ceo:
        return peer.role == UserRole.seniorManager;
      case UserRole.seniorManager:
        return peer.role == UserRole.ceo;
      case UserRole.departmentManager:
        return peer.role == UserRole.seniorManager &&
            me.managerId != null &&
            peer.id == me.managerId;
      case UserRole.admin:
        return peer.role == UserRole.seniorManager;
      case UserRole.employee:
        return false;
    }
  }

  static bool canRequest(User me, User peer) {
    if (me.id == peer.id) return false;

    switch (me.role) {
      case UserRole.seniorManager:
        return peer.role == UserRole.admin ||
            peer.department == 'Human Resources';
      case UserRole.departmentManager:
        return peer.role == UserRole.seniorManager &&
            me.managerId != null &&
            peer.id == me.managerId;
      case UserRole.ceo:
      case UserRole.admin:
      case UserRole.employee:
        return false;
    }
  }

  static bool canUseReports(User user) {
    return user.role == UserRole.ceo ||
        user.role == UserRole.seniorManager ||
        user.role == UserRole.departmentManager ||
        user.role == UserRole.admin;
  }
}
