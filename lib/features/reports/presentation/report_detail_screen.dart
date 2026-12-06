import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/data/models/report.dart';
import '../../../core/data/providers.dart';
import '../../../shared/widgets/custom_card.dart';
import '../services/report_exporter.dart';

/// In-app report view with PDF and CSV export.
class ReportDetailScreen extends ConsumerStatefulWidget {
  const ReportDetailScreen({super.key, required this.report});

  final Report report;

  @override
  ConsumerState<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends ConsumerState<ReportDetailScreen> {
  late Report _report;
  bool _isExporting = false;
  String? _exportingLabel;

  @override
  void initState() {
    super.initState();
    _report = widget.report;
    WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
  }

  Future<void> _markRead() async {
    if (!_report.isUnread) return;
    try {
      final uid = ref.read(authRepositoryProvider).currentUser?.id;
      if (uid == null || uid != _report.recipientId) return;
      await ref.read(reportRepositoryProvider).markRead(_report.id);
      if (!mounted) return;
      setState(() {
        _report = Report(
          id: _report.id,
          title: _report.title,
          type: _report.type,
          senderId: _report.senderId,
          senderName: _report.senderName,
          senderRole: _report.senderRole,
          senderDepartment: _report.senderDepartment,
          recipientId: _report.recipientId,
          recipientName: _report.recipientName,
          status: 'READ',
          createdAt: _report.createdAt,
          periodStart: _report.periodStart,
          periodEnd: _report.periodEnd,
          department: _report.department,
          summary: _report.summary,
          notes: _report.notes,
          storagePath: _report.storagePath,
          fileName: _report.fileName,
          csvPath: _report.csvPath,
          csvFileName: _report.csvFileName,
          readAt: DateTime.now(),
        );
      });
    } catch (_) {
      // Read receipts are best effort; the report still renders.
    }
  }

  Future<void> _export({required bool pdf}) async {
    setState(() {
      _isExporting = true;
      _exportingLabel = pdf ? AppStrings.exportPdf : AppStrings.exportCsv;
    });

    try {
      final file = pdf
          ? await ReportExporter.pdf(_report)
          : await ReportExporter.csv(_report);
      await ReportExporter.share(
        file,
        title: _report.title,
        mimeType: pdf ? 'application/pdf' : 'text/csv',
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${AppStrings.exportFailed}: '
            '${error.toString().replaceFirst('Exception: ', '')}',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isExporting = false;
          _exportingLabel = null;
        });
      }
    }
  }

  Future<void> _openAttachment() async {
    final path = _report.storagePath;
    if (path == null) return;
    try {
      final url = await ref.read(reportRepositoryProvider).signedUrl(path);
      if (!mounted) return;
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metrics = _report.metrics;
    final rows = _report.rows;
    final columns = _report.columns.isEmpty && rows.isNotEmpty
        ? rows.first.keys.toList(growable: false)
        : _report.columns;

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.reportDetails),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSizes.p16),
        children: [
          CustomCard(
            padding: AppSizes.p16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSizes.p8,
                        vertical: AppSizes.p4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(AppSizes.rFull),
                      ),
                      child: Text(
                        _report.type.label,
                        style: GoogleFonts.inter(
                          fontSize: AppSizes.s10,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (_report.isUnread)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSizes.p8,
                          vertical: AppSizes.p4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.info.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppSizes.rFull),
                        ),
                        child: Text(
                          AppStrings.unread,
                          style: GoogleFonts.inter(
                            fontSize: AppSizes.s10,
                            fontWeight: FontWeight.w600,
                            color: AppColors.info,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSizes.p8),
                Text(
                  _report.title,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s18,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: AppSizes.p8),
                _MetaLine(
                  icon: Icons.person_outline_rounded,
                  text:
                      '${AppStrings.from}: '
                      '${_report.senderName.isEmpty ? AppStrings.unknown : _report.senderName}',
                ),
                _MetaLine(
                  icon: Icons.arrow_forward_rounded,
                  text: '${AppStrings.to}: ${_report.recipientName}',
                ),
                _MetaLine(
                  icon: Icons.date_range_rounded,
                  text: _periodLabel(_report),
                ),
                if (_report.department != null &&
                    _report.department!.isNotEmpty)
                  _MetaLine(
                    icon: Icons.apartment_rounded,
                    text: '${AppStrings.department}: ${_report.department}',
                  ),
                _MetaLine(
                  icon: Icons.schedule_rounded,
                  text:
                      '${AppStrings.sent}: '
                      '${DateFormat('MMM d, y · HH:mm').format(_report.createdAt)}',
                ),
              ],
            ),
          ),
          if (metrics.isNotEmpty) ...[
            const SizedBox(height: AppSizes.p16),
            Text(
              AppStrings.reportSummary,
              style: GoogleFonts.inter(
                fontSize: AppSizes.s14,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: AppSizes.p8),
            Wrap(
              spacing: AppSizes.p8,
              runSpacing: AppSizes.p8,
              children: [
                for (final metric in metrics.entries)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSizes.p12,
                      vertical: AppSizes.p8,
                    ),
                    decoration: BoxDecoration(
                      color: theme.cardColor,
                      borderRadius: BorderRadius.circular(AppSizes.r12),
                      border: Border.all(color: theme.dividerColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          metric.key,
                          style: GoogleFonts.inter(
                            fontSize: AppSizes.s10,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          _cell(metric.value),
                          style: GoogleFonts.inter(
                            fontSize: AppSizes.s16,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          if (_report.notes != null && _report.notes!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSizes.p16),
            CustomCard(
              padding: AppSizes.p16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.notes,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s13,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: AppSizes.p6),
                  Text(
                    _report.notes!,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s13,
                      height: 1.4,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (columns.isNotEmpty && rows.isNotEmpty) ...[
            const SizedBox(height: AppSizes.p16),
            Row(
              children: [
                Text(
                  AppStrings.reportData,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s14,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const Spacer(),
                if (rows.length > 100)
                  Text(
                    AppStrings.reportRowsLimited,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s10,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSizes.p8),
            CustomCard(
              padding: AppSizes.p4,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  columnSpacing: AppSizes.p20,
                  horizontalMargin: AppSizes.p12,
                  headingRowHeight: 40,
                  dataRowMinHeight: 40,
                  dataRowMaxHeight: 52,
                  headingTextStyle: GoogleFonts.inter(
                    fontSize: AppSizes.s11,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  dataTextStyle: GoogleFonts.inter(
                    fontSize: AppSizes.s11,
                    color: theme.colorScheme.onSurface,
                  ),
                  columns: [
                    for (final column in columns)
                      DataColumn(label: Text(column)),
                  ],
                  rows: [
                    for (final row in rows.take(100))
                      DataRow(
                        cells: [
                          for (final column in columns)
                            DataCell(
                              Text(
                                _cell(row[column]),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (_report.storagePath != null) ...[
            const SizedBox(height: AppSizes.p16),
            CustomCard(
              padding: 0,
              child: ListTile(
                leading: const Icon(
                  Icons.attach_file_rounded,
                  color: AppColors.primary,
                ),
                title: Text(
                  _report.fileName ?? AppStrings.attachment,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(AppStrings.reportOpenAttachment),
                trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                onTap: _openAttachment,
              ),
            ),
          ],
          const SizedBox(height: AppSizes.p24),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(
          AppSizes.p16,
          AppSizes.p8,
          AppSizes.p16,
          AppSizes.p12,
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isExporting ? null : () => _export(pdf: true),
                icon: _isExporting && _exportingLabel == AppStrings.exportPdf
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: Text(AppStrings.exportPdf),
              ),
            ),
            const SizedBox(width: AppSizes.p12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isExporting ? null : () => _export(pdf: false),
                icon: _isExporting && _exportingLabel == AppStrings.exportCsv
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.grid_on_rounded, size: 18),
                label: Text(AppStrings.exportCsv),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _cell(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  static String _periodLabel(Report report) {
    final start = report.periodStart;
    final end = report.periodEnd;
    if (start == null && end == null) {
      return '${AppStrings.period}: ${AppStrings.allTime}';
    }
    final formatter = DateFormat('MMM d, y');
    final value = start != null && end != null
        ? '${formatter.format(start)} – ${formatter.format(end)}'
        : formatter.format((start ?? end)!);
    return '${AppStrings.period}: $value';
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSizes.p4),
      child: Row(
        children: [
          Icon(icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: AppSizes.p6),
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: AppSizes.s11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
