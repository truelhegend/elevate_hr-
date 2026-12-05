import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/data/models/user.dart';
import '../../../core/data/providers.dart';
import '../../../shared/widgets/custom_text_field.dart';
import '../../../shared/widgets/primary_button.dart';

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _phone = TextEditingController();
  final _position = TextEditingController();

  User? _user;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _phone.dispose();
    _position.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final user = await ref.read(employeeRepositoryProvider).getProfile();
      if (!mounted) return;
      _firstName.text = user.firstName;
      _lastName.text = user.lastName;
      _phone.text = user.phone ?? '';
      _position.text = user.position;
      setState(() {
        _user = user;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _user = ref.read(authRepositoryProvider).currentUser;
        _error = AppStrings.profileSaveFailed;
        _isLoading = false;
      });
    }
  }

  String? _required(String? value) {
    if (value == null || value.trim().isEmpty) {
      return AppStrings.requiredField;
    }
    return null;
  }

  String? _validatePhone(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 7) return AppStrings.phoneTooShort;
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final user = _user;
    if (user == null) return;

    setState(() => _isSaving = true);

    try {
      await ref.read(employeeRepositoryProvider).updateProfile(
            user.id,
            firstName: _firstName.text.trim(),
            lastName: _lastName.text.trim(),
            phone: _phone.text.trim(),
            position: _position.text.trim(),
          );
      await ref.read(authRepositoryProvider).refreshProfile();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.profileSaved),
          backgroundColor: AppColors.success,
        ),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${AppStrings.profileSaveFailed}: ${_message(e)}'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  String _message(Object error) {
    final text = error.toString();
    return text.replaceFirst('Exception: ', '');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.editProfileTitle),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _user == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSizes.p24),
                    child: Text(_error ?? AppStrings.failedLoadProfile),
                  ),
                )
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(AppSizes.p16),
                    children: [
                      Center(
                        child: CircleAvatar(
                          radius: 42,
                          backgroundColor: AppColors.primarySurface,
                          child: Text(
                            _user!.initials,
                            style: GoogleFonts.inter(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSizes.p24),
                      Text(
                        AppStrings.personalInformation,
                        style: GoogleFonts.inter(
                          fontSize: AppSizes.s13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.grey500,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: AppSizes.p12),
                      CustomTextField(
                        controller: _firstName,
                        labelText: AppStrings.firstName,
                        hintText: AppStrings.firstNameHint,
                        prefixIcon: Icons.person_outline_rounded,
                        textInputAction: TextInputAction.next,
                        validator: _required,
                      ),
                      const SizedBox(height: AppSizes.p12),
                      CustomTextField(
                        controller: _lastName,
                        labelText: AppStrings.lastName,
                        hintText: AppStrings.lastNameHint,
                        prefixIcon: Icons.person_outline_rounded,
                        textInputAction: TextInputAction.next,
                        validator: _required,
                      ),
                      const SizedBox(height: AppSizes.p24),
                      Text(
                        AppStrings.contactInformation,
                        style: GoogleFonts.inter(
                          fontSize: AppSizes.s13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.grey500,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: AppSizes.p12),
                      CustomTextField(
                        controller: _phone,
                        labelText: AppStrings.phone,
                        hintText: AppStrings.phoneHint,
                        prefixIcon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        validator: _validatePhone,
                      ),
                      const SizedBox(height: AppSizes.p12),
                      CustomTextField(
                        initialValue: _user!.email,
                        labelText: AppStrings.email,
                        prefixIcon: Icons.mail_outline_rounded,
                        enabled: false,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        AppStrings.emailReadOnlyHint,
                        style: GoogleFonts.inter(
                          fontSize: AppSizes.s12,
                          color: AppColors.grey500,
                        ),
                      ),
                      const SizedBox(height: AppSizes.p24),
                      Text(
                        AppStrings.workInformation,
                        style: GoogleFonts.inter(
                          fontSize: AppSizes.s13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.grey500,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: AppSizes.p12),
                      CustomTextField(
                        controller: _position,
                        labelText: AppStrings.position,
                        hintText: AppStrings.positionHint,
                        prefixIcon: Icons.badge_outlined,
                        textInputAction: TextInputAction.done,
                      ),
                      const SizedBox(height: AppSizes.p12),
                      CustomTextField(
                        initialValue: _user!.department,
                        labelText: AppStrings.department,
                        prefixIcon: Icons.apartment_rounded,
                        enabled: false,
                      ),
                      const SizedBox(height: AppSizes.p32),
                      PrimaryButton(
                        text: _isSaving
                            ? AppStrings.pleaseWait
                            : AppStrings.saveChanges,
                        isLoading: _isSaving,
                        onPressed: _isSaving ? null : _save,
                        width: double.infinity,
                      ),
                      const SizedBox(height: AppSizes.p16),
                    ],
                  ),
                ),
    );
  }
}
