import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/app_strings.dart';
import '../../../core/data/models/report.dart';

/// Builds PDF and CSV exports from a report's stored summary.
///
/// Exports are generated on demand so every report is downloadable, even when
/// the original sender did not upload a file. Files are written to the app's
/// cache and handed to the system share sheet.
class ReportExporter {
  ReportExporter._();

  static final DateFormat _date = DateFormat('MMM d, y');

  static Future<File> pdf(Report report) async {
    final document = pw.Document();
    final metrics = report.metrics.entries.toList(growable: false);
    final columns = _columns(report);
    final rows = report.rows;

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Elevate HR · ${context.pageNumber}/${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ),
        build: (context) => [
          pw.Text(
            report.title,
            style: pw.TextStyle(
              fontSize: 20,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blueGrey900,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            '${report.type.label} · ${AppStrings.sentBy} '
            '${report.senderName.isEmpty ? AppStrings.unknown : report.senderName}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            _periodLabel(report),
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 14),
          pw.Divider(color: PdfColors.grey300),
          pw.SizedBox(height: 8),
          if (metrics.isNotEmpty) ...[
            pw.Text(
              AppStrings.reportSummary,
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.blueGrey900,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final metric in metrics)
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.grey100,
                      borderRadius: pw.BorderRadius.circular(6),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          metric.key,
                          style: const pw.TextStyle(
                            fontSize: 8,
                            color: PdfColors.grey600,
                          ),
                        ),
                        pw.Text(
                          _cell(metric.value),
                          style: pw.TextStyle(
                            fontSize: 12,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.blueGrey900,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            pw.SizedBox(height: 14),
          ],
          if (report.notes != null && report.notes!.trim().isNotEmpty) ...[
            pw.Text(
              AppStrings.notes,
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.blueGrey900,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              report.notes!,
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey800),
            ),
            pw.SizedBox(height: 14),
          ],
          if (columns.isNotEmpty && rows.isNotEmpty) ...[
            pw.Text(
              AppStrings.reportData,
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.blueGrey900,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: columns,
              data: [
                for (final row in rows)
                  [for (final column in columns) _cell(row[column])],
              ],
              headerStyle: pw.TextStyle(
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.blueGrey700,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 3,
              ),
              oddRowDecoration: const pw.BoxDecoration(
                color: PdfColors.grey100,
              ),
            ),
          ],
        ],
      ),
    );

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${_baseName(report)}.pdf');
    await file.writeAsBytes(await document.save(), flush: true);
    return file;
  }

  static Future<File> csv(Report report) async {
    final buffer = StringBuffer();
    void line(List<String> values) {
      buffer.writeln(values.map(_csvValue).join(','));
    }

    line([AppStrings.reports, report.title]);
    line([AppStrings.reportType, report.type.label]);
    line([
      AppStrings.from,
      report.senderName.isEmpty ? AppStrings.unknown : report.senderName,
    ]);
    line([AppStrings.to, report.recipientName]);
    line([AppStrings.period, _periodLabel(report)]);
    if (report.department != null && report.department!.isNotEmpty) {
      line([AppStrings.department, report.department!]);
    }
    line([AppStrings.sent, _date.format(report.createdAt)]);
    buffer.writeln();

    if (report.metrics.isNotEmpty) {
      line([AppStrings.reportSummary, '']);
      report.metrics.forEach((key, value) {
        line([key, _cell(value)]);
      });
      buffer.writeln();
    }

    if (report.notes != null && report.notes!.trim().isNotEmpty) {
      line([AppStrings.notes]);
      line([report.notes!]);
      buffer.writeln();
    }

    final columns = _columns(report);
    if (columns.isNotEmpty && report.rows.isNotEmpty) {
      line(columns);
      for (final row in report.rows) {
        line([for (final column in columns) _cell(row[column])]);
      }
    } else if (report.metrics.isEmpty) {
      line([AppStrings.noReportData]);
    }

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${_baseName(report)}.csv');
    await file.writeAsString(buffer.toString(), flush: true);
    return file;
  }

  static Future<void> share(
    File file, {
    required String title,
    required String mimeType,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mimeType)],
        subject: title,
        title: title,
      ),
    );
  }

  static List<String> _columns(Report report) {
    if (report.columns.isNotEmpty) return report.columns;
    if (report.rows.isEmpty) return const [];
    return report.rows.first.keys.toList(growable: false);
  }

  static String _periodLabel(Report report) {
    final start = report.periodStart;
    final end = report.periodEnd;
    if (start == null && end == null) return AppStrings.allTime;
    if (start != null && end != null) {
      return '${_date.format(start)} – ${_date.format(end)}';
    }
    return _date.format(start ?? end!);
  }

  static String _cell(dynamic value) {
    if (value == null) return '';
    if (value is Map || value is List) return value.toString();
    return value.toString();
  }

  static String _csvValue(String value) {
    final escaped = value.replaceAll('"', '""');
    if (escaped.contains(',') ||
        escaped.contains('"') ||
        escaped.contains('\n')) {
      return '"$escaped"';
    }
    return escaped;
  }

  static String _baseName(Report report) {
    final safe = report.title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final stamp = DateFormat('yyyyMMdd').format(report.createdAt);
    return '${safe.isEmpty ? 'report' : safe}-$stamp';
  }
}
