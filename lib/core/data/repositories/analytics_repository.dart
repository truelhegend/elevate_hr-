import 'package:supabase_flutter/supabase_flutter.dart';

class AnalyticsRepository {
  final SupabaseClient client;

  AnalyticsRepository({required this.client});

  Future<Map<String, dynamic>> getDashboardStats() async {
    final data = await client.rpc('analytics_dashboard');
    return _asMap(data);
  }

  Future<List<Map<String, dynamic>>> getDepartmentRankings() async {
    final data = await client.rpc('analytics_department_rankings');
    return _asList(data);
  }

  Future<List<Map<String, dynamic>>> getLeaveTrends({int months = 6}) async {
    final data = await client.rpc(
      'analytics_leave_trends',
      params: {'p_months': months},
    );
    return _asList(data);
  }

  Future<Map<String, dynamic>> getAbsenteeism() async {
    final data = await client.rpc('analytics_absenteeism');
    return _asMap(data);
  }

  Future<Map<String, dynamic>> getInsights() async {
    final data = await client.rpc('analytics_insights');
    return _asMap(data);
  }

  static Map<String, dynamic> _asMap(dynamic data) {
    if (data is! Map) return {};
    return Map<String, dynamic>.from(data);
  }

  static List<Map<String, dynamic>> _asList(dynamic data) {
    if (data is! List) return [];
    return List<Map<String, dynamic>>.from(data);
  }
}
