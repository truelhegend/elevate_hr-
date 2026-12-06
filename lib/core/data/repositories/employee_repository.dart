import 'package:supabase_flutter/supabase_flutter.dart' hide User;
import '../models/user.dart';

class EmployeeRepository {
  final SupabaseClient client;

  EmployeeRepository({required this.client});

  static const _directoryColumns =
      'id,first_name,last_name,avatar_url,department,position,role,performance_score';

  String get _uid {
    final id = client.auth.currentUser?.id;
    if (id == null) throw Exception('Not authenticated');
    return id;
  }

  Future<User> getProfile() async {
    final data = await client.rpc('my_profile');
    if (data is! Map) throw Exception('Failed to get profile');
    return User.fromJson(Map<String, dynamic>.from(data));
  }

  Future<User> getEmployee(String id) async {
    final data = await client
        .from('profiles')
        .select(_directoryColumns)
        .eq('id', id)
        .maybeSingle();
    if (data == null) throw Exception('Employee not found');
    return User.fromJson(data);
  }

  Future<List<User>> getEmployees({
    String? departmentId,
    String? role,
    String? search,
    int page = 1,
    int limit = 20,
  }) async {
    final safePage = page < 1 ? 1 : page;
    final safeLimit = limit.clamp(1, 100);
    final start = (safePage - 1) * safeLimit;

    var query = client.from('profiles').select(_directoryColumns);

    if (departmentId != null && departmentId.isNotEmpty) {
      query = query.eq('department', departmentId);
    }
    if (role != null && role.isNotEmpty) {
      query = query.eq('role', role.toUpperCase());
    }
    if (search != null && search.trim().isNotEmpty) {
      // Strip characters that would break the PostgREST or-filter grammar.
      final term = search.trim().replaceAll(RegExp(r'[,()]'), ' ');
      query = query.or(
        'first_name.ilike.%$term%,last_name.ilike.%$term%,employee_id.ilike.%$term%',
      );
    }

    final rows = await query
        .order('first_name')
        .order('last_name')
        .range(start, start + safeLimit - 1);

    return List<Map<String, dynamic>>.from(
      rows,
    ).map(User.fromJson).toList(growable: false);
  }

  Future<User> updateProfile(
    String id, {
    String? firstName,
    String? lastName,
    String? phone,
    String? position,
    String? departmentId,
    String? avatarUrl,
  }) async {
    final data = await client.rpc(
      'update_profile',
      params: {
        'p_user_id': id,
        'p_first_name': firstName,
        'p_last_name': lastName,
        'p_phone': phone,
        'p_position': position,
        'p_avatar_url': avatarUrl,
      },
    );

    if (data is! Map) throw Exception('Failed to update profile');
    return User.fromJson(Map<String, dynamic>.from(data));
  }

  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final email = client.auth.currentUser?.email;
    if (email == null) throw Exception('Not authenticated');

    // Supabase does not ask for the old password when updating a user, so
    // re-authenticate first to keep the old Express behaviour.
    await client.auth.signInWithPassword(
      email: email,
      password: currentPassword,
    );
    await client.auth.updateUser(UserAttributes(password: newPassword));
  }

  Future<List<User>> getTeamMembers() async {
    final profile = await getProfile();
    final rows = await client
        .from('profiles')
        .select(_directoryColumns)
        .eq('department', profile.department)
        .neq('id', _uid)
        .order('first_name');

    return List<Map<String, dynamic>>.from(
      rows,
    ).map(User.fromJson).toList(growable: false);
  }
}
