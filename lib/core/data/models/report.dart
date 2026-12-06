import '../../constants/app_strings.dart';

/// Report categories supported by `send_report`.
enum ReportType {
  attendance('ATTENDANCE'),
  performance('PERFORMANCE'),
  leave('LEAVE'),
  headcount('HEADCOUNT'),
  custom('CUSTOM');

  const ReportType(this.apiValue);

  final String apiValue;

  String get label => switch (this) {
    ReportType.attendance => AppStrings.attendanceReport,
    ReportType.performance => AppStrings.performanceReport,
    ReportType.leave => AppStrings.leaveReport,
    ReportType.headcount => AppStrings.headcountReport,
    ReportType.custom => AppStrings.customReport,
  };

  static ReportType parse(dynamic value) {
    final raw = value?.toString().toUpperCase();
    return ReportType.values.firstWhere(
      (type) => type.apiValue == raw,
      orElse: () => ReportType.custom,
    );
  }
}

enum ReportRequestStatus { pending, fulfilled, declined, cancelled }

ReportRequestStatus _parseRequestStatus(dynamic value) {
  return switch (value?.toString().toUpperCase()) {
    'FULFILLED' => ReportRequestStatus.fulfilled,
    'DECLINED' => ReportRequestStatus.declined,
    'CANCELLED' => ReportRequestStatus.cancelled,
    _ => ReportRequestStatus.pending,
  };
}

String _string(dynamic value) => value?.toString() ?? '';

DateTime? _date(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString())?.toLocal();
}

Map<String, dynamic> _map(dynamic value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  if (value is String && value.trim().isNotEmpty) {
    return {'note': value};
  }
  return const {};
}

/// A report sent between two people in the management chain.
class Report {
  const Report({
    required this.id,
    required this.title,
    required this.type,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.senderDepartment,
    required this.recipientId,
    required this.recipientName,
    required this.status,
    required this.createdAt,
    this.periodStart,
    this.periodEnd,
    this.department,
    this.summary = const {},
    this.notes,
    this.storagePath,
    this.fileName,
    this.csvPath,
    this.csvFileName,
    this.readAt,
  });

  final String id;
  final String title;
  final ReportType type;
  final String senderId;
  final String senderName;
  final String senderRole;
  final String senderDepartment;
  final String recipientId;
  final String recipientName;
  final String status;
  final DateTime createdAt;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final String? department;
  final Map<String, dynamic> summary;
  final String? notes;
  final String? storagePath;
  final String? fileName;
  final String? csvPath;
  final String? csvFileName;
  final DateTime? readAt;

  bool get isUnread => status.toUpperCase() == 'SENT';

  Map<String, dynamic> get metrics => _map(summary['metrics']);

  List<String> get columns {
    final raw = summary['columns'];
    if (raw is List) {
      return raw.map((value) => value.toString()).toList(growable: false);
    }
    return const [];
  }

  List<Map<String, dynamic>> get rows {
    final raw = summary['rows'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  factory Report.fromJson(Map<String, dynamic> json) {
    return Report(
      id: _string(json['id']),
      title: _string(json['title']),
      type: ReportType.parse(json['reportType'] ?? json['report_type']),
      senderId: _string(json['senderId'] ?? json['created_by']),
      senderName: _string(json['senderName']),
      senderRole: _string(json['senderRole']),
      senderDepartment: _string(json['senderDepartment']),
      recipientId: _string(json['recipientId'] ?? json['recipient_id']),
      recipientName: _string(json['recipientName']),
      status: _string(json['status']).isEmpty
          ? 'SENT'
          : _string(json['status']),
      createdAt:
          _date(json['createdAt'] ?? json['created_at']) ?? DateTime.now(),
      periodStart: _date(json['periodStart'] ?? json['period_start']),
      periodEnd: _date(json['periodEnd'] ?? json['period_end']),
      department: json['department']?.toString(),
      summary: _map(json['summary']),
      notes: json['notes']?.toString(),
      storagePath: json['storagePath']?.toString(),
      fileName: json['fileName']?.toString(),
      csvPath: json['csvPath']?.toString(),
      csvFileName: json['csvFileName']?.toString(),
      readAt: _date(json['readAt'] ?? json['read_at']),
    );
  }
}

/// A pending or answered request for a report.
class ReportRequest {
  const ReportRequest({
    required this.id,
    required this.title,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.requestedById,
    required this.requestedByName,
    required this.requestedByRole,
    required this.requestedFromId,
    required this.requestedFromName,
    this.notes,
    this.fulfilledReportId,
  });

  final String id;
  final String title;
  final ReportRequestStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String requestedById;
  final String requestedByName;
  final String requestedByRole;
  final String requestedFromId;
  final String requestedFromName;
  final String? notes;
  final String? fulfilledReportId;

  bool get isPending => status == ReportRequestStatus.pending;

  String get statusLabel => switch (status) {
    ReportRequestStatus.pending => AppStrings.pending,
    ReportRequestStatus.fulfilled => AppStrings.fulfilled,
    ReportRequestStatus.declined => AppStrings.declined,
    ReportRequestStatus.cancelled => AppStrings.cancelled,
  };

  factory ReportRequest.fromJson(Map<String, dynamic> json) {
    return ReportRequest(
      id: _string(json['id']),
      title: _string(json['title']),
      status: _parseRequestStatus(json['status']),
      createdAt:
          _date(json['createdAt'] ?? json['created_at']) ?? DateTime.now(),
      updatedAt:
          _date(json['updatedAt'] ?? json['updated_at']) ?? DateTime.now(),
      requestedById: _string(json['requestedById'] ?? json['requested_by']),
      requestedByName: _string(json['requestedByName']),
      requestedByRole: _string(json['requestedByRole']),
      requestedFromId: _string(
        json['requestedFromId'] ?? json['requested_from'],
      ),
      requestedFromName: _string(json['requestedFromName']),
      notes: json['notes']?.toString(),
      fulfilledReportId: json['fulfilledReportId']?.toString(),
    );
  }
}
