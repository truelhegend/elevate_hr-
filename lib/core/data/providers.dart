import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide LocalStorage;
import 'datasources/local_storage.dart';
import 'repositories/auth_repository.dart';
import 'repositories/employee_repository.dart';
import 'repositories/leave_repository.dart';
import 'repositories/attendance_repository.dart';
import 'repositories/performance_repository.dart';
import 'repositories/notification_repository.dart';
import 'repositories/analytics_repository.dart';
import 'repositories/chat_repository.dart';
import 'repositories/report_repository.dart';
import '../../services/biometric_service.dart';

final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

final localStorageProvider = Provider<LocalStorage>((ref) {
  throw UnimplementedError('Must be overridden in main()');
});

final biometricServiceProvider = Provider<BiometricService>((ref) {
  return BiometricService();
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    client: ref.watch(supabaseClientProvider),
    storage: ref.watch(localStorageProvider),
  );
});

final employeeRepositoryProvider = Provider<EmployeeRepository>((ref) {
  return EmployeeRepository(client: ref.watch(supabaseClientProvider));
});

final leaveRepositoryProvider = Provider<LeaveRepository>((ref) {
  return LeaveRepository(client: ref.watch(supabaseClientProvider));
});

final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  return AttendanceRepository(client: ref.watch(supabaseClientProvider));
});

final performanceRepositoryProvider = Provider<PerformanceRepository>((ref) {
  return PerformanceRepository(client: ref.watch(supabaseClientProvider));
});

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  return NotificationRepository(client: ref.watch(supabaseClientProvider));
});

final analyticsRepositoryProvider = Provider<AnalyticsRepository>((ref) {
  return AnalyticsRepository(client: ref.watch(supabaseClientProvider));
});

final chatRepositoryProvider = Provider<ChatService>((ref) {
  return ChatRepository(client: ref.watch(supabaseClientProvider));
});

final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  return ReportRepository(client: ref.watch(supabaseClientProvider));
});

final authStateProvider = StateNotifierProvider<AuthStateNotifier, AuthState>((
  ref,
) {
  return AuthStateNotifier(ref.watch(authRepositoryProvider));
});

class AuthState {
  final bool isLoading;
  final bool isAuthenticated;
  final String? error;

  const AuthState({
    this.isLoading = false,
    this.isAuthenticated = false,
    this.error,
  });

  AuthState copyWith({
    bool? isLoading,
    bool? isAuthenticated,
    String? error,
    bool clearError = false,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class AuthStateNotifier extends StateNotifier<AuthState> {
  final AuthRepository _authRepository;

  AuthStateNotifier(this._authRepository) : super(const AuthState());

  Future<bool> login(String email, String password) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _authRepository.login(email, password);
      state = state.copyWith(isLoading: false, isAuthenticated: true);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _message(e));
      return false;
    }
  }

  Future<bool> googleLogin(String idToken) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _authRepository.googleLogin(idToken);
      state = state.copyWith(isLoading: false, isAuthenticated: true);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _message(e));
      return false;
    }
  }

  Future<void> logout() async {
    await _authRepository.logout();
    state = state.copyWith(isAuthenticated: false, clearError: true);
  }

  Future<bool> checkAuthStatus() async {
    state = state.copyWith(isLoading: true);
    try {
      final isAuth = await _authRepository.checkAuthStatus();
      state = state.copyWith(isLoading: false, isAuthenticated: isAuth);
      return isAuth;
    } catch (e) {
      state = state.copyWith(isLoading: false, isAuthenticated: false);
      return false;
    }
  }

  Future<bool> biometricLogin() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await _authRepository.biometricLogin();
      state = state.copyWith(isLoading: false, isAuthenticated: true);
      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _message(e));
      return false;
    }
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }

  /// Supabase exceptions carry a user-facing message; the default toString()
  /// would show "AuthException(...)" instead.
  String _message(Object error) {
    if (error is AuthException) return error.message;
    if (error is PostgrestException) return error.message;
    return error.toString().replaceFirst('Exception: ', '');
  }
}
