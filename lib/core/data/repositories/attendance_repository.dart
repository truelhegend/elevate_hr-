import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/attendance.dart';

class AttendanceRepository {
  final SupabaseClient client;

  AttendanceRepository({required this.client});

  String get _uid {
    final id = client.auth.currentUser?.id;
    if (id == null) throw Exception('Not authenticated');
    return id;
  }

  Future<AttendanceRecord> clockIn() async {
    final data = await client.rpc('clock_in');
    if (data is! Map) throw Exception('Failed to clock in');
    return AttendanceRecord.fromJson(Map<String, dynamic>.from(data));
  }

  Future<AttendanceRecord> clockOut() async {
    final data = await client.rpc('clock_out');
    if (data is! Map) throw Exception('Failed to clock out');
    return AttendanceRecord.fromJson(Map<String, dynamic>.from(data));
  }

  Future<AttendanceRecord> markRemote() async {
    final data = await client.rpc('mark_remote');
    if (data is! Map) throw Exception('Failed to mark remote');
    return AttendanceRecord.fromJson(Map<String, dynamic>.from(data));
  }

  Future<List<AttendanceRecord>> getMyRecords({
    int page = 1,
    int limit = 20,
  }) async {
    final safePage = page < 1 ? 1 : page;
    final safeLimit = limit.clamp(1, 100);
    final start = (safePage - 1) * safeLimit;

    final rows = await client
        .from('attendance')
        .select('*')
        .eq('user_id', _uid)
        .order('date', ascending: false)
        .range(start, start + safeLimit - 1);

    return List<Map<String, dynamic>>.from(
      rows,
    ).map(AttendanceRecord.fromJson).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> getTodayAttendance() async {
    final data = await client.rpc('attendance_today');
    if (data is! List) return [];
    return List<Map<String, dynamic>>.from(data);
  }

  Future<Map<String, dynamic>> getAttendanceStats({
    String? startDate,
    String? endDate,
  }) async {
    final params = <String, dynamic>{};
    if (startDate != null) params['p_start'] = startDate;
    if (endDate != null) params['p_end'] = endDate;

    final data = await client.rpc(
      'attendance_stats',
      params: params.isEmpty ? null : params,
    );
    if (data is! Map) return {};
    return Map<String, dynamic>.from(data);
  }

  Future<List<Map<String, dynamic>>> getTeamAvailability() async {
    final data = await client.rpc('team_availability');
    if (data is! List) return [];
    return List<Map<String, dynamic>>.from(data);
  }

  /// Management-scoped attendance history.
  ///
  /// The RPC enforces the reporting hierarchy: a department manager only sees
  /// their own department, while senior management and HR see everything.
  Future<List<Map<String, dynamic>>> getHistory({
    DateTime? start,
    DateTime? end,
    String? department,
  }) async {
    final data = await client.rpc(
      'attendance_history',
      params: {
        'p_start': _dateOnly(start),
        'p_end': _dateOnly(end),
        'p_department': (department == null || department.isEmpty)
            ? null
            : department,
      },
    );
    if (data is! List) return [];
    return List<Map<String, dynamic>>.from(data);
  }

  static String? _dateOnly(DateTime? value) {
    if (value == null) return null;
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '${value.year}-$month-$day';
  }
}
