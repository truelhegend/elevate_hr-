import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/data/models/user.dart';
import '../../../core/data/providers.dart';
import '../../../shared/widgets/custom_card.dart';
import '../report_routing.dart';

/// Ask the next person in the chain for a report.
///
/// Senior managers request from HR; department managers request from their
/// senior manager. The database `request_report` RPC enforces the same rule.
class RequestReportScreen extends ConsumerStatefulWidget {
  const RequestReportScreen({super.key});

  @override
  ConsumerState<RequestReportScreen> createState() =>
      _RequestReportScreenState();
}

class _RequestReportScreenState extends ConsumerState<RequestReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _notesController = TextEditingController();

  List<User> _recipients = const [];
  String? _recipientId;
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
          people
              .where((person) => ReportRouting.canRequest(me, person))
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name));

      if (!mounted) return;
      setState(() {
        _recipients = recipients;
        _recipientId = recipients.length == 1 ? recipients.first.id : null;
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

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    final recipientId = _recipientId;
    if (recipientId == null) return;

    setState(() => _isSending = true);
    try {
      await ref
          .read(reportRepositoryProvider)
          .requestReport(
            fromId: recipientId,
            title: _titleController.text.trim(),
            notes: _notesController.text.trim(),
          );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppStrings.reportRequestSent)));
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSending = false);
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

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.requestAReport),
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
                  AppStrings.requestAReport,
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
                const SizedBox(height: AppSizes.p16),
                _label(theme, AppStrings.requestFrom),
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
                            '${person.name} · '
                            '${person.role == UserRole.admin ? AppStrings.reportRoleHr : AppStrings.reportRoleSeniorManager}',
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
                const SizedBox(height: AppSizes.p16),
                _label(theme, AppStrings.reportTitle),
                TextFormField(
                  controller: _titleController,
                  enabled: !_isSending,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: _decoration(
                    theme,
                  ).copyWith(hintText: AppStrings.requestReportHint),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? AppStrings.titleIsRequired
                      : null,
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
          const SizedBox(height: AppSizes.p24),
          FilledButton.icon(
            onPressed: _isSending || _recipients.isEmpty ? null : _send,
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
              _isSending ? AppStrings.exporting : AppStrings.sendRequest,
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
