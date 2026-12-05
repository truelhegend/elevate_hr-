import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../shared/widgets/custom_card.dart';
import '../../../shared/widgets/settings_section.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  static const _masterKey = 'notify_all';
  static const _leaveKey = 'notify_leave';
  static const _attendanceKey = 'notify_attendance';
  static const _chatKey = 'notify_chat';
  static const _performanceKey = 'notify_performance';
  static const _announcementsKey = 'notify_announcements';

  bool _loading = true;
  bool _master = true;
  bool _leave = true;
  bool _attendance = true;
  bool _chat = true;
  bool _performance = true;
  bool _announcements = true;

  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _prefs = prefs;
      _master = prefs.getBool(_masterKey) ?? true;
      _leave = prefs.getBool(_leaveKey) ?? true;
      _attendance = prefs.getBool(_attendanceKey) ?? true;
      _chat = prefs.getBool(_chatKey) ?? true;
      _performance = prefs.getBool(_performanceKey) ?? true;
      _announcements = prefs.getBool(_announcementsKey) ?? true;
      _loading = false;
    });
  }

  Future<void> _set(String key, bool value) async {
    await _prefs?.setBool(key, value);
  }

  void _toggleMaster(bool value) {
    setState(() {
      _master = value;
      if (!value) {
        _leave = false;
        _attendance = false;
        _chat = false;
        _performance = false;
        _announcements = false;
      }
    });
    _set(_masterKey, value);
    _set(_leaveKey, _leave);
    _set(_attendanceKey, _attendance);
    _set(_chatKey, _chat);
    _set(_performanceKey, _performance);
    _set(_announcementsKey, _announcements);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppStrings.notificationsSaved)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.notificationSettings)),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(AppSizes.p16),
              children: [
                CustomCard(
                  padding: AppSizes.p16,
                  color: AppColors.primarySurface,
                  child: Row(
                    children: [
                      const Icon(
                        Icons.notifications_active_outlined,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: AppSizes.p12),
                      Expanded(
                        child: Text(
                          AppStrings.notificationsHint,
                          style: GoogleFonts.inter(
                            fontSize: AppSizes.s13,
                            color: AppColors.primaryDark,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSizes.p16),
                SettingsSection(
                  title: AppStrings.allNotifications,
                  children: [
                    SettingsTile(
                      icon: Icons.notifications_rounded,
                      title: AppStrings.enableNotifications,
                      subtitle: AppStrings.deviceOnlyNote,
                      showChevron: false,
                      onTap: () => _toggleMaster(!_master),
                      trailing: Switch(
                        value: _master,
                        onChanged: _toggleMaster,
                        activeThumbColor: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSizes.p16),
                SettingsSection(
                  title: AppStrings.preferences,
                  children: [
                    _toggleTile(
                      icon: Icons.event_available_outlined,
                      title: AppStrings.leaveUpdates,
                      value: _leave,
                      onChanged: (value) {
                        setState(() => _leave = value);
                        _set(_leaveKey, value);
                      },
                    ),
                    _toggleTile(
                      icon: Icons.access_time_rounded,
                      title: AppStrings.attendanceReminders,
                      value: _attendance,
                      onChanged: (value) {
                        setState(() => _attendance = value);
                        _set(_attendanceKey, value);
                      },
                    ),
                    _toggleTile(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: AppStrings.chatMessages,
                      value: _chat,
                      onChanged: (value) {
                        setState(() => _chat = value);
                        _set(_chatKey, value);
                      },
                    ),
                    _toggleTile(
                      icon: Icons.insights_outlined,
                      title: AppStrings.performanceUpdates,
                      value: _performance,
                      onChanged: (value) {
                        setState(() => _performance = value);
                        _set(_performanceKey, value);
                      },
                    ),
                    _toggleTile(
                      icon: Icons.campaign_outlined,
                      title: AppStrings.systemAnnouncements,
                      value: _announcements,
                      onChanged: (value) {
                        setState(() => _announcements = value);
                        _set(_announcementsKey, value);
                      },
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _toggleTile({
    required IconData icon,
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SettingsTile(
      icon: icon,
      title: title,
      showChevron: false,
      onTap: _master ? () => onChanged(!value) : null,
      trailing: Switch(
        value: value,
        onChanged: _master ? onChanged : null,
        activeThumbColor: AppColors.primary,
      ),
    );
  }
}
