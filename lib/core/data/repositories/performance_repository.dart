import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/performance.dart';

class PerformanceRepository {
  final SupabaseClient client;

  PerformanceRepository({required this.client});

  String get _uid {
    final id = client.auth.currentUser?.id;
    if (id == null) throw Exception('Not authenticated');
    return id;
  }

  Future<PerformanceData> getMyScore() async {
    final now = DateTime.now();
    final data = await client
        .from('performance')
        .select('*')
        .eq('user_id', _uid)
        .eq('month', now.month)
        .eq('year', now.year)
        .maybeSingle();

    if (data == null) throw Exception('No performance score found');
    return PerformanceData.fromJson(data);
  }

  Future<List<PerformanceTrend>> getMyHistory({int months = 12}) async {
    final safeMonths = months.clamp(1, 60);
    final rows = await client
        .from('performance')
        .select('month,year,overall_score')
        .eq('user_id', _uid)
        .order('year', ascending: false)
        .order('month', ascending: false)
        .limit(safeMonths);

    final trends = List<Map<String, dynamic>>.from(rows)
        .map(PerformanceTrend.fromJson)
        .toList();

    // Chart code expects chronological order.
    return trends.reversed.toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> getTeamPerformance() async {
    final data = await client.rpc('performance_team');
    if (data is! List) return [];
    return List<Map<String, dynamic>>.from(data);
  }

  Future<Map<String, dynamic>> getDepartmentPerformance(String departmentId) async {
    final data = await client.rpc(
      'performance_department',
      params: {'p_department': departmentId},
    );
    if (data is! Map) return {};
    return Map<String, dynamic>.from(data);
  }

  Future<Map<String, dynamic>> getCompanyPerformance([String? companyId]) async {
    final data = await client.rpc('performance_company');
    if (data is! Map) return {};
    return Map<String, dynamic>.from(data);
  }
}
