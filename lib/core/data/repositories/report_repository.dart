import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/report.dart';

/// Report delivery, report requests, and private report files.
///
/// Every mutation goes through a SECURITY DEFINER RPC so the routing rules in
/// `20261207093000_reports.sql` stay authoritative. The client never inserts
/// into `reports` directly.
class ReportRepository {
  ReportRepository({required this.client});

  final SupabaseClient client;

  Future<List<Report>> getInbox() async {
    final data = await client.rpc('reports_inbox');
    return _reports(data);
  }

  Future<List<Report>> getSent() async {
    final data = await client.rpc('reports_sent');
    return _reports(data);
  }

  Future<Report> sendReport({
    required String title,
    required ReportType type,
    required String recipientId,
    Map<String, dynamic> summary = const {},
    DateTime? periodStart,
    DateTime? periodEnd,
    String? department,
    String? notes,
    String? storagePath,
    String? fileName,
    String? csvPath,
    String? csvFileName,
  }) async {
    final data = await client.rpc(
      'send_report',
      params: {
        'p_title': title,
        'p_report_type': type.apiValue,
        'p_recipient': recipientId,
        'p_summary': summary,
        'p_period_start': _dateOnly(periodStart),
        'p_period_end': _dateOnly(periodEnd),
        'p_department': department,
        'p_notes': notes,
        'p_storage_path': storagePath,
        'p_file_name': fileName,
        'p_csv_path': csvPath,
        'p_csv_file_name': csvFileName,
      },
    );
    if (data is! Map) throw Exception('Failed to send report');
    return Report.fromJson(Map<String, dynamic>.from(data));
  }

  Future<void> markRead(String reportId) async {
    await client.rpc('mark_report_read', params: {'p_report_id': reportId});
  }

  Future<List<ReportRequest>> getRequestsInbox() async {
    final data = await client.rpc('report_requests_inbox');
    return _requests(data);
  }

  Future<List<ReportRequest>> getRequestsSent() async {
    final data = await client.rpc('report_requests_sent');
    return _requests(data);
  }

  Future<ReportRequest> requestReport({
    required String fromId,
    required String title,
    String? notes,
  }) async {
    final data = await client.rpc(
      'request_report',
      params: {'p_from': fromId, 'p_title': title, 'p_notes': notes},
    );
    if (data is! Map) throw Exception('Failed to request report');
    return ReportRequest.fromJson(Map<String, dynamic>.from(data));
  }

  Future<ReportRequest> decideRequest(
    String requestId,
    ReportRequestStatus status,
  ) async {
    final data = await client.rpc(
      'decide_report_request',
      params: {
        'p_request_id': requestId,
        'p_status': status.name.toUpperCase(),
      },
    );
    if (data is! Map) throw Exception('Failed to update report request');
    return ReportRequest.fromJson(Map<String, dynamic>.from(data));
  }

  Future<ReportRequest> fulfillRequest({
    required String requestId,
    required String reportId,
  }) async {
    final data = await client.rpc(
      'fulfill_report_request',
      params: {'p_request_id': requestId, 'p_report_id': reportId},
    );
    if (data is! Map) throw Exception('Failed to fulfil report request');
    return ReportRequest.fromJson(Map<String, dynamic>.from(data));
  }

  /// Returns a short-lived URL for a file stored in the private `reports`
  /// bucket. Used when a report carries an uploaded attachment.
  Future<String> signedUrl(String path) {
    return client.storage.from('reports').createSignedUrl(path, 24 * 60 * 60);
  }

  static List<Report> _reports(dynamic data) {
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((row) => Report.fromJson(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  static List<ReportRequest> _requests(dynamic data) {
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((row) => ReportRequest.fromJson(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  static String? _dateOnly(DateTime? value) {
    if (value == null) return null;
    final month = value.month.toString().padLeft(2, '0');
    final day = value.day.toString().padLeft(2, '0');
    return '${value.year}-$month-$day';
  }
}
