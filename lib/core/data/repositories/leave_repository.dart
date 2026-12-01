import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/leave.dart';

class LeaveRepository {
  final SupabaseClient client;

  LeaveRepository({required this.client});

  static const _approvalColumns =
      'id,leave_request_id,approver_id,status,comment,created_at';

  String get _uid {
    final id = client.auth.currentUser?.id;
    if (id == null) throw Exception('Not authenticated');
    return id;
  }

  Future<List<LeaveRequest>> getLeaveRequests({
    String? status,
    String? employeeId,
    String? departmentId,
    String? leaveType,
    int page = 1,
    int limit = 20,
  }) async {
    final safePage = page < 1 ? 1 : page;
    final safeLimit = limit.clamp(1, 100);
    final start = (safePage - 1) * safeLimit;

    var query = client.from('leave_requests').select('*');

    if (status != null && status.isNotEmpty) {
      query = query.eq('status', status.toUpperCase());
    }
    if (employeeId != null && employeeId.isNotEmpty) {
      query = query.eq('user_id', employeeId);
    }
    if (leaveType != null && leaveType.isNotEmpty) {
      query = query.eq('leave_type', _canonicalLeaveType(leaveType));
    }
    if (departmentId != null && departmentId.isNotEmpty) {
      final profiles = await client
          .from('profiles')
          .select('id')
          .eq('department', departmentId);
      final ids = List<Map<String, dynamic>>.from(profiles)
          .map((row) => row['id'] as String)
          .toList();
      if (ids.isEmpty) return [];
      query = query.inFilter('user_id', ids);
    }

    final rows = await query
        .order('created_at', ascending: false)
        .range(start, start + safeLimit - 1);

    return _hydrate(List<Map<String, dynamic>>.from(rows));
  }

  Future<List<LeaveRequest>> getMyLeaveRequests({
    String? status,
    int page = 1,
    int limit = 20,
  }) {
    return getLeaveRequests(
      status: status,
      employeeId: _uid,
      page: page,
      limit: limit,
    );
  }

  Future<List<LeaveRequest>> getPendingApprovals({int page = 1, int limit = 20}) async {
    final safePage = page < 1 ? 1 : page;
    final safeLimit = limit.clamp(1, 100);

    final approvals = await client
        .from('leave_approvals')
        .select('leave_request_id')
        .eq('approver_id', _uid)
        .eq('status', 'PENDING');

    final ids = List<Map<String, dynamic>>.from(approvals)
        .map((row) => row['leave_request_id'] as String)
        .toSet()
        .toList();

    if (ids.isEmpty) return [];

    final start = (safePage - 1) * safeLimit;
    final rows = await client
        .from('leave_requests')
        .select('*')
        .inFilter('id', ids)
        .eq('status', 'PENDING')
        .order('created_at', ascending: false)
        .range(start, start + safeLimit - 1);

    return _hydrate(List<Map<String, dynamic>>.from(rows));
  }

  Future<LeaveRequest> submitLeaveRequest({
    required String leaveType,
    required DateTime startDate,
    required DateTime endDate,
    required String reason,
    String? documentUrl,
  }) async {
    final row = await client
        .from('leave_requests')
        .insert({
          'user_id': _uid,
          'leave_type': _canonicalLeaveType(leaveType),
          'start_date': _dateOnly(startDate),
          'end_date': _dateOnly(endDate),
          'reason': reason,
          'document_url': documentUrl,
        })
        .select('*')
        .single();

    final hydrated = await _hydrate([Map<String, dynamic>.from(row)]);
    return hydrated.single;
  }

  Future<LeaveRequest> approveLeave(String id, {String? comment}) async {
    final data = await client.rpc('approve_leave', params: {
      'p_request_id': id,
      'p_comment': comment,
    });
    return _fromSingleRow(data);
  }

  Future<LeaveRequest> rejectLeave(String id, {String? comment}) async {
    final data = await client.rpc('reject_leave', params: {
      'p_request_id': id,
      'p_comment': comment,
    });
    return _fromSingleRow(data);
  }

  Future<void> cancelLeave(String id) async {
    await client.rpc('cancel_leave', params: {'p_request_id': id});
  }

  Future<List<LeaveBalance>> getLeaveBalance({int? year}) async {
    final targetYear = year ?? DateTime.now().year;
    final rows = await client
        .from('leave_balances')
        .select('leave_type,total_days,used_days')
        .eq('user_id', _uid)
        .eq('year', targetYear)
        .order('leave_type');

    return List<Map<String, dynamic>>.from(rows)
        .map(LeaveBalance.fromJson)
        .toList(growable: false);
  }

  Future<LeaveRequest> _fromSingleRow(dynamic data) async {
    if (data is! Map) throw Exception('Leave request was not returned');
    final hydrated = await _hydrate([Map<String, dynamic>.from(data)]);
    return hydrated.single;
  }

  /// Attaches employee names and approval history, which PostgREST cannot
  /// express in one select without depending on generated relationship names.
  Future<List<LeaveRequest>> _hydrate(List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return [];

    final requestIds = rows.map((row) => row['id'] as String).toList();
    final names = await _profileNames();

    final approvals = await client
        .from('leave_approvals')
        .select(_approvalColumns)
        .inFilter('leave_request_id', requestIds)
        .order('created_at');

    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final approval in List<Map<String, dynamic>>.from(approvals)) {
      final requestId = approval['leave_request_id'] as String;
      final hydrated = Map<String, dynamic>.from(approval)
        ..['approver_name'] = names[approval['approver_id']] ?? '';
      grouped.putIfAbsent(requestId, () => []).add(hydrated);
    }

    return rows.map((row) {
      final userId = row['user_id'] as String?;
      return LeaveRequest.fromJson({
        ...row,
        'user_name': userId == null ? '' : (names[userId] ?? ''),
        'approvals': grouped[row['id']] ?? const <Map<String, dynamic>>[],
      });
    }).toList(growable: false);
  }

  Future<Map<String, String>> _profileNames() async {
    final data = await client.rpc('profile_directory');
    final names = <String, String>{};

    if (data is List) {
      for (final entry in data) {
        if (entry is! Map) continue;
        final first = (entry['first_name'] ?? '').toString();
        final last = (entry['last_name'] ?? '').toString();
        final name = '$first $last'.trim();
        final id = entry['id'];
        if (id != null) names[id.toString()] = name;
      }
    }

    return names;
  }

  static String _canonicalLeaveType(String value) {
    const types = {
      'ANNUAL': 'Annual',
      'SICK': 'Sick',
      'EMERGENCY': 'Emergency',
      'PERSONAL': 'Personal',
      'MATERNITY': 'Maternity',
      'UNPAID': 'Unpaid',
    };
    return types[value.toUpperCase()] ?? value;
  }

  static String _dateOnly(DateTime value) {
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '${value.year}-$month-$day';
  }
}
