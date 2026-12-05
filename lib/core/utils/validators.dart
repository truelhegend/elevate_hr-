import '../constants/app_strings.dart';

class Validators {
  Validators._();

  static String? required(String? value, [String? fieldName]) {
    if (value == null || value.trim().isEmpty) {
      if (fieldName == null) return AppStrings.thisFieldIsRequired;
      return '$fieldName ${AppStrings.isRequired}';
    }
    return null;
  }

  static String? email(String? value) {
    if (value == null || value.trim().isEmpty) {
      return AppStrings.emailIsRequired;
    }
    final emailRegex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (!emailRegex.hasMatch(value.trim())) {
      return AppStrings.invalidEmail;
    }
    return null;
  }

  static String? password(String? value) {
    if (value == null || value.isEmpty) {
      return AppStrings.passwordIsRequired;
    }
    if (value.length < 8) {
      return AppStrings.passwordMinLength;
    }
    if (!value.contains(RegExp(r'[A-Z]'))) {
      return AppStrings.passwordNeedsUppercase;
    }
    if (!value.contains(RegExp(r'[0-9]'))) {
      return AppStrings.passwordNeedsNumber;
    }
    return null;
  }

  static String? phone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return AppStrings.phoneIsRequired;
    }
    final phoneRegex = RegExp(r'^\+?[\d\s-]{10,}$');
    if (!phoneRegex.hasMatch(value.trim())) {
      return AppStrings.invalidPhone;
    }
    return null;
  }

  static String? minLength(String? value, int min, [String? fieldName]) {
    if (value == null || value.trim().isEmpty) {
      if (fieldName == null) return AppStrings.thisFieldIsRequired;
      return '$fieldName ${AppStrings.isRequired}';
    }
    if (value.trim().length < min) {
      return '${fieldName ?? AppStrings.thisField} ${AppStrings.mustBeAtLeast} $min ${AppStrings.characters}';
    }
    return null;
  }

  static String? maxLength(String? value, int max, [String? fieldName]) {
    if (value != null && value.trim().length > max) {
      return '${fieldName ?? AppStrings.thisField} ${AppStrings.mustNotExceed} $max ${AppStrings.characters}';
    }
    return null;
  }
}
