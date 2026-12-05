import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/l10n/app_languages.dart';
import '../../../core/l10n/locale_provider.dart';
import '../../../shared/widgets/custom_text_field.dart';

class LanguageScreen extends ConsumerStatefulWidget {
  const LanguageScreen({super.key});

  @override
  ConsumerState<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends ConsumerState<LanguageScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<AppLanguage> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return appLanguages;
    return appLanguages
        .where(
          (language) =>
              language.englishName.toLowerCase().contains(query) ||
              language.nativeName.toLowerCase().contains(query) ||
              language.code.contains(query),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(localeProviderOverride).language;
    final languages = _filtered;

    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.languageTitle)),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.p16,
                AppSizes.p16,
                AppSizes.p16,
                AppSizes.p8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSizes.p16),
                    decoration: BoxDecoration(
                      color: AppColors.primarySurface,
                      borderRadius: BorderRadius.circular(AppSizes.r16),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(AppSizes.r12),
                          ),
                          child: Text(
                            current.code.toUpperCase(),
                            style: GoogleFonts.inter(
                              fontSize: AppSizes.s13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSizes.p12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.currentLanguage,
                                style: GoogleFonts.inter(
                                  fontSize: AppSizes.s11,
                                  color: AppColors.grey500,
                                  letterSpacing: 0.4,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${current.nativeName} · ${current.englishName}',
                                style: GoogleFonts.inter(
                                  fontSize: AppSizes.s15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSizes.p12),
                  Text(
                    AppStrings.languageDescription,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s13,
                      color: AppColors.grey600,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: AppSizes.p16),
                  CustomTextField(
                    controller: _search,
                    hintText: AppStrings.searchLanguages,
                    prefixIcon: Icons.search_rounded,
                    onChanged: (value) => setState(() => _query = value),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: languages.isEmpty
                  ? Center(
                      child: Text(
                        AppStrings.noData,
                        style: GoogleFonts.inter(color: AppColors.grey500),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(
                        AppSizes.p16,
                        AppSizes.p8,
                        AppSizes.p16,
                        AppSizes.p24,
                      ),
                      itemCount: languages.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSizes.p8),
                      itemBuilder: (context, index) {
                        final language = languages[index];
                        final selected = language.code == current.code;
                        return Material(
                          color: selected
                              ? AppColors.primarySurface
                              : Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(AppSizes.r12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(AppSizes.r12),
                            onTap: () async {
                              await ref
                                  .read(localeProviderOverride.notifier)
                                  .setLanguage(language.code);
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '${AppStrings.languageChanged}: ${language.nativeName}',
                                  ),
                                  duration: const Duration(seconds: 1),
                                ),
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSizes.p16,
                                vertical: AppSizes.p14,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: selected
                                          ? AppColors.primary
                                          : AppColors.grey100,
                                      borderRadius:
                                          BorderRadius.circular(AppSizes.r10),
                                    ),
                                    child: Text(
                                      language.code.toUpperCase(),
                                      style: GoogleFonts.inter(
                                        fontSize: AppSizes.s12,
                                        fontWeight: FontWeight.w700,
                                        color: selected
                                            ? Colors.white
                                            : AppColors.grey600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSizes.p12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          language.nativeName,
                                          style: GoogleFonts.inter(
                                            fontSize: AppSizes.s15,
                                            fontWeight: FontWeight.w600,
                                            color: selected
                                                ? AppColors.primaryDark
                                                : null,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          language.englishName,
                                          style: GoogleFonts.inter(
                                            fontSize: AppSizes.s12,
                                            color: AppColors.grey500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (selected)
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      color: AppColors.primary,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
