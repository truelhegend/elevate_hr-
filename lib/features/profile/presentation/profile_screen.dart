import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/data/models/user.dart';
import '../../../core/data/providers.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../main.dart';
import '../../../shared/widgets/custom_card.dart';
import '../../../shared/widgets/settings_section.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  User? _user;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final user = await ref.read(employeeRepositoryProvider).getProfile();
      if (mounted) {
        setState(() {
          _user = user;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _user = ref.read(authRepositoryProvider).currentUser;
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _openEditProfile() async {
    final updated = await context.push<bool>('/settings/edit-profile');
    if (updated == true) {
      await _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const SafeArea(
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final user = _user;

    if (user == null) {
      return SafeArea(
        child: Center(child: Text(AppStrings.failedLoadProfile)),
      );
    }

    final themeProvider = ref.watch(themeProviderOverride);
    final language = ref.watch(localeProviderOverride).language;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSizes.p16),
        child: Column(
          children: [
            CustomCard(
              padding: AppSizes.p24,
              onTap: _openEditProfile,
              child: Column(
                children: [
                  Stack(
                    children: [
                      CircleAvatar(
                        radius: 48,
                        backgroundColor: AppColors.primarySurface,
                        child: Text(
                          user.initials,
                          style: GoogleFonts.inter(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.edit_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    user.name,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    user.position.isEmpty ? AppStrings.unknown : user.position,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s14,
                      color: AppColors.grey500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    user.email,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s13,
                      color: AppColors.grey400,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _ProfileStat(
                        label: AppStrings.department,
                        value: user.department.isEmpty
                            ? AppStrings.unknown
                            : user.department,
                      ),
                      Container(
                        width: 1,
                        height: 32,
                        color: AppColors.grey200,
                        margin: const EdgeInsets.symmetric(horizontal: 24),
                      ),
                      _ProfileStat(
                        label: AppStrings.employeeId,
                        value: user.employeeId,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    AppStrings.editProfileSubtitle,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s12,
                      color: AppColors.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            )
                .animate()
                .fadeIn(duration: 600.ms)
                .slideY(begin: -0.05, end: 0),

            const SizedBox(height: 16),

            SettingsSection(
              title: AppStrings.settings,
              children: [
                SettingsTile(
                  icon: Icons.person_outline_rounded,
                  title: AppStrings.editProfile,
                  subtitle: AppStrings.editProfileSubtitle,
                  onTap: _openEditProfile,
                ),
                SettingsTile(
                  icon: Icons.notifications_outlined,
                  title: AppStrings.notificationSettings,
                  subtitle: AppStrings.notificationSettingsSubtitle,
                  onTap: () => context.push('/settings/notifications'),
                ),
                SettingsTile(
                  icon: Icons.lock_outline_rounded,
                  title: AppStrings.privacySecurity,
                  subtitle: AppStrings.privacySecuritySubtitle,
                  onTap: () => context.push('/settings/privacy'),
                ),
                SettingsTile(
                  icon: Icons.language_rounded,
                  title: AppStrings.language,
                  subtitle: AppStrings.languageSubtitle,
                  trailing: Text(
                    language.nativeName,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s13,
                      color: AppColors.grey500,
                    ),
                  ),
                  onTap: () => context.push('/settings/language'),
                ),
              ],
            ).animate().fadeIn(delay: 200.ms, duration: 600.ms),

            const SizedBox(height: 16),

            SettingsSection(
              title: AppStrings.preferences,
              children: [
                SettingsTile(
                  icon: Icons.dark_mode_outlined,
                  title: AppStrings.darkMode,
                  showChevron: false,
                  onTap: () {
                    ref.read(themeProviderOverride.notifier).toggleTheme();
                  },
                  trailing: Switch(
                    value: themeProvider.isDark,
                    onChanged: (_) {
                      ref.read(themeProviderOverride.notifier).toggleTheme();
                    },
                    activeThumbColor: AppColors.primary,
                  ),
                ),
                SettingsTile(
                  icon: Icons.help_outline_rounded,
                  title: AppStrings.helpSupport,
                  subtitle: AppStrings.helpSupportSubtitle,
                  onTap: () => context.push('/settings/help'),
                ),
                SettingsTile(
                  icon: Icons.info_outline_rounded,
                  title: AppStrings.about,
                  trailing: Text(
                    AppStrings.version,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s13,
                      color: AppColors.grey500,
                    ),
                  ),
                  onTap: () => context.push('/settings/about'),
                ),
              ],
            ).animate().fadeIn(delay: 400.ms, duration: 600.ms),

            const SizedBox(height: 16),

            CustomCard(
              padding: AppSizes.p16,
              onTap: _showLogoutDialog,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.logout_rounded,
                    color: AppColors.error,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppStrings.logout,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s16,
                      fontWeight: FontWeight.w600,
                      color: AppColors.error,
                    ),
                  ),
                ],
              ),
            ).animate().fadeIn(delay: 600.ms, duration: 600.ms),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          AppStrings.logout,
          style: GoogleFonts.inter(fontWeight: FontWeight.w600),
        ),
        content: Text(
          AppStrings.logoutConfirm,
          style: GoogleFonts.inter(color: AppColors.grey600),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              AppStrings.cancel,
              style: GoogleFonts.inter(color: AppColors.grey500),
            ),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await ref.read(authStateProvider.notifier).logout();
              if (context.mounted) {
                context.go('/login');
              }
            },
            child: Text(
              AppStrings.logout,
              style: GoogleFonts.inter(
                color: AppColors.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileStat extends StatelessWidget {
  final String label;
  final String value;

  const _ProfileStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: AppSizes.s16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: GoogleFonts.inter(
            fontSize: AppSizes.s12,
            color: AppColors.grey500,
          ),
        ),
      ],
    );
  }
}
