import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/notification.dart';

class NotificationRepository {
  final SupabaseClient client;

  NotificationRepository({required this.client});

  String get _uid {
    final id = client.auth.currentUser?.id;
    if (id == null) throw Exception('Not authenticated');
    return id;
  }

  Future<List<AppNotification>> getNotifications({bool unreadOnly = false}) async {
    var query = client.from('notifications').select('*').eq('user_id', _uid);
    if (unreadOnly) query = query.eq('is_read', false);

    final rows = await query.order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows)
        .map(AppNotification.fromJson)
        .toList(growable: false);
  }

  Future<int> getUnreadCount() async {
    final response = await client
        .from('notifications')
        .select('id')
        .eq('user_id', _uid)
        .eq('is_read', false)
        .count(CountOption.exact);

    return response.count;
  }

  Future<AppNotification> markAsRead(String id) async {
    final row = await client
        .from('notifications')
        .update({'is_read': true})
        .eq('id', id)
        .eq('user_id', _uid)
        .select('*')
        .single();

    return AppNotification.fromJson(row);
  }

  Future<void> markAllAsRead() async {
    await client
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', _uid)
        .eq('is_read', false);
  }

  /// Realtime feed for the bell and notifications screen. RLS is applied by
  /// Supabase Realtime, so only this user's rows are delivered.
  Stream<List<AppNotification>> watchNotifications() {
    return client
        .from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', _uid)
        .order('created_at', ascending: false)
        .map((rows) => rows.map(AppNotification.fromJson).toList(growable: false));
  }
}
