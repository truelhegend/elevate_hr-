import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgresChangeEvent, RealtimeChannel;

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/data/providers.dart';
import '../../../shared/widgets/custom_card.dart';

/// Compact entry point shown on the CEO and manager dashboards.
class AttendanceHistoryShortcut extends StatelessWidget {
  const AttendanceHistoryShortcut({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return CustomCard(
      padding: 0,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSizes.p16,
          vertical: AppSizes.p6,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.r16),
        ),
        leading: Container(
          padding: const EdgeInsets.all(AppSizes.p8),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(AppSizes.r10),
          ),
          child: const Icon(
            Icons.fact_check_outlined,
            size: 22,
            color: AppColors.primary,
          ),
        ),
        title: Text(
          AppStrings.attendanceHistory,
          style: GoogleFonts.inter(
            fontSize: AppSizes.s14,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
        subtitle: Text(
          AppStrings.attendanceHistorySubtitle,
          style: GoogleFonts.inter(
            fontSize: AppSizes.s12,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const AttendanceHistoryScreen()),
        ),
      ),
    );
  }
}

/// Management attendance history with a date range and department filter.
///
/// The `attendance_history` RPC applies the reporting hierarchy, so a
/// department manager only receives their own department while senior
/// management and HR receive every department. Rows refresh live when anyone
/// clocks in or out.
class AttendanceHistoryScreen extends ConsumerStatefulWidget {
  const AttendanceHistoryScreen({super.key});

  @override
  ConsumerState<AttendanceHistoryScreen> createState() =>
      _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState
    extends ConsumerState<AttendanceHistoryScreen> {
  late DateTimeRange _range;
  String? _department;
  List<Map<String, dynamic>> _rows = [];
  List<String> _departments = [];
  bool _isLoading = true;
  String? _error;
  RealtimeChannel? _channel;
  Timer? _reloadTimer;

  @override
  void initState() {
    super.initState();
    final today = DateUtils.dateOnly(DateTime.now());
    _range = DateTimeRange(
      start: today.subtract(const Duration(days: 6)),
      end: today,
    );
    _load();
    _loadDepartments();
    _subscribe();
  }

  @override
  void dispose() {
    _reloadTimer?.cancel();
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      unawaited(ref.read(supabaseClientProvider).removeChannel(channel));
    }
    super.dispose();
  }

  void _subscribe() {
    final channel = ref
        .read(supabaseClientProvider)
        .channel('attendance:history');
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'attendance',
      callback: (_) {
        // Clock-ins can arrive in bursts; collapse them into one reload.
        _reloadTimer?.cancel();
        _reloadTimer = Timer(const Duration(milliseconds: 500), _load);
      },
    );
    channel.subscribe();
    _channel = channel;
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final rows = await ref
          .read(attendanceRepositoryProvider)
          .getHistory(
            start: _range.start,
            end: _range.end,
            department: _department,
          );
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _loadDepartments() async {
    try {
      final people = await ref
          .read(employeeRepositoryProvider)
          .getEmployees(limit: 100);
      final departments =
          people
              .map((person) => person.department)
              .where((value) => value.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
      if (mounted) setState(() => _departments = departments);
    } catch (_) {
      // The filter falls back to "All departments" if the directory is not
      // readable for this account.
    }
  }

  Future<void> _pickRange() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: _range,
      firstDate: DateTime(today.year - 2),
      lastDate: today,
      helpText: AppStrings.selectDateRange,
    );
    if (picked == null || !mounted) return;
    setState(() => _range = picked);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.attendanceHistory),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.p16,
                AppSizes.p16,
                AppSizes.p16,
                AppSizes.p8,
              ),
              child: _FilterBar(
                range: _range,
                department: _department,
                departments: _departments,
                onPickRange: _pickRange,
                onDepartmentChanged: (value) {
                  setState(() => _department = value);
                  _load();
                },
              ),
            ),
            if (!_isLoading && _error == null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSizes.p16),
                child: _SummaryRow(rows: _rows),
              ),
            Expanded(child: _buildBody(theme)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(AppSizes.p24),
        children: [
          const SizedBox(height: 40),
          Icon(
            Icons.cloud_off_rounded,
            size: 40,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: AppSizes.s14,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: FilledButton(
              onPressed: _load,
              child: Text(AppStrings.retry),
            ),
          ),
        ],
      );
    }

    if (_rows.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppSizes.p32),
        children: [
          const SizedBox(height: 40),
          Icon(
            Icons.event_busy_rounded,
            size: 44,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            AppStrings.noAttendanceRecords,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: AppSizes.s15,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    }

    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final row in _rows) {
      grouped.putIfAbsent(row['date']?.toString() ?? '', () => []).add(row);
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSizes.p16,
        AppSizes.p8,
        AppSizes.p16,
        AppSizes.p24,
      ),
      itemCount: grouped.length,
      itemBuilder: (context, index) {
        final entry = grouped.entries.elementAt(index);
        return _DaySection(date: entry.key, rows: entry.value);
      },
    );
  }
}

class _FilterBar extends StatelessWidget {
  final DateTimeRange range;
  final String? department;
  final List<String> departments;
  final VoidCallback onPickRange;
  final ValueChanged<String?> onDepartmentChanged;

  const _FilterBar({
    required this.range,
    required this.department,
    required this.departments,
    required this.onPickRange,
    required this.onDepartmentChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final formatter = DateFormat('MMM d');
    final label = range.start == range.end
        ? formatter.format(range.start)
        : '${formatter.format(range.start)} – ${formatter.format(range.end)}';

    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onPickRange,
            icon: const Icon(Icons.date_range_rounded, size: 18),
            label: Text(label, overflow: TextOverflow.ellipsis),
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.onSurface,
              side: BorderSide(color: theme.dividerColor),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.p12,
                vertical: AppSizes.p12,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSizes.r12),
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSizes.p8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSizes.p12),
            decoration: BoxDecoration(
              border: Border.all(color: theme.dividerColor),
              borderRadius: BorderRadius.circular(AppSizes.r12),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                value: department,
                isExpanded: true,
                hint: Text(AppStrings.allDepartments),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(AppStrings.allDepartments),
                  ),
                  ...departments.map(
                    (value) => DropdownMenuItem<String?>(
                      value: value,
                      child: Text(value, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: onDepartmentChanged,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final List<Map<String, dynamic>> rows;

  const _SummaryRow({required this.rows});

  int _count(Set<String> statuses) =>
      rows.where((row) => statuses.contains(row['status']?.toString())).length;

  @override
  Widget build(BuildContext context) {
    final present = _count({'PRESENT', 'LATE', 'REMOTE'});
    final absent = _count({'ABSENT'});
    final onLeave = _count({'ON_LEAVE'});

    return Row(
      children: [
        Expanded(
          child: _SummaryChip(
            label: AppStrings.present,
            value: present,
            color: AppColors.present,
          ),
        ),
        const SizedBox(width: AppSizes.p8),
        Expanded(
          child: _SummaryChip(
            label: AppStrings.absent,
            value: absent,
            color: AppColors.absent,
          ),
        ),
        const SizedBox(width: AppSizes.p8),
        Expanded(
          child: _SummaryChip(
            label: AppStrings.onLeaveLabel,
            value: onLeave,
            color: AppColors.onLeave,
          ),
        ),
      ],
    );
  }
}

class _SummaryChip extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _SummaryChip({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSizes.p12,
        vertical: AppSizes.p8,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppSizes.r10),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: AppSizes.p6),
          Text(
            '$value',
            style: GoogleFonts.inter(
              fontSize: AppSizes.s15,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(width: AppSizes.p4),
          Expanded(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: AppSizes.s11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DaySection extends StatelessWidget {
  final String date;
  final List<Map<String, dynamic>> rows;

  const _DaySection({required this.date, required this.rows});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parsed = DateTime.tryParse(date);
    final label = parsed == null
        ? date
        : DateFormat('EEEE, MMM d').format(parsed);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            top: AppSizes.p12,
            bottom: AppSizes.p8,
            left: AppSizes.p4,
          ),
          child: Text(
            label,
            style: GoogleFonts.inter(
              fontSize: AppSizes.s13,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        CustomCard(
          padding: AppSizes.p4,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                _PersonRow(row: rows[i]),
                if (i != rows.length - 1)
                  Divider(
                    height: 1,
                    indent: AppSizes.p16,
                    endIndent: AppSizes.p16,
                    color: theme.dividerColor,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _PersonRow extends StatelessWidget {
  final Map<String, dynamic> row;

  const _PersonRow({required this.row});

  ({Color color, String label}) _status() {
    final raw = row['status']?.toString() ?? 'ABSENT';
    return switch (raw) {
      'PRESENT' => (color: AppColors.present, label: AppStrings.present),
      'LATE' => (color: AppColors.late, label: AppStrings.late),
      'REMOTE' => (color: AppColors.remote, label: AppStrings.workingRemote),
      'ON_LEAVE' => (color: AppColors.onLeave, label: AppStrings.onLeaveLabel),
      _ => (color: AppColors.absent, label: AppStrings.absent),
    };
  }

  String? _time(dynamic value) {
    if (value == null) return null;
    final parsed = DateTime.tryParse(value.toString());
    if (parsed == null) return null;
    return DateFormat('HH:mm').format(parsed.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = _status();
    final clockIn = _time(row['clockIn']);
    final clockOut = _time(row['clockOut']);
    final department = row['department']?.toString() ?? '';
    final position = row['position']?.toString() ?? '';
    final subtitle = [
      position,
      department,
    ].where((v) => v.isNotEmpty).join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSizes.p16,
        vertical: AppSizes.p12,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row['userName']?.toString() ?? AppStrings.unknown,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s14,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                if (clockIn != null)
                  Text(
                    clockOut == null
                        ? '${AppStrings.clockIn} $clockIn'
                        : '$clockIn – $clockOut',
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSizes.p8),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSizes.p8,
              vertical: AppSizes.p4,
            ),
            decoration: BoxDecoration(
              color: status.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppSizes.rFull),
            ),
            child: Text(
              status.label,
              style: GoogleFonts.inter(
                fontSize: AppSizes.s11,
                fontWeight: FontWeight.w600,
                color: status.color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
