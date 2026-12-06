import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/data/models/leave.dart';
import '../../../core/data/models/report.dart';
import '../../../core/data/models/user.dart';
import '../../../core/data/providers.dart';
import '../../../shared/widgets/custom_card.dart';
import '../report_routing.dart';

/// Compose and send a report to the next person in the management chain.
class ComposeReportScreen extends ConsumerStatefulWidget {
  const ComposeReportScreen({super.key});

  @override
  ConsumerState<ComposeReportScreen> createState() =>
      _ComposeReportScreenState();
}

class _ComposeReportScreenState extends ConsumerState<ComposeReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _notesController = TextEditingController();

  User? _me;
  List<User> _people = const [];
  List<User> _recipients = const [];
  ReportType _type = ReportType.attendance;
  String? _recipientId;
  String? _department;
  DateTimeRange? _period;
  bool _isLoading = true;
  bool _isSending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final repo = ref.read(employeeRepositoryProvider);
      final me = await repo.getProfile();
      final people = await repo.getEmployees(limit: 100);
      final recipients =
          people.where((person) => ReportRouting.canSend(me, person)).toList()
            ..sort((a, b) => a.name.compareTo(b.name));

      if (!mounted) return;
      setState(() {
        _me = me;
        _people = people;
        _recipients = recipients;
        _department = me.role == UserRole.departmentManager
            ? me.department
            : null;
        _recipientId = recipients.length == 1 ? recipients.first.id : null;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _message(error);
        _isLoading = false;
      });
    }
  }

  List<String> get _departments {
    final values =
        _people
            .map((person) => person.department)
            .where((value) => value.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    return values;
  }

  Future<void> _pickPeriod() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: _period,
      firstDate: DateTime(today.year - 2),
      lastDate: today,
      helpText: AppStrings.selectDateRange,
    );
    if (picked == null || !mounted) return;
    setState(() => _period = picked);
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    final me = _me;
    final recipientId = _recipientId;
    if (me == null || recipientId == null) return;

    setState(() => _isSending = true);

    try {
      final summary = await _buildSummary(me);
      await ref
          .read(reportRepositoryProvider)
          .sendReport(
            title: _titleController.text.trim(),
            type: _type,
            recipientId: recipientId,
            summary: summary,
            periodStart: _period?.start,
            periodEnd: _period?.end,
            department: _department,
            notes: _notesController.text.trim(),
          );

      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppStrings.reportSent)));
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSending = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_message(error))));
    }
  }

  Future<Map<String, dynamic>> _buildSummary(User me) async {
    switch (_type) {
      case ReportType.custom:
        return const {};
      case ReportType.headcount:
        return _headcountSummary();
      case ReportType.attendance:
        return _attendanceSummary();
      case ReportType.performance:
        return _performanceSummary();
      case ReportType.leave:
        return _leaveSummary();
    }
  }

  Map<String, dynamic> _headcountSummary() {
    final people = _people
        .where(
          (person) => _department == null || person.department == _department,
        )
        .toList();

    return {
      'metrics': {
        AppStrings.totalEmployees: people.length,
        AppStrings.departments: people.map((p) => p.department).toSet().length,
      },
      'columns': [
        AppStrings.employeeName,
        AppStrings.department,
        AppStrings.position,
        AppStrings.roleLabel,
      ],
      'rows': [
        for (final person in people)
          {
            AppStrings.employeeName: person.name,
            AppStrings.department: person.department,
            AppStrings.position: person.position,
            AppStrings.roleLabel: _roleLabel(person.role),
          },
      ],
    };
  }

  Future<Map<String, dynamic>> _attendanceSummary() async {
    final rows = await ref
        .read(attendanceRepositoryProvider)
        .getHistory(
          start: _period?.start,
          end: _period?.end,
          department: _department,
        );

    int count(String status) =>
        rows.where((row) => row['status']?.toString() == status).length;

    final formatter = DateFormat('MMM d');
    return {
      'metrics': {
        AppStrings.totalRecords: rows.length,
        AppStrings.present: count('PRESENT') + count('LATE'),
        AppStrings.absent: count('ABSENT'),
        AppStrings.onLeaveLabel: count('ON_LEAVE'),
      },
      'columns': [
        AppStrings.employeeName,
        AppStrings.department,
        AppStrings.status,
        AppStrings.date,
      ],
      'rows': [
        for (final row in rows.take(400))
          {
            AppStrings.employeeName: row['userName']?.toString() ?? '',
            AppStrings.department: row['department']?.toString() ?? '',
            AppStrings.status: _statusLabel(row['status']?.toString()),
            AppStrings.date: _formatDate(row['date']?.toString(), formatter),
          },
      ],
    };
  }

  Future<Map<String, dynamic>> _performanceSummary() async {
    final rows = await ref
        .read(performanceRepositoryProvider)
        .getTeamPerformance();

    final filtered = _department == null
        ? rows
        : rows.where((row) => row['department'] == _department).toList();
    final scores = filtered
        .map((row) => (row['overallScore'] as num?)?.toDouble() ?? 0)
        .where((score) => score > 0)
        .toList();

    return {
      'metrics': {
        AppStrings.totalEmployees: filtered.length,
        AppStrings.averageScore: scores.isEmpty
            ? 0
            : (scores.reduce((a, b) => a + b) / scores.length).round(),
      },
      'columns': [
        AppStrings.employeeName,
        AppStrings.department,
        AppStrings.score,
      ],
      'rows': [
        for (final row in filtered)
          {
            AppStrings.employeeName: row['userName']?.toString() ?? '',
            AppStrings.department: row['department']?.toString() ?? '',
            AppStrings.score: ((row['overallScore'] as num?) ?? 0).round(),
          },
      ],
    };
  }

  Future<Map<String, dynamic>> _leaveSummary() async {
    final all = await ref
        .read(leaveRepositoryProvider)
        .getLeaveRequests(limit: 100);

    final departmentUsers = _department == null
        ? null
        : _people
              .where((person) => person.department == _department)
              .map((person) => person.id)
              .toSet();

    final rows = all.where((request) {
      if (departmentUsers != null &&
          !departmentUsers.contains(request.userId)) {
        return false;
      }
      if (_period == null) return true;
      return !request.startDate.isAfter(_period!.end) &&
          !request.endDate.isBefore(_period!.start);
    }).toList();

    int count(status) =>
        rows.where((request) => request.status == status).length;

    final formatter = DateFormat('MMM d');
    return {
      'metrics': {
        AppStrings.totalRecords: rows.length,
        AppStrings.approved: count(LeaveStatus.approved),
        AppStrings.pending: count(LeaveStatus.pending),
        AppStrings.rejected: count(LeaveStatus.rejected),
      },
      'columns': [
        AppStrings.employeeName,
        AppStrings.department,
        AppStrings.startDate,
        AppStrings.endDate,
        AppStrings.daysCount,
        AppStrings.status,
      ],
      'rows': [
        for (final request in rows)
          {
            AppStrings.employeeName: request.userName,
            AppStrings.department: _departmentOf(request.userId) ?? '',
            AppStrings.startDate: formatter.format(request.startDate),
            AppStrings.endDate: formatter.format(request.endDate),
            AppStrings.daysCount: request.computedTotalDays,
            AppStrings.status: request.statusName,
          },
      ],
    };
  }

  String _formatDate(String? raw, DateFormat formatter) {
    final parsed = DateTime.tryParse(raw ?? '');
    return parsed == null ? (raw ?? '') : formatter.format(parsed);
  }

  String? _departmentOf(String userId) {
    for (final person in _people) {
      if (person.id == userId) return person.department;
    }
    return null;
  }

  String _statusLabel(String? raw) => switch (raw) {
    'PRESENT' => AppStrings.present,
    'LATE' => AppStrings.late,
    'REMOTE' => AppStrings.workingRemote,
    'ON_LEAVE' => AppStrings.onLeaveLabel,
    _ => AppStrings.absent,
  };

  static String _roleLabel(UserRole role) => switch (role) {
    UserRole.ceo => AppStrings.reportRoleCeo,
    UserRole.seniorManager => AppStrings.reportRoleSeniorManager,
    UserRole.departmentManager => AppStrings.reportRoleDepartmentManager,
    UserRole.admin => AppStrings.reportRoleHr,
    UserRole.employee => AppStrings.reportRoleEmployee,
  };

  static String _message(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.composeReport),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _ErrorState(message: _error!, onRetry: _load)
          : _buildForm(theme),
    );
  }

  Widget _buildForm(ThemeData theme) {
    final me = _me;
    if (me == null) return const SizedBox.shrink();

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(AppSizes.p16),
        children: [
          CustomCard(
            padding: AppSizes.p16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.reportDetails,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s15,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: AppSizes.p16),
                _label(theme, AppStrings.reportType),
                DropdownButtonFormField<ReportType>(
                  initialValue: _type,
                  decoration: _decoration(theme),
                  items: [
                    for (final type in ReportType.values)
                      DropdownMenuItem(value: type, child: Text(type.label)),
                  ],
                  onChanged: _isSending
                      ? null
                      : (value) {
                          if (value != null) setState(() => _type = value);
                        },
                ),
                const SizedBox(height: AppSizes.p12),
                _label(theme, AppStrings.reportTitle),
                TextFormField(
                  controller: _titleController,
                  enabled: !_isSending,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: _decoration(
                    theme,
                  ).copyWith(hintText: AppStrings.reportTitleHint),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? AppStrings.titleIsRequired
                      : null,
                ),
                const SizedBox(height: AppSizes.p12),
                _label(theme, AppStrings.period),
                OutlinedButton.icon(
                  onPressed: _isSending ? null : _pickPeriod,
                  icon: const Icon(Icons.date_range_rounded, size: 18),
                  label: Text(
                    _period == null
                        ? AppStrings.allTime
                        : '${DateFormat('MMM d').format(_period!.start)} – '
                              '${DateFormat('MMM d').format(_period!.end)}',
                  ),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    alignment: Alignment.centerLeft,
                    foregroundColor: theme.colorScheme.onSurface,
                    side: BorderSide(color: theme.dividerColor),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppSizes.r12),
                    ),
                  ),
                ),
                const SizedBox(height: AppSizes.p4),
                Text(
                  AppStrings.reportPeriodHint,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSizes.p12),
                _label(theme, AppStrings.department),
                DropdownButtonFormField<String?>(
                  initialValue: _department,
                  decoration: _decoration(theme),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(AppStrings.allDepartments),
                    ),
                    for (final department in _departments)
                      DropdownMenuItem<String?>(
                        value: department,
                        child: Text(
                          department,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _isSending || me.role == UserRole.departmentManager
                      ? null
                      : (value) => setState(() => _department = value),
                ),
                const SizedBox(height: AppSizes.p12),
                _label(theme, AppStrings.notes),
                TextFormField(
                  controller: _notesController,
                  enabled: !_isSending,
                  minLines: 3,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: _decoration(
                    theme,
                  ).copyWith(hintText: AppStrings.notesHint),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSizes.p16),
          CustomCard(
            padding: AppSizes.p16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppStrings.to,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s15,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: AppSizes.p4),
                Text(
                  AppStrings.recipientsHint,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSizes.p12),
                if (_recipients.isEmpty)
                  Text(
                    AppStrings.noRecipients,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s13,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  DropdownButtonFormField<String>(
                    initialValue: _recipientId,
                    decoration: _decoration(theme),
                    items: [
                      for (final person in _recipients)
                        DropdownMenuItem(
                          value: person.id,
                          child: Text(
                            '${person.name} · ${_roleLabel(person.role)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _isSending
                        ? null
                        : (value) => setState(() => _recipientId = value),
                    validator: (value) =>
                        value == null ? AppStrings.recipientIsRequired : null,
                  ),
                const SizedBox(height: AppSizes.p12),
                Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSizes.p6),
                    Expanded(
                      child: Text(
                        AppStrings.reportSummaryAuto,
                        style: GoogleFonts.inter(
                          fontSize: AppSizes.s11,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSizes.p24),
          FilledButton.icon(
            onPressed: _isSending ? null : _send,
            icon: _isSending
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send_rounded, size: 18),
            label: Text(
              _isSending ? AppStrings.exporting : AppStrings.sendReport,
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(ThemeData theme, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSizes.p6),
      child: Text(
        text,
        style: GoogleFonts.inter(
          fontSize: AppSizes.s12,
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  InputDecoration _decoration(ThemeData theme) {
    return InputDecoration(
      filled: true,
      fillColor: theme.inputDecorationTheme.fillColor,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSizes.p12,
        vertical: AppSizes.p12,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSizes.r12),
        borderSide: BorderSide(color: theme.dividerColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSizes.r12),
        borderSide: BorderSide(color: theme.dividerColor),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.p24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 40,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: AppSizes.p12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: AppSizes.s13,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSizes.p16),
            FilledButton(onPressed: onRetry, child: Text(AppStrings.retry)),
          ],
        ),
      ),
    );
  }
}
