import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/data/providers.dart';
import '../../../shared/widgets/custom_card.dart';
import '../../../shared/widgets/custom_text_field.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/settings_section.dart';

class PrivacySecurityScreen extends ConsumerStatefulWidget {
  const PrivacySecurityScreen({super.key});

  @override
  ConsumerState<PrivacySecurityScreen> createState() =>
      _PrivacySecurityScreenState();
}

class _PrivacySecurityScreenState extends ConsumerState<PrivacySecurityScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();

  bool _savingPassword = false;
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _biometricAvailable = false;
  bool _biometricEnabled = true;

  @override
  void initState() {
    super.initState();
    _loadBiometrics();
  }

  @override
  void dispose() {
    _currentPassword.dispose();
    _newPassword.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _loadBiometrics() async {
    final available = await ref.read(biometricServiceProvider).isAvailable();
    if (!mounted) return;
    setState(() {
      _biometricAvailable = available;
      _biometricEnabled =
          ref.read(localStorageProvider).isBiometricEnabled && available;
    });
  }

  String? _required(String? value) {
    if (value == null || value.isEmpty) return AppStrings.requiredField;
    return null;
  }

  Future<void> _updatePassword() async {
    if (!_formKey.currentState!.validate()) return;

    if (_newPassword.text != _confirmPassword.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.passwordMismatch),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _savingPassword = true);

    try {
      await ref.read(employeeRepositoryProvider).changePassword(
            _currentPassword.text,
            _newPassword.text,
          );
      if (!mounted) return;
      setState(() => _savingPassword = false);
      _currentPassword.clear();
      _newPassword.clear();
      _confirmPassword.clear();
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.passwordChanged),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _savingPassword = false);
      final message = e.toString().toLowerCase();
      final friendly = message.contains('invalid login') ||
              message.contains('invalid credentials')
          ? AppStrings.currentPasswordWrong
          : '${AppStrings.passwordChangeFailed}: ${_clean(e)}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendly), backgroundColor: AppColors.error),
      );
    }
  }

  String _clean(Object error) {
    return error
        .toString()
        .replaceFirst('Exception: ', '')
        .replaceFirst('AuthException(message: ', '')
        .replaceFirst(', statusCode: 400)', '');
  }

  Future<void> _toggleBiometrics(bool value) async {
    if (!_biometricAvailable) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.biometricsUnavailable)),
      );
      return;
    }
    setState(() => _biometricEnabled = value);
    await ref.read(localStorageProvider).setBiometricEnabled(value);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          value ? AppStrings.biometricsEnabled : AppStrings.biometricsDisabled,
        ),
      ),
    );
  }

  void _showPrivacyPolicy() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.r16),
        ),
        title: Text(AppStrings.privacyPolicyTitle),
        content: SingleChildScrollView(
          child: Text(
            AppStrings.privacyPolicyBody,
            style: GoogleFonts.inter(height: 1.5),
          ),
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

  Future<void> _signOut() async {
    await ref.read(authStateProvider.notifier).logout();
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.privacySecurityTitle)),
      body: ListView(
        padding: const EdgeInsets.all(AppSizes.p16),
        children: [
          CustomCard(
            padding: AppSizes.p20,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.shield_outlined,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: AppSizes.p12),
                    Text(
                      AppStrings.privacySection,
                      style: GoogleFonts.inter(
                        fontSize: AppSizes.s16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSizes.p12),
                Text(
                  AppStrings.privacyPolicyBody,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s13,
                    color: AppColors.grey600,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: AppSizes.p8),
                TextButton.icon(
                  onPressed: _showPrivacyPolicy,
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: Text(AppStrings.privacyPolicyTitle),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSizes.p16),
          SettingsSection(
            title: AppStrings.biometricsSection,
            children: [
              SettingsTile(
                icon: Icons.fingerprint_rounded,
                title: AppStrings.biometricLogin,
                subtitle: _biometricAvailable
                    ? AppStrings.biometricsHint
                    : AppStrings.biometricsUnavailable,
                showChevron: false,
                trailing: Switch(
                  value: _biometricEnabled,
                  onChanged: _biometricAvailable ? _toggleBiometrics : null,
                  activeThumbColor: AppColors.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.p16),
          CustomCard(
            padding: AppSizes.p20,
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppStrings.changePassword,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppStrings.changePasswordHint,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s12,
                      color: AppColors.grey500,
                    ),
                  ),
                  const SizedBox(height: AppSizes.p16),
                  CustomTextField(
                    controller: _currentPassword,
                    labelText: AppStrings.currentPassword,
                    prefixIcon: Icons.lock_outline_rounded,
                    obscureText: _obscureCurrent,
                    textInputAction: TextInputAction.next,
                    validator: _required,
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscureCurrent = !_obscureCurrent),
                      icon: Icon(
                        _obscureCurrent
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSizes.p12),
                  CustomTextField(
                    controller: _newPassword,
                    labelText: AppStrings.newPassword,
                    prefixIcon: Icons.lock_reset_rounded,
                    obscureText: _obscureNew,
                    textInputAction: TextInputAction.next,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return AppStrings.newPasswordRequired;
                      }
                      if (value.length < 8) return AppStrings.passwordMinLength;
                      return null;
                    },
                    suffixIcon: IconButton(
                      onPressed: () => setState(() => _obscureNew = !_obscureNew),
                      icon: Icon(
                        _obscureNew
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSizes.p12),
                  CustomTextField(
                    controller: _confirmPassword,
                    labelText: AppStrings.confirmPassword,
                    prefixIcon: Icons.lock_reset_rounded,
                    obscureText: _obscureConfirm,
                    textInputAction: TextInputAction.done,
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return AppStrings.confirmPasswordRequired;
                      }
                      if (value != _newPassword.text) {
                        return AppStrings.passwordMismatch;
                      }
                      return null;
                    },
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscureConfirm = !_obscureConfirm),
                      icon: Icon(
                        _obscureConfirm
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSizes.p20),
                  PrimaryButton(
                    text: _savingPassword
                        ? AppStrings.pleaseWait
                        : AppStrings.updatePassword,
                    isLoading: _savingPassword,
                    onPressed: _savingPassword ? null : _updatePassword,
                    width: double.infinity,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSizes.p16),
          SettingsSection(
            title: AppStrings.securitySection,
            children: [
              SettingsTile(
                icon: Icons.logout_rounded,
                title: AppStrings.signOutEverywhere,
                subtitle: AppStrings.signOutEverywhereHint,
                onTap: _signOut,
              ),
            ],
          ),
          const SizedBox(height: AppSizes.p24),
        ],
      ),
    );
  }
}
