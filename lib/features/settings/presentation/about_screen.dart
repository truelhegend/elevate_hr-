import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../shared/widgets/custom_card.dart';
import '../../../shared/widgets/settings_section.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  void _showText(BuildContext context, String title, String body) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.r16),
        ),
        title: Text(title),
        content: SingleChildScrollView(
          child: Text(body, style: GoogleFonts.inter(height: 1.5)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppStrings.close),
          ),
        ],
      ),
    );
  }

  Future<void> _openWebsite(BuildContext context) async {
    final opened = await launchUrl(
      Uri.parse('https://elevatehr.com'),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.errorOccurred)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.aboutTitle)),
      body: ListView(
        padding: const EdgeInsets.all(AppSizes.p16),
        children: [
          CustomCard(
            padding: AppSizes.p24,
            child: Column(
              children: [
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(AppSizes.r20),
                  ),
                  child: const Icon(
                    Icons.trending_up_rounded,
                    size: 40,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: AppSizes.p16),
                Text(
                  AppStrings.appName,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  AppStrings.appTagline,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s13,
                    color: AppColors.grey500,
                  ),
                ),
                const SizedBox(height: AppSizes.p12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSizes.p12,
                    vertical: AppSizes.p6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySurface,
                    borderRadius: BorderRadius.circular(AppSizes.rFull),
                  ),
                  child: Text(
                    '${AppStrings.appVersion} ${AppStrings.version} (6)',
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: AppSizes.p20),
                Text(
                  AppStrings.aboutDescription,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s13,
                    color: AppColors.grey600,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSizes.p16),
          SettingsSection(
            title: AppStrings.legalSection,
            children: [
              SettingsTile(
                icon: Icons.privacy_tip_outlined,
                title: AppStrings.privacyPolicyTitle,
                onTap: () => _showText(
                  context,
                  AppStrings.privacyPolicyTitle,
                  AppStrings.privacyPolicyBody,
                ),
              ),
              SettingsTile(
                icon: Icons.description_outlined,
                title: AppStrings.termsOfService,
                onTap: () => _showText(
                  context,
                  AppStrings.termsOfService,
                  AppStrings.termsBody,
                ),
              ),
              SettingsTile(
                icon: Icons.code_rounded,
                title: AppStrings.viewLicenses,
                subtitle: AppStrings.openSourceHint,
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: AppStrings.appName,
                  applicationVersion: AppStrings.version,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.p16),
          SettingsSection(
            title: AppStrings.appSection,
            children: [
              SettingsTile(
                icon: Icons.language_rounded,
                title: AppStrings.visitWebsite,
                subtitle: AppStrings.companyWebsite,
                onTap: () => _openWebsite(context),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.p24),
          Text(
            AppStrings.madeWith,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: AppSizes.s12,
              color: AppColors.grey500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            AppStrings.copyright,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: AppSizes.s11,
              color: AppColors.grey400,
            ),
          ),
          const SizedBox(height: AppSizes.p24),
        ],
      ),
    );
  }
}
