import 'package:supabase_flutter/supabase_flutter.dart' hide LocalStorage, User;
import '../datasources/local_storage.dart';
import '../models/user.dart';

/// Authentication against Supabase Auth.
///
/// Biometric login no longer talks to a custom endpoint: the biometric prompt
/// unlocks the refresh session Supabase already persisted on this device. If
/// that session has expired the user signs in with their password again.
class AuthRepository {
  final SupabaseClient client;
  final LocalStorage storage;

  AuthRepository({required this.client, required this.storage});

  User? _currentUser;
  bool _isAuthenticated = false;

  User? get currentUser => _currentUser;
  bool get isAuthenticated => _isAuthenticated;

  /// True when this device has both a saved profile and a Supabase session.
  bool get hasSavedSession {
    final hasUser = _currentUser != null || storage.currentUser != null;
    return hasUser && client.auth.currentSession != null;
  }

  Future<User> login(String email, String password) async {
    final response = await client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );

    if (response.user == null) throw Exception('Login failed');
    return _loadProfile();
  }

  Future<void> logout() async {
    try {
      await client.auth.signOut();
    } catch (_) {
      // A locally expired session is still worth clearing.
    }
    await storage.clearUser();
    _currentUser = null;
    _isAuthenticated = false;
  }

  /// Called after the OS biometric prompt succeeds.
  Future<User> biometricLogin() async {
    if (client.auth.currentSession == null) {
      throw Exception('Your session has expired. Sign in with your password.');
    }
    return _loadProfile();
  }

  Future<bool> checkAuthStatus() async {
    if (client.auth.currentSession == null) {
      _isAuthenticated = false;
      return false;
    }

    try {
      // A slow or blocked network must never leave the splash screen spinning.
      await _loadProfile().timeout(const Duration(seconds: 5));
      return true;
    } catch (_) {
      // The refresh session is still on this device, so open the app with the
      // cached profile instead of forcing a login when the backend is slow.
      final cachedUser = storage.currentUser;
      if (cachedUser != null) {
        _currentUser = cachedUser;
        _isAuthenticated = true;
        return true;
      }

      _isAuthenticated = false;
      return false;
    }
  }

  Future<void> forgotPassword(String email) async {
    await client.auth.resetPasswordForEmail(email.trim());
  }

  /// Re-reads the signed-in profile after an edit so cached UI stays in sync.
  Future<User> refreshProfile() => _loadProfile();

  Future<User> googleLogin(String idToken) async {
    final response = await client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
    );

    if (response.user == null) throw Exception('Google login failed');
    return _loadProfile();
  }

  /// Reads the full profile (including email, phone and leave balances) from
  /// the my_profile() RPC, which is the only place those columns are exposed.
  Future<User> _loadProfile() async {
    final data = await client.rpc('my_profile');
    if (data is! Map) throw Exception('Profile not found');

    final user = User.fromJson(Map<String, dynamic>.from(data));
    await storage.saveUser(user);
    _currentUser = user;
    _isAuthenticated = true;
    return user;
  }
}
