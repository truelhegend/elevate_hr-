import '../l10n/app_localizations.dart';

/// UI string catalog.
///
/// Every getter resolves through the active locale, so switching language in
/// Settings updates the whole app. English is the source language and the
/// fallback when a translation is missing.
class AppStrings {
  AppStrings._();

  static String get appName => tr('Elevate HR');
  static String get appTagline => tr('AI-Powered Workforce Management');
  static String get version => 'v1.0.9';

  // Onboarding
  static String get onboarding1Title => tr('Manage leave effortlessly');
  static String get onboarding1Desc => tr(
    'Submit, track, and manage leave requests with intelligent automation and real-time status updates.',
  );
  static String get onboarding2Title => tr('Monitor workforce performance');
  static String get onboarding2Desc => tr(
    'Track employee performance with AI-driven insights, analytics, and comprehensive scorecards.',
  );
  static String get onboarding3Title => tr('Make smarter workforce decisions');
  static String get onboarding3Desc => tr(
    'Leverage predictive analytics and data-driven recommendations for optimal workforce planning.',
  );
  static String get getStarted => tr('Get Started');
  static String get skip => tr('Skip');
  static String get next => tr('Next');

  // Auth
  static String get loginTitle => tr('Welcome Back');
  static String get loginSubtitle => tr('Sign in to your account');
  static String get emailLabel => tr('Email or Employee ID');
  static String get passwordLabel => tr('Password');
  static String get rememberMe => tr('Remember Me');
  static String get forgotPassword => tr('Forgot Password?');
  static String get loginButton => tr('Sign In');
  static String get loginWithBiometrics => tr('Login with Biometrics');
  static String get orContinueWith => tr('Or continue with');
  static String get noAccount => tr("Don't have an account?");
  static String get contactAdmin => tr('Contact Admin');

  // Navigation
  static String get dashboard => tr('Dashboard');
  static String get performance => tr('Performance');
  static String get team => tr('Team');
  static String get chat => tr('Chat');
  static String get profile => tr('Profile');

  // Dashboard
  static String get goodMorning => tr('Good Morning');
  static String get goodAfternoon => tr('Good Afternoon');
  static String get goodEvening => tr('Good Evening');
  static String get performanceScore => tr('Performance Score');
  static String get attendance => tr('Attendance');
  static String get leaveBalance => tr('Leave Balance');
  static String get quickActions => tr('Quick Actions');
  static String get recentActivities => tr('Recent Activities');
  static String get requestLeave => tr('Request Leave');
  static String get markAttendance => tr('Mark Attendance');
  static String get reports => tr('Reports');
  static String get teamCalendar => tr('Team Calendar');
  static String get teamPerformance => tr('Team Performance');
  static String get pendingRequests => tr('Pending Requests');
  static String get departmentSummary => tr('Department Summary');
  static String get companyKPIs => tr('Company KPIs');
  static String get departmentRankings => tr('Department Rankings');
  static String get predictiveInsights => tr('Predictive Insights');
  static String get totalEmployees => tr('Total Employees');
  static String get attendanceRate => tr('Attendance Rate');
  static String get noDepartmentData => tr('No department data available');
  static String get unknown => tr('Unknown');
  static String get topPerformingDepartment => tr('Top Performing Department');
  static String get pendingActions => tr('Pending Actions');
  static String get absenteeismRate => tr('Absenteeism Rate');
  static String get score => tr('Score');
  static String get excellentPerformance =>
      tr('Excellent performance! Keep up the great work.');
  static String get goodPerformance => tr('Good performance. Keep improving!');
  static String get noLeaveBalances => tr('No leave balances found');
  static String get noRecentActivities => tr('No recent activities');
  static String get attendanceMarked => tr('Attendance marked');
  static String get clockIn => tr('Clock In');
  static String get clockOut => tr('Clock Out');
  static String get markRemote => tr('Mark Remote');
  static String get attendanceActionHint =>
      tr('Choose how you want to record your attendance for today.');
  static String get comingSoon => tr('This feature is coming soon.');
  static String get roomForImprovement =>
      tr("Room for improvement. Let's work on this.");
  static String get employeesCount => tr('{count} employees');
  static String get chiefExecutiveOfficer => tr('Chief Executive Officer');
  static String get topDepartmentInsight =>
      tr('{department} leads with an average score of {score}%.');
  static String get pendingActionsInsight =>
      tr('There are {count} pending approvals requiring attention.');
  static String get absenteeismInsight =>
      tr('Current 30-day absenteeism rate is {rate}%.');
  static String get avgScore => tr('Avg Score');
  static String get attendanceHistory => tr('Attendance History');
  static String get attendanceHistorySubtitle =>
      tr('Daily records by department');
  static String get selectDateRange => tr('Select date range');
  static String get allDepartments => tr('All departments');
  static String get noAttendanceRecords =>
      tr('No attendance records for this period');
  static String get loadingAttendance => tr('Loading attendance...');
  static String get teamSize => tr('Team Size');
  static String get onTrack => tr('On Track');
  static String get noPendingRequests => tr('No pending requests');
  static String get viewAll => tr('View All');
  static String get departments => tr('Departments');
  static String get pendingApprovals => tr('Pending Approvals');

  // Leave
  static String get requestLeaveTitle => tr('Request Leave');
  static String get leaveType => tr('Leave Type');
  static String get selectLeaveType => tr('Select leave type');
  static String get startDate => tr('Start Date');
  static String get endDate => tr('End Date');
  static String get reason => tr('Reason');
  static String get reasonHint => tr('Briefly describe the reason for leave');
  static String get attachDocument => tr('Attach Supporting Document');
  static String get submitRequest => tr('Submit Request');
  static String get annualLeave => tr('Annual Leave');
  static String get sickLeave => tr('Sick Leave');
  static String get emergencyLeave => tr('Emergency Leave');
  static String get personalLeave => tr('Personal Leave');
  static String get maternityLeave => tr('Maternity Leave');
  static String get unpaidLeave => tr('Unpaid Leave');
  static String get annual => tr('Annual');
  static String get sick => tr('Sick');
  static String get emergency => tr('Emergency');
  static String get personal => tr('Personal');
  static String get maternity => tr('Maternity');
  static String get unpaid => tr('Unpaid');
  static String get selectDate => tr('Select date');
  static String get tapToUploadFile => tr('Tap to upload file');
  static String get tapToChangeFile => tr('Tap to change file');
  static String get jpgPngMax => tr('JPG or PNG (Max 5MB)');
  static String get pleaseSelectDates =>
      tr('Please select start and end dates');
  static String get pleaseSelectLeaveType => tr('Please select a leave type');
  static String get pleaseProvideReason => tr('Please provide a reason');
  static String get leaveSubmitted =>
      tr('Leave request submitted successfully!');
  static String get leaveSubmitFailed =>
      tr('Failed to submit leave request. Please try again.');
  static String get onlyJpgPng => tr('Only JPG, and PNG files are allowed');

  // Approval
  static String get approvalTitle => tr('Leave Approvals');
  static String get pending => tr('Pending');
  static String get approved => tr('Approved');
  static String get rejected => tr('Rejected');
  static String get approve => tr('Approve');
  static String get reject => tr('Reject');
  static String get addComment => tr('Add Comment');

  // Performance
  static String get performanceTitle => tr('Performance');
  static String get weekly => tr('Weekly');
  static String get monthly => tr('Monthly');
  static String get yearly => tr('Yearly');
  static String get noPerformanceData => tr('No performance data available');
  static String get outOf100 => tr('out of 100');
  static String get currentPeriod => tr('Current Period');
  static String get noTrendData => tr('No trend data available');
  static String get scoreBreakdown => tr('Score Breakdown');

  // Performance categories (rendered from dynamic score keys)
  static String get punctuality => tr('Punctuality');
  static String get productivity => tr('Productivity');
  static String get compliance => tr('Compliance');

  // Team
  static String get teamAvailability => tr('Team Availability');
  static String get present => tr('Present');
  static String get absent => tr('Absent');
  static String get onLeaveLabel => tr('On Leave');
  static String get workingRemote => tr('Remote');
  static String get late => tr('Late');
  static String get all => tr('All');
  static String get noTeamMembers => tr('No team members found');
  static String get teamAvailabilityNotice => tr(
    'Your team’s daily attendance is managed by your manager or HR. Check with them for the latest availability, or use the Dashboard to mark your own attendance and request leave.',
  );

  // Notifications
  static String get notifications => tr('Notifications');
  static String get markAllRead => tr('Mark all read');
  static String get noNotifications => tr('No notifications');
  static String get allCaughtUp => tr("You're all caught up!");

  // Chat
  static String get chatTitle => tr('Messages');
  static String get typeMessage => tr('Type a message...');
  static String get searchConversations => tr('Search conversations...');
  static String get noConversationsYet => tr('No conversations yet.');
  static String get noMessagesYet => tr('No messages yet');
  static String get yesterday => tr('Yesterday');
  static String get unknownError => tr('Unknown error');
  static String get couldNotLoadMessages => tr('Could not load messages');
  static String get messageNotSent => tr('Message not sent');

  // Chat attachments
  static String get addAttachment => tr('Add attachment');
  static String get photo => tr('Photo');
  static String get camera => tr('Camera');
  static String get document => tr('Document');
  static String get uploadingAttachment => tr('Uploading...');
  static String get attachmentTooLarge =>
      tr('That file is too large (max 20 MB).');
  static String get attachmentNotSent => tr('Attachment not sent');
  static String get couldNotOpenAttachment => tr('Could not open attachment');
  static String get couldNotPickAttachment => tr('Could not open the picker');

  // Chat compose
  static String get newChat => tr('New chat');
  static String get choosePeople =>
      tr('Choose people to start a conversation.');
  static String get searchPeople => tr('Search people...');
  static String get groupName => tr('Group name');
  static String get groupNameHint => tr('e.g. Project Alpha');
  static String get enterGroupName => tr('Enter a group name');
  static String get selectAtLeastOnePerson => tr('Select at least one person');
  static String get createChat => tr('Create chat');
  static String get creatingChat => tr('Creating chat...');
  static String get noColleaguesFound => tr('No colleagues found');
  static String get couldNotCreateChat => tr('Could not create conversation');
  static String get announcementReadOnly =>
      tr('Announcements are posted by company leadership.');
  static String selectedCount(int count) =>
      tr('{count} selected').replaceAll('{count}', '$count');

  // Profile / settings
  static String get settings => tr('Settings');
  static String get logout => tr('Logout');
  static String get darkMode => tr('Dark Mode');
  static String get language => tr('Language');
  static String get helpSupport => tr('Help & Support');
  static String get about => tr('About');
  static String get editProfile => tr('Edit Profile');
  static String get notificationSettings => tr('Notification Settings');
  static String get privacySecurity => tr('Privacy & Security');
  static String get preferences => tr('Preferences');
  static String get department => tr('Department');
  static String get employeeId => tr('Employee ID');
  static String get failedLoadProfile => tr('Failed to load profile');
  static String get logoutConfirm => tr('Are you sure you want to logout?');

  // Edit profile
  static String get firstName => tr('First Name');
  static String get lastName => tr('Last Name');
  static String get phone => tr('Phone');
  static String get position => tr('Position');
  static String get email => tr('Email');
  static String get emailReadOnly => tr('Email cannot be changed here');
  static String get saveChanges => tr('Save Changes');
  static String get profileUpdated => tr('Profile updated successfully');
  static String get updateFailed => tr('Could not update profile');
  static String get firstNameRequired => tr('Enter your first name');
  static String get lastNameRequired => tr('Enter your last name');
  static String get phoneInvalid => tr('Enter a valid phone number');

  // Notification settings
  static String get pushNotifications => tr('Push notifications');
  static String get leaveUpdates => tr('Leave request updates');
  static String get attendanceReminders => tr('Attendance reminders');
  static String get chatMessages => tr('Chat messages');
  static String get performanceUpdates => tr('Performance updates');
  static String get notificationSettingsHint =>
      tr('Choose which updates you want to receive on this device.');

  // Privacy & security
  static String get changePassword => tr('Change Password');
  static String get currentPassword => tr('Current password');
  static String get newPassword => tr('New password');
  static String get confirmPassword => tr('Confirm new password');
  static String get updatePassword => tr('Update Password');
  static String get passwordUpdated => tr('Password updated successfully');
  static String get passwordMismatch => tr('Passwords do not match');
  static String get passwordTooShort =>
      tr('Password must be at least 8 characters');
  static String get biometricLogin => tr('Biometric login');
  static String get biometricLoginHint =>
      tr('Use your fingerprint or face to unlock Elevate HR.');
  static String get privacyInfo => tr(
    'Your profile and work data are protected by row-level security. Only you, your manager and HR can access the records they are authorised to see.',
  );

  // Language
  static String get selectLanguage => tr('Select Language');
  static String get languageHint => tr(
    'Choose the language used across the app. Arabic switches the layout to right-to-left.',
  );

  // Help & support
  static String get helpIntro => tr(
    'Need a hand? Reach the Elevate HR team or browse the quick answers below.',
  );
  static String get contactSupport => tr('Contact support');
  static String get emailSupport => tr('Email support');
  static String get callSupport => tr('Call support');
  static String get faqs => tr('Frequently asked questions');
  static String get faqLeave => tr('How do I request leave?');
  static String get faqLeaveAnswer => tr(
    'Open the Dashboard, tap Request Leave, choose the type and dates, then submit. Your manager or HR will be notified.',
  );
  static String get faqAttendance => tr('How do I mark attendance?');
  static String get faqAttendanceAnswer => tr(
    'Tap Mark Attendance on the Dashboard when you start or finish work. Remote days use the same action.',
  );
  static String get faqChat => tr('Who can I message?');
  static String get faqChatAnswer => tr(
    'Open the Chat tab to see your direct conversations and team channels. Messages are delivered in real time.',
  );
  static String get reportBug => tr('Report a bug');
  static String get contactEmail => tr('support@elevatehr.com');
  static String get contactPhone => tr('+1 555 010 2030');

  // About
  static String get appDescription => tr(
    'Elevate HR is an AI-powered leave and workforce performance management app for modern teams.',
  );
  static String get openSourceLicenses => tr('Open-source licenses');
  static String get privacyPolicy => tr('Privacy policy');
  static String get developedBy => tr('Built with Flutter and Supabase');

  // General
  static String get loading => tr('Loading...');
  static String get error => tr('Something went wrong');
  static String get retry => tr('Retry');
  static String get cancel => tr('Cancel');
  static String get save => tr('Save');
  static String get delete => tr('Delete');
  static String get confirm => tr('Confirm');
  static String get close => tr('Close');
  static String get noData => tr('No data available');
  static String get days => tr('days');
  static String get offlineMessage => tr('You are offline');
  static String get search => tr('Search');

  // Settings navigation
  static String get settingsOverview =>
      tr('Manage your account and app preferences');
  static String get editProfileSubtitle =>
      tr('Update your personal information');
  static String get notificationSettingsSubtitle =>
      tr('Choose what you are notified about');
  static String get privacySecuritySubtitle =>
      tr('Password and biometric sign-in');
  static String get languageSubtitle => tr('Select your preferred language');
  static String get helpSupportSubtitle => tr('Get help and contact support');
  static String get aboutSubtitle => tr('App version and legal information');
  static String get preferencesSubtitle => tr('Appearance and language');
  static String get accountSection => tr('Account');
  static String get appSection => tr('Application');

  // Broad labels
  static String get employees => tr('employees');
  static String get status => tr('Status');
  static String get sayHelloTo => tr('Say hello to');
  static String get noConversationMatch => tr('No conversations match');
  static String get allNotifications => tr('All notifications');
  static String get systemAnnouncements => tr('System announcements');
  static String get enableNotifications => tr('Enable notifications');
  static String get notificationsHint =>
      tr('Select the updates you want to receive on this device.');
  static String get notificationsSaved => tr('Notification preferences saved');
  static String get notificationsUnavailable =>
      tr('Notifications are disabled for this app in system settings.');
  static String get openSystemSettings => tr('Open system settings');
  static String get savePreferences => tr('Save preferences');
  static String get deviceOnlyNote =>
      tr('These preferences apply to this device only.');

  // Profile editing
  static String get editProfileTitle => tr('Edit Profile');
  static String get personalInformation => tr('Personal information');
  static String get contactInformation => tr('Contact information');
  static String get workInformation => tr('Work information');
  static String get changePhoto => tr('Change photo');
  static String get firstNameHint => tr('Enter your first name');
  static String get lastNameHint => tr('Enter your last name');
  static String get phoneHint => tr('e.g. +1 555 010 2030');
  static String get positionHint => tr('Enter your job title');
  static String get emailReadOnlyHint =>
      tr('Contact HR to change your email address');
  static String get profileSaved => tr('Profile updated successfully');
  static String get profileSaveFailed => tr('Could not update profile');
  static String get pleaseWait => tr('Please wait...');
  static String get requiredField => tr('This field is required');
  static String get phoneTooShort => tr('Phone number is too short');

  // Privacy and security
  static String get privacySecurityTitle => tr('Privacy & Security');
  static String get securitySection => tr('Security');
  static String get changePasswordHint =>
      tr('Use a strong password you do not use elsewhere.');
  static String get currentPasswordRequired =>
      tr('Enter your current password');
  static String get newPasswordRequired => tr('Enter a new password');
  static String get confirmPasswordRequired => tr('Confirm your new password');
  static String get passwordMinLength => tr('Use at least 8 characters');
  static String get passwordChanged => tr('Password updated successfully');
  static String get passwordChangeFailed => tr('Could not update password');
  static String get currentPasswordWrong =>
      tr('Your current password is incorrect');
  static String get biometricsSection => tr('Biometric sign-in');
  static String get biometricsUnavailable =>
      tr('Biometric authentication is not available on this device.');
  static String get biometricsEnabled => tr('Biometric sign-in enabled');
  static String get biometricsDisabled => tr('Biometric sign-in disabled');
  static String get biometricsHint => tr(
    'Unlock the app with your fingerprint or face instead of typing your password.',
  );
  static String get privacySection => tr('Data protection');
  static String get privacyPolicyTitle => tr('Privacy policy');
  static String get privacyPolicyBody => tr(
    'Elevate HR stores your profile, attendance, leave and performance data in a secure Supabase project. Row-level security limits every record to you, your manager and HR. We never sell your data or share it with third parties.',
  );
  static String get signOutEverywhere => tr('Sign out of this device');
  static String get signOutEverywhereHint =>
      tr('You will need to sign in again to use the app.');

  // Language
  static String get languageTitle => tr('Language');
  static String get languageDescription => tr(
    'Choose the language used across Elevate HR. The change applies immediately and is remembered on this device.',
  );
  static String get searchLanguages => tr('Search languages');
  static String get languageChanged => tr('Language changed');
  static String get currentLanguage => tr('Current language');
  static String get suggestedLanguages => tr('Suggested');
  static String get allLanguages => tr('All languages');

  // Help & support
  static String get helpSupportTitle => tr('Help & Support');
  static String get helpHeroTitle => tr('How can we help?');
  static String get helpHeroBody =>
      tr('Browse quick answers or reach the Elevate HR team directly.');
  static String get contactSection => tr('Contact us');
  static String get supportEmail => tr('Email support');
  static String get supportPhone => tr('Call support');
  static String get supportHours => tr('Monday to Friday, 9:00–17:00');
  static String get faqSection => tr('Frequently asked questions');
  static String get faqLeaveQuestion => tr('How do I request leave?');
  static String get faqAttendanceQuestion => tr('How do I mark attendance?');
  static String get faqChatQuestion => tr('Who can I message?');
  static String get faqProfileQuestion => tr('How do I update my profile?');
  static String get faqProfileAnswer => tr(
    'Open Profile, then Edit Profile. You can change your name, phone number and job title. Contact HR to change your email address.',
  );
  static String get faqLanguageQuestion => tr('Can I change the app language?');
  static String get faqLanguageAnswer => tr(
    'Yes. Open Profile, then Language and pick one of the supported languages. The app switches instantly and remembers your choice.',
  );
  static String get reportBugHint =>
      tr('Tell us what went wrong and we will look into it.');
  static String get emailClientError => tr('Could not open your email app');
  static String get phoneAppError => tr('Could not open your phone app');

  // About
  static String get aboutTitle => tr('About');
  static String get aboutDescription => tr(
    'Elevate HR is an AI-powered leave and workforce performance app for modern teams. It brings attendance, leave, performance and team communication into one place.',
  );
  static String get appVersion => tr('App version');
  static String get legalSection => tr('Legal');
  static String get termsOfService => tr('Terms of service');
  static String get termsBody => tr(
    'Elevate HR is provided for authorised workplace use. You are responsible for keeping your login credentials private and for using the app in line with your organisation’s policies.',
  );
  static String get openSourceSection => tr('Open source');
  static String get openSourceHint =>
      tr('View the licences of the packages that power this app.');
  static String get viewLicenses => tr('View open-source licences');
  static String get madeWith => tr('Built with Flutter and Supabase');
  static String get copyright => tr('© 2026 Elevate HR. All rights reserved.');
  static String get companyWebsite => tr('elevatehr.com');
  static String get visitWebsite => tr('Visit website');

  // Common extras
  static String get done => tr('Done');
  static String get update => tr('Update');
  static String get copied => tr('Copied to clipboard');
  static String get optional => tr('Optional');
  static String get errorOccurred => tr('Something went wrong');
  static String get tryAgain => tr('Try again');
  static String get settingsSaved => tr('Settings saved');
  static String get grade => tr('Grade');
  static String get timeIn => tr('In');
  static String get timeOut => tr('Out');
  static String get trend => tr('Trend');
  static String get noDataShort => tr('No data');
  static String get loginFailed => tr('Login failed');
  static String get biometricLoginFailed => tr('Biometric login failed');
  static String get googleLoginFailed => tr('Google login failed');
  static String get enterEmailOrEmployeeId =>
      tr('Enter your email or employee ID');
  static String get enterPassword => tr('Enter your password');
  static String get enterEmailFirst => tr('Enter your email address first');
  static String get passwordResetSent => tr('Password reset email sent');
  static String get resetEmailFailed => tr('Could not send reset email');
  static String get emailIsRequired => tr('Email is required');
  static String get invalidEmail => tr('Please enter a valid email address');
  static String get passwordIsRequired => tr('Password is required');
  static String get passwordNeedsUppercase =>
      tr('Password must contain at least one uppercase letter');
  static String get passwordNeedsNumber =>
      tr('Password must contain at least one number');
  static String get phoneIsRequired => tr('Phone number is required');
  static String get invalidPhone => tr('Please enter a valid phone number');
  static String get thisFieldIsRequired => tr('This field is required');
  static String get thisField => tr('This field');
  static String get isRequired => tr('is required');
  static String get mustBeAtLeast => tr('must be at least');
  static String get mustNotExceed => tr('must not exceed');
  static String get characters => tr('characters');

  // Reports
  static String get reportsInbox => tr('Inbox');
  static String get reportsSubtitle => tr('Inbox, sent reports and requests');
  static String get reportsSent => tr('Sent');
  static String get reportRequests => tr('Requests');
  static String get composeReport => tr('New Report');
  static String get report => tr('Report');
  static String get reportDetails => tr('Report details');
  static String get reportType => tr('Report type');
  static String get reportTitle => tr('Report title');
  static String get reportTitleHint =>
      tr('e.g. Marketing attendance, November');
  static String get period => tr('Period');
  static String get notes => tr('Notes');
  static String get notesHint => tr('Add context for the recipient');
  static String get from => tr('From');
  static String get to => tr('To');
  static String get sentBy => tr('Sent by');
  static String get sent => tr('Sent');
  static String get read => tr('Read');
  static String get unread => tr('Unread');
  static String get allTime => tr('All time');
  static String get reportSummary => tr('Summary');
  static String get reportData => tr('Data');
  static String get noReportData => tr('No report data');
  static String get noReports => tr('No reports yet');
  static String get noReportsHint =>
      tr('Reports sent to you will appear here.');
  static String get noSentReports => tr('No reports sent');
  static String get noSentReportsHint =>
      tr('Reports you send will appear here.');
  static String get noReportRequests => tr('No report requests');
  static String get noReportRequestsHint =>
      tr('Requests for reports will appear here.');
  static String get exportPdf => tr('PDF');
  static String get exportCsv => tr('CSV');
  static String get shareReport => tr('Share report');
  static String get exporting => tr('Preparing file...');
  static String get exportFailed => tr('Could not export the report');
  static String get reportSent => tr('Report sent');
  static String get reportSendFailed => tr('Could not send the report');
  static String get reportRequestSent => tr('Report requested');
  static String get reportRequestFailed => tr('Could not send the request');
  static String get requestFrom => tr('Request from');
  static String get selectRecipient => tr('Select recipient');
  static String get noRecipients => tr('No report recipients available');
  static String get recipientsHint => tr('Reports follow the management chain');
  static String get requestAReport => tr('Request a report');
  static String get requestReportTitle => tr('What do you need?');
  static String get requestReportHint =>
      tr('e.g. Monthly HR headcount breakdown');
  static String get sendRequest => tr('Send request');
  static String get fulfil => tr('Fulfil');
  static String get fulfilRequest => tr('Attach a sent report');
  static String get decline => tr('Decline');
  static String get cancelRequest => tr('Cancel request');
  static String get fulfilled => tr('Fulfilled');
  static String get declined => tr('Declined');
  static String get cancelled => tr('Cancelled');
  static String get markAsRead => tr('Mark as read');
  static String get reportMarkedRead => tr('Marked as read');
  static String get attachment => tr('Attachment');
  static String get reportRequestUpdated => tr('Request updated');
  static String get reportRequestFulfilled => tr('Request fulfilled');
  static String get generatedOn => tr('Generated on');
  static String get selectReportType => tr('Select report type');
  static String get titleIsRequired => tr('Enter a title');
  static String get recipientIsRequired => tr('Choose a recipient');
  static String get attendanceReport => tr('Attendance Report');
  static String get performanceReport => tr('Performance Report');
  static String get leaveReport => tr('Leave Report');
  static String get headcountReport => tr('Headcount Report');
  static String get customReport => tr('Custom Report');
  static String get totalRecords => tr('Total records');
  static String get averageScore => tr('Average score');
  static String get reportNoSummary => tr('This report has no summary data.');
  static String get reportRoleCeo => tr('CEO');
  static String get reportRoleSeniorManager => tr('Senior Manager');
  static String get reportRoleDepartmentManager => tr('Department Manager');
  static String get reportRoleHr => tr('HR');
  static String get reportRoleEmployee => tr('Employee');
  static String get reportPeriodHint =>
      tr('Leave empty to include all available data');
  static String get reportSummaryAuto =>
      tr('The summary is generated from live data when you send.');
  static String get employeeName => tr('Name');
  static String get roleLabel => tr('Role');
  static String get daysCount => tr('Days');
  static String get date => tr('Date');
  static String get sendReport => tr('Send report');
  static String get reportReceived => tr('Received');
  static String get fulfilNoReports =>
      tr('Send the requested report first, then attach it here.');
  static String get selectReportToAttach => tr('Select a report to attach');
  static String get reportRowsLimited => tr('Showing the first 100 rows');
  static String get reportOpenAttachment => tr('Open attachment');
  static String get reportLoadingAttachment => tr('Preparing attachment...');
}
