enum UserRole { employee, departmentManager, seniorManager, admin, ceo }

extension UserRoleX on UserRole {
  bool get isManagement => this != UserRole.employee;

  bool get isSeniorManagement =>
      this == UserRole.seniorManager || this == UserRole.ceo;

  bool get isHr => this == UserRole.admin;

  bool get canPostAnnouncements =>
      this == UserRole.admin ||
      this == UserRole.seniorManager ||
      this == UserRole.ceo;

  String get apiValue => switch (this) {
    UserRole.employee => 'EMPLOYEE',
    UserRole.departmentManager => 'DEPARTMENT_MANAGER',
    UserRole.seniorManager => 'SENIOR_MANAGER',
    UserRole.admin => 'ADMIN',
    UserRole.ceo => 'CEO',
  };
}

class User {
  final String id;
  final String firstName;
  final String lastName;
  final String email;
  final String employeeId;
  final String? avatarUrl;
  final String department;
  final String position;
  final UserRole role;
  final double performanceScore;
  final Map<String, int> leaveBalance;
  final Map<String, dynamic>? attendance;
  final String? phone;
  final String? managerId;

  const User({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.employeeId,
    this.avatarUrl,
    required this.department,
    required this.position,
    required this.role,
    this.performanceScore = 0,
    this.leaveBalance = const {},
    this.attendance,
    this.phone,
    this.managerId,
  });

  String get name => '$firstName $lastName'.trim();

  String get initials {
    final fn = firstName.isNotEmpty ? firstName[0] : '';
    final ln = lastName.isNotEmpty ? lastName[0] : '';
    return '$fn$ln'.toUpperCase();
  }

  User copyWith({
    String? id,
    String? firstName,
    String? lastName,
    String? email,
    String? employeeId,
    String? avatarUrl,
    String? department,
    String? position,
    UserRole? role,
    double? performanceScore,
    Map<String, int>? leaveBalance,
    Map<String, dynamic>? attendance,
    String? phone,
    String? managerId,
  }) {
    return User(
      id: id ?? this.id,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      employeeId: employeeId ?? this.employeeId,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      department: department ?? this.department,
      position: position ?? this.position,
      role: role ?? this.role,
      performanceScore: performanceScore ?? this.performanceScore,
      leaveBalance: leaveBalance ?? this.leaveBalance,
      attendance: attendance ?? this.attendance,
      phone: phone ?? this.phone,
      managerId: managerId ?? this.managerId,
    );
  }

  factory User.fromJson(Map<String, dynamic> json) {
    dynamic pick(List<String> keys) {
      for (final key in keys) {
        final value = json[key];
        if (value != null) return value;
      }
      return null;
    }

    final rawBalance = pick(['leave_balance', 'leaveBalance']);
    final balance = <String, int>{};
    if (rawBalance is Map) {
      rawBalance.forEach((key, value) {
        if (value is num) balance[key.toString()] = value.toInt();
      });
    }

    final department = pick(['department']);

    return User(
      id: pick(['id']) ?? '',
      firstName: pick(['first_name', 'firstName']) ?? '',
      lastName: pick(['last_name', 'lastName']) ?? '',
      email: pick(['email']) ?? '',
      employeeId: pick(['employee_id', 'employeeId']) ?? '',
      avatarUrl: pick(['avatar_url', 'avatarUrl']),
      department: department is String ? department : '',
      position: pick(['position']) ?? '',
      role: _parseRole(pick(['role'])),
      performanceScore:
          (pick(['performance_score', 'performanceScore']) as num?)
              ?.toDouble() ??
          0,
      leaveBalance: balance,
      attendance: pick(['attendance']) is Map
          ? Map<String, dynamic>.from(pick(['attendance']) as Map)
          : null,
      phone: pick(['phone']),
      managerId: pick(['manager_id', 'managerId']),
    );
  }

  static UserRole _parseRole(dynamic value) {
    if (value == null) return UserRole.employee;
    final str = value.toString().toUpperCase();
    switch (str) {
      case 'CEO':
        return UserRole.ceo;
      case 'SENIOR_MANAGER':
        return UserRole.seniorManager;
      case 'DEPARTMENT_MANAGER':
      // Backwards compatibility for clients reading a pre-migration row.
      case 'MANAGER':
        return UserRole.departmentManager;
      case 'ADMIN':
        return UserRole.admin;
      default:
        return UserRole.employee;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'first_name': firstName,
      'last_name': lastName,
      'email': email,
      'employee_id': employeeId,
      'avatar_url': avatarUrl,
      'department': department,
      'position': position,
      'role': role.apiValue,
      'performance_score': performanceScore,
      'leave_balance': leaveBalance,
      'attendance': attendance,
      'phone': phone,
      'manager_id': managerId,
    };
  }

  static User get demoEmployee => const User(
    id: '1',
    firstName: 'Sarah',
    lastName: 'Johnson',
    email: 'sarah.johnson@elevatehr.com',
    employeeId: 'EMP001',
    department: 'Engineering',
    position: 'Senior Developer',
    role: UserRole.employee,
    performanceScore: 87,
    leaveBalance: {'Annual': 12, 'Sick': 5, 'Emergency': 3},
    attendance: {'present': 22, 'absent': 1, 'late': 2},
  );

  static User get demoManager => const User(
    id: '2',
    firstName: 'Michael',
    lastName: 'Chen',
    email: 'michael.chen@elevatehr.com',
    employeeId: 'MGR001',
    department: 'Engineering',
    position: 'Engineering Manager',
    role: UserRole.departmentManager,
    performanceScore: 92,
    leaveBalance: {'Annual': 15, 'Sick': 8, 'Emergency': 5},
  );

  static User get demoCEO => const User(
    id: '3',
    firstName: 'Emily',
    lastName: 'Rodriguez',
    email: 'emily.rodriguez@elevatehr.com',
    employeeId: 'CEO001',
    department: 'Executive',
    position: 'Chief Executive Officer',
    role: UserRole.ceo,
    performanceScore: 95,
    leaveBalance: {'Annual': 20, 'Sick': 10, 'Emergency': 8},
  );
}
