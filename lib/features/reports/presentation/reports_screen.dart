import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/data/models/report.dart';
import '../../../core/data/models/user.dart';
import '../../../core/data/providers.dart';
import '../../../shared/widgets/custom_card.dart';
import '../report_routing.dart';
import 'compose_report_screen.dart';
import 'report_detail_screen.dart';
import 'request_report_screen.dart';

/// Report inbox, sent reports, and report requests.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  List<Report> _inbox = const [];
  List<Report> _sent = const [];
  List<ReportRequest> _requestsIn = const [];
  List<ReportRequest> _requestsSent = const [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 3,
      initialIndex: widget.initialTab.clamp(0, 2),
      vsync: this,
    );
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final repo = ref.read(reportRepositoryProvider);
      final results = await Future.wait([
        repo.getInbox(),
        repo.getSent(),
        repo.getRequestsInbox(),
        repo.getRequestsSent(),
      ]);

      if (!mounted) return;
      setState(() {
        _inbox = results[0] as List<Report>;
        _sent = results[1] as List<Report>;
        _requestsIn = results[2] as List<ReportRequest>;
        _requestsSent = results[3] as List<ReportRequest>;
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

  Future<void> _compose() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ComposeReportScreen()),
    );
    if (created == true) await _load();
  }

  Future<void> _requestReport() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const RequestReportScreen()),
    );
    if (created == true) {
      if (!mounted) return;
      _tabs.animateTo(2);
      await _load();
    }
  }

  Future<void> _open(Report report) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ReportDetailScreen(report: report)),
    );
    await _load();
  }

  Future<void> _fulfil(ReportRequest request) async {
    final matches = _sent
        .where((report) => report.recipientId == request.requestedById)
        .toList();

    if (matches.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppStrings.fulfilNoReports)));
      return;
    }

    final selected = await showModalBottomSheet<Report>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.p16,
                0,
                AppSizes.p16,
                AppSizes.p8,
              ),
              child: Text(
                AppStrings.selectReportToAttach,
                style: GoogleFonts.inter(
                  fontSize: AppSizes.s15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  final report = matches[index];
                  return ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: Text(report.title),
                    subtitle: Text(
                      '${report.type.label} · '
                      '${DateFormat('MMM d').format(report.createdAt)}',
                    ),
                    onTap: () => Navigator.of(context).pop(report),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (selected == null) return;

    try {
      await ref
          .read(reportRepositoryProvider)
          .fulfillRequest(requestId: request.id, reportId: selected.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.reportRequestFulfilled)),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  Future<void> _decide(
    ReportRequest request,
    ReportRequestStatus status,
  ) async {
    if (status == ReportRequestStatus.declined) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(AppStrings.decline),
          content: Text(request.title),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(AppStrings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(AppStrings.decline),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      await ref
          .read(reportRepositoryProvider)
          .decideRequest(request.id, status);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppStrings.reportRequestUpdated)));
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  int get _unreadCount => _inbox.where((report) => report.isUnread).length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    User? user;
    try {
      user = ref.read(authRepositoryProvider).currentUser;
    } catch (_) {
      user = null;
    }
    final canCompose = user == null || ReportRouting.canUseReports(user);
    final canRequest =
        user != null &&
        (user.role == UserRole.seniorManager ||
            user.role == UserRole.departmentManager);

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.reports),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          if (canRequest)
            IconButton(
              tooltip: AppStrings.requestAReport,
              icon: const Icon(Icons.request_quote_outlined),
              onPressed: _requestReport,
            ),
        ],
        bottom: TabBar(
          controller: _tabs,
          labelColor: AppColors.primary,
          indicatorColor: AppColors.primary,
          unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
          tabs: [
            Tab(
              text: _unreadCount > 0
                  ? '${AppStrings.reportsInbox} ($_unreadCount)'
                  : AppStrings.reportsInbox,
            ),
            Tab(text: AppStrings.reportsSent),
            Tab(text: AppStrings.reportRequests),
          ],
        ),
      ),
      floatingActionButton: canCompose
          ? FloatingActionButton.extended(
              onPressed: _compose,
              backgroundColor: AppColors.primary,
              icon: const Icon(Icons.add_rounded, color: Colors.white),
              label: Text(
                AppStrings.composeReport,
                style: const TextStyle(color: Colors.white),
              ),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _ErrorState(message: _error!, onRetry: _load)
          : TabBarView(
              controller: _tabs,
              children: [
                _ReportList(
                  reports: _inbox,
                  emptyTitle: AppStrings.noReports,
                  emptyHint: AppStrings.noReportsHint,
                  incoming: true,
                  onRefresh: _load,
                  onOpen: _open,
                ),
                _ReportList(
                  reports: _sent,
                  emptyTitle: AppStrings.noSentReports,
                  emptyHint: AppStrings.noSentReportsHint,
                  incoming: false,
                  onRefresh: _load,
                  onOpen: _open,
                ),
                _RequestsTab(
                  incoming: _requestsIn,
                  outgoing: _requestsSent,
                  onRefresh: _load,
                  onFulfil: _fulfil,
                  onDecline: (request) =>
                      _decide(request, ReportRequestStatus.declined),
                  onCancel: (request) =>
                      _decide(request, ReportRequestStatus.cancelled),
                ),
              ],
            ),
    );
  }
}

/// Compact entry point shown on the CEO and manager dashboards.
class ReportsShortcut extends StatelessWidget {
  const ReportsShortcut({super.key});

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
            color: AppColors.warning.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppSizes.r10),
          ),
          child: const Icon(
            Icons.description_outlined,
            size: 22,
            color: AppColors.warning,
          ),
        ),
        title: Text(
          AppStrings.reports,
          style: GoogleFonts.inter(
            fontSize: AppSizes.s14,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
        subtitle: Text(
          AppStrings.reportsSubtitle,
          style: GoogleFonts.inter(
            fontSize: AppSizes.s12,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: Icon(
          Icons.chevron_right_rounded,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const ReportsScreen())),
      ),
    );
  }
}

class _ReportList extends StatelessWidget {
  const _ReportList({
    required this.reports,
    required this.emptyTitle,
    required this.emptyHint,
    required this.incoming,
    required this.onRefresh,
    required this.onOpen,
  });

  final List<Report> reports;
  final String emptyTitle;
  final String emptyHint;
  final bool incoming;
  final Future<void> Function() onRefresh;
  final ValueChanged<Report> onOpen;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: reports.isEmpty
          ? ListView(
              padding: const EdgeInsets.all(AppSizes.p32),
              children: [
                const SizedBox(height: 48),
                _EmptyState(title: emptyTitle, hint: emptyHint),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.p16,
                AppSizes.p16,
                AppSizes.p16,
                AppSizes.p48,
              ),
              itemCount: reports.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSizes.p8),
              itemBuilder: (context, index) {
                final report = reports[index];
                return _ReportTile(
                  report: report,
                  incoming: incoming,
                  onTap: () => onOpen(report),
                );
              },
            ),
    );
  }
}

class _ReportTile extends StatelessWidget {
  const _ReportTile({
    required this.report,
    required this.incoming,
    required this.onTap,
  });

  final Report report;
  final bool incoming;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final person = incoming ? report.senderName : report.recipientName;
    final date = DateFormat('MMM d').format(report.createdAt);

    return CustomCard(
      padding: 0,
      onTap: onTap,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSizes.p14,
          vertical: AppSizes.p6,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.r16),
        ),
        leading: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(AppSizes.r12),
          ),
          child: const Icon(
            Icons.description_outlined,
            color: AppColors.primary,
            size: 20,
          ),
        ),
        title: Row(
          children: [
            if (incoming && report.isUnread)
              Container(
                width: 7,
                height: 7,
                margin: const EdgeInsets.only(right: AppSizes.p6),
                decoration: const BoxDecoration(
                  color: AppColors.info,
                  shape: BoxShape.circle,
                ),
              ),
            Expanded(
              child: Text(
                report.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: AppSizes.s14,
                  fontWeight: report.isUnread && incoming
                      ? FontWeight.w700
                      : FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            '${incoming ? AppStrings.from : AppStrings.to} $person · '
            '${report.type.label}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              fontSize: AppSizes.s11,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              date,
              style: GoogleFonts.inter(
                fontSize: AppSizes.s10,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _RequestsTab extends StatelessWidget {
  const _RequestsTab({
    required this.incoming,
    required this.outgoing,
    required this.onRefresh,
    required this.onFulfil,
    required this.onDecline,
    required this.onCancel,
  });

  final List<ReportRequest> incoming;
  final List<ReportRequest> outgoing;
  final Future<void> Function() onRefresh;
  final ValueChanged<ReportRequest> onFulfil;
  final ValueChanged<ReportRequest> onDecline;
  final ValueChanged<ReportRequest> onCancel;

  @override
  Widget build(BuildContext context) {
    if (incoming.isEmpty && outgoing.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          padding: const EdgeInsets.all(AppSizes.p32),
          children: [
            const SizedBox(height: 48),
            _EmptyState(
              title: AppStrings.noReportRequests,
              hint: AppStrings.noReportRequestsHint,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSizes.p16,
          AppSizes.p16,
          AppSizes.p16,
          AppSizes.p48,
        ),
        children: [
          if (incoming.isNotEmpty) ...[
            _SectionLabel(text: AppStrings.reportReceived),
            for (final request in incoming) ...[
              _RequestTile(
                request: request,
                incoming: true,
                onFulfil: () => onFulfil(request),
                onDecline: () => onDecline(request),
              ),
              const SizedBox(height: AppSizes.p8),
            ],
          ],
          if (outgoing.isNotEmpty) ...[
            const SizedBox(height: AppSizes.p8),
            _SectionLabel(text: AppStrings.reportRequests),
            for (final request in outgoing) ...[
              _RequestTile(
                request: request,
                incoming: false,
                onCancel: () => onCancel(request),
              ),
              const SizedBox(height: AppSizes.p8),
            ],
          ],
        ],
      ),
    );
  }
}

class _RequestTile extends StatelessWidget {
  const _RequestTile({
    required this.request,
    required this.incoming,
    this.onFulfil,
    this.onDecline,
    this.onCancel,
  });

  final ReportRequest request;
  final bool incoming;
  final VoidCallback? onFulfil;
  final VoidCallback? onDecline;
  final VoidCallback? onCancel;

  ({Color color, String label}) _status() => switch (request.status) {
    ReportRequestStatus.pending => (
      color: AppColors.warning,
      label: AppStrings.pending,
    ),
    ReportRequestStatus.fulfilled => (
      color: AppColors.success,
      label: AppStrings.fulfilled,
    ),
    ReportRequestStatus.declined => (
      color: AppColors.error,
      label: AppStrings.declined,
    ),
    ReportRequestStatus.cancelled => (
      color: AppColors.grey500,
      label: AppStrings.cancelled,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = _status();
    final person = incoming
        ? request.requestedByName
        : request.requestedFromName;

    return CustomCard(
      padding: AppSizes.p14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  request.title,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s14,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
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
                    fontSize: AppSizes.s10,
                    fontWeight: FontWeight.w600,
                    color: status.color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.p4),
          Text(
            '${incoming ? AppStrings.from : AppStrings.to} $person · '
            '${DateFormat('MMM d').format(request.createdAt)}',
            style: GoogleFonts.inter(
              fontSize: AppSizes.s11,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (request.notes != null && request.notes!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSizes.p6),
            Text(
              request.notes!,
              style: GoogleFonts.inter(
                fontSize: AppSizes.s12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (request.isPending && incoming) ...[
            const SizedBox(height: AppSizes.p6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: onDecline,
                  child: Text(AppStrings.decline),
                ),
                const SizedBox(width: AppSizes.p4),
                FilledButton(
                  onPressed: onFulfil,
                  child: Text(AppStrings.fulfil),
                ),
              ],
            ),
          ],
          if (request.isPending && !incoming) ...[
            const SizedBox(height: AppSizes.p6),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onCancel,
                child: Text(AppStrings.cancelRequest),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSizes.p8, left: AppSizes.p4),
      child: Text(
        text.toUpperCase(),
        style: GoogleFonts.inter(
          fontSize: AppSizes.s10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Icon(
          Icons.description_outlined,
          size: 44,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: AppSizes.p12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: AppSizes.s15,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: AppSizes.p4),
        Text(
          hint,
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: AppSizes.s12,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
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
