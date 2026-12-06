import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/chat.dart';

/// Chat operations used by the UI. Keeping this separate from the Supabase
/// implementation makes the screen testable without a network client.
abstract class ChatService {
  Future<List<ChatRoom>> getRooms();

  /// People the current user can start a conversation with.
  Future<List<ChatColleague>> getColleagues();

  /// Creates a direct room when one member is selected, otherwise a named
  /// group. Returns the room id (an existing direct room is reused).
  Future<String> createRoom({required List<String> memberIds, String? name});

  Future<List<ChatMessage>> getMessages(String roomId);

  Future<ChatMessage> sendMessage({
    required String roomId,
    required String content,
  });

  /// Uploads [bytes] to private Storage and posts the matching message.
  Future<ChatMessage> sendAttachment({
    required String roomId,
    required String fileName,
    required List<int> bytes,
    required MessageType type,
    String? mimeType,
  });

  Future<void> markRead(String roomId);

  RealtimeChannel? subscribeToRoom({
    required String roomId,
    required void Function(ChatMessage message) onMessage,
  });

  Future<void> unsubscribe(RealtimeChannel channel);
}

/// Chat persistence backed by Supabase.
///
/// RLS decides which rooms and messages a user can read, and
/// `my_chat_rooms()` resolves direct-room names and unread counts server-side.
class ChatRepository implements ChatService {
  static const _attachmentBucket = 'chat-attachments';
  static const _messageColumns =
      'id, room_id, sender_id, content, type, created_at, '
      'attachment_path, attachment_name, attachment_size, attachment_mime, '
      'profiles(first_name, last_name, avatar_url)';

  final SupabaseClient client;

  ChatRepository({required this.client});

  String get _uid {
    final id = client.auth.currentUser?.id;
    if (id == null) throw Exception('Not authenticated');
    return id;
  }

  @override
  Future<List<ChatRoom>> getRooms() async {
    final response = await client.rpc('my_chat_rooms');
    final rows = response is List ? response : const [];

    return rows
        .map((row) => ChatRoom.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList(growable: false);
  }

  @override
  Future<List<ChatColleague>> getColleagues() async {
    final response = await client.rpc('chat_colleagues');
    final rows = response is List ? response : const [];

    return rows
        .map(
          (row) =>
              ChatColleague.fromJson(Map<String, dynamic>.from(row as Map)),
        )
        .toList(growable: false);
  }

  @override
  Future<String> createRoom({
    required List<String> memberIds,
    String? name,
  }) async {
    final trimmedName = name?.trim();
    final response = await client.rpc(
      'create_chat_room',
      params: {
        'p_member_ids': memberIds,
        'p_name': (trimmedName == null || trimmedName.isEmpty)
            ? null
            : trimmedName,
      },
    );

    if (response is String && response.isNotEmpty) return response;
    throw Exception('Could not create conversation');
  }

  @override
  Future<List<ChatMessage>> getMessages(String roomId) async {
    final uid = _uid;
    final rows = await client
        .from('chat_messages')
        .select(_messageColumns)
        .eq('room_id', roomId)
        .order('created_at', ascending: true);

    final messages = List<Map<String, dynamic>>.from(rows)
        .map((row) => ChatMessage.fromJson(row, currentUserId: uid))
        .toList(growable: false);

    return Future.wait(messages.map(_withAttachmentUrl));
  }

  @override
  Future<ChatMessage> sendMessage({
    required String roomId,
    required String content,
  }) async {
    final uid = _uid;
    final row = await client
        .from('chat_messages')
        .insert({
          'room_id': roomId,
          'sender_id': uid,
          'content': content,
          'type': 'text',
        })
        .select(_messageColumns)
        .single();

    return ChatMessage.fromJson(
      Map<String, dynamic>.from(row),
      currentUserId: uid,
    );
  }

  @override
  Future<ChatMessage> sendAttachment({
    required String roomId,
    required String fileName,
    required List<int> bytes,
    required MessageType type,
    String? mimeType,
  }) async {
    final uid = _uid;
    final safeName = _safeFileName(fileName);
    final objectPath =
        '$roomId/${DateTime.now().microsecondsSinceEpoch}-$safeName';

    await client.storage.from(_attachmentBucket).uploadBinary(
      objectPath,
      Uint8List.fromList(bytes),
      fileOptions: FileOptions(
        contentType: mimeType ?? 'application/octet-stream',
        upsert: false,
      ),
    );

    final row = await client
        .from('chat_messages')
        .insert({
          'room_id': roomId,
          'sender_id': uid,
          'content': fileName,
          'type': type == MessageType.image ? 'image' : 'file',
          'attachment_path': objectPath,
          'attachment_name': fileName,
          'attachment_size': bytes.length,
          'attachment_mime': mimeType,
        })
        .select(_messageColumns)
        .single();

    return _withAttachmentUrl(
      ChatMessage.fromJson(
        Map<String, dynamic>.from(row),
        currentUserId: uid,
      ),
    );
  }

  Future<ChatMessage> _withAttachmentUrl(ChatMessage message) async {
    if (message.attachmentPath.isEmpty) return message;
    try {
      final url = await client.storage
          .from(_attachmentBucket)
          .createSignedUrl(message.attachmentPath, 86400);
      return message.copyWith(attachmentUrl: url);
    } catch (_) {
      // The message still renders with its file name if signing fails.
      return message;
    }
  }

  static String _safeFileName(String name) {
    final base = name.split(RegExp(r'[/\\]')).last.trim();
    final cleaned = base.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return cleaned.isEmpty ? 'attachment' : cleaned;
  }

  @override
  Future<void> markRead(String roomId) async {
    await client
        .from('chat_room_members')
        .update({'last_read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('room_id', roomId)
        .eq('user_id', _uid);
  }

  /// Subscribes to new messages in one room. Returns the channel so the caller
  /// can remove it when the conversation closes.
  @override
  RealtimeChannel? subscribeToRoom({
    required String roomId,
    required void Function(ChatMessage message) onMessage,
  }) {
    final channel = client.channel('chat:room:$roomId');

    channel.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'chat_messages',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'room_id',
        value: roomId,
      ),
      callback: (payload) async {
        final id = payload.newRecord['id'] as String?;
        if (id == null) return;

        final message = await _getMessage(id);
        if (message != null) onMessage(message);
      },
    );

    channel.subscribe();
    return channel;
  }

  @override
  Future<void> unsubscribe(RealtimeChannel channel) async {
    await client.removeChannel(channel);
  }

  Future<ChatMessage?> _getMessage(String id) async {
    final uid = _uid;
    final row = await client
        .from('chat_messages')
        .select(_messageColumns)
        .eq('id', id)
        .maybeSingle();

    if (row == null) return null;
    return _withAttachmentUrl(
      ChatMessage.fromJson(
        Map<String, dynamic>.from(row),
        currentUserId: uid,
      ),
    );
  }
}
