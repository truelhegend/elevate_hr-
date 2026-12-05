import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../shared/widgets/custom_card.dart';
import '../../../shared/widgets/settings_section.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  Future<void> _launch(BuildContext context, Uri uri) async {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.emailClientError)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.helpSupportTitle)),
      body: ListView(
        padding: const EdgeInsets.all(AppSizes.p16),
        children: [
          CustomCard(
            padding: AppSizes.p20,
            color: AppColors.primary,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.support_agent_rounded,
                  color: Colors.white,
                  size: 32,
                ),
                const SizedBox(height: AppSizes.p12),
                Text(
                  AppStrings.helpHeroTitle,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppStrings.helpHeroBody,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s13,
                    color: Colors.white.withValues(alpha: 0.85),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSizes.p16),
          SettingsSection(
            title: AppStrings.contactSection,
            children: [
              SettingsTile(
                icon: Icons.mail_outline_rounded,
                title: AppStrings.supportEmail,
                subtitle: AppStrings.contactEmail,
                onTap: () => _launch(
                  context,
                  Uri.parse('mailto:${AppStrings.contactEmail}'),
                ),
              ),
              SettingsTile(
                icon: Icons.phone_outlined,
                title: AppStrings.supportPhone,
                subtitle:
                    '${AppStrings.contactPhone} · ${AppStrings.supportHours}',
                onTap: () => _launch(
                  context,
                  Uri.parse(
                    'tel:${AppStrings.contactPhone.replaceAll(' ', '')}',
                  ),
                ),
              ),
              SettingsTile(
                icon: Icons.bug_report_outlined,
                title: AppStrings.reportBug,
                subtitle: AppStrings.reportBugHint,
                onTap: () => _launch(
                  context,
                  Uri(
                    scheme: 'mailto',
                    path: AppStrings.contactEmail,
                    queryParameters: {
                      'subject': 'Elevate HR bug report',
                      'body': 'What happened:\n\nWhat you expected:\n\n'
                          'Device:\n\nApp version: ${AppStrings.version}',
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.p16),
          SettingsSection(
            title: AppStrings.faqSection,
            children: [
              _Faq(
                question: AppStrings.faqLeaveQuestion,
                answer: AppStrings.faqLeaveAnswer,
              ),
              _Faq(
                question: AppStrings.faqAttendanceQuestion,
                answer: AppStrings.faqAttendanceAnswer,
              ),
              _Faq(
                question: AppStrings.faqChatQuestion,
                answer: AppStrings.faqChatAnswer,
              ),
              _Faq(
                question: AppStrings.faqProfileQuestion,
                answer: AppStrings.faqProfileAnswer,
              ),
              _Faq(
                question: AppStrings.faqLanguageQuestion,
                answer: AppStrings.faqLanguageAnswer,
              ),
            ],
          ),
          const SizedBox(height: AppSizes.p24),
        ],
      ),
    );
  }
}

class _Faq extends StatelessWidget {
  final String question;
  final String answer;

  const _Faq({required this.question, required this.answer});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        iconColor: AppColors.primary,
        collapsedIconColor: AppColors.grey400,
        title: Text(
          question,
          style: GoogleFonts.inter(
            fontSize: AppSizes.s14,
            fontWeight: FontWeight.w500,
          ),
        ),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              answer,
              style: GoogleFonts.inter(
                fontSize: AppSizes.s13,
                color: AppColors.grey600,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
