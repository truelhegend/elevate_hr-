enum MessageType { text, image, file, audio }

class ChatMessage {
  final String id;
  final String senderId;
  final String senderName;
  final String senderAvatar;
  final String content;
  final DateTime timestamp;
  final bool isMe;
  final MessageType type;
  final String attachmentPath;
  final String attachmentName;
  final int attachmentSize;
  final String attachmentMime;

  /// Time-limited URL resolved by the repository for an attachment path.
  final String attachmentUrl;

  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    this.senderAvatar = '',
    required this.content,
    required this.timestamp,
    required this.isMe,
    this.type = MessageType.text,
    this.attachmentPath = '',
    this.attachmentName = '',
    this.attachmentSize = 0,
    this.attachmentMime = '',
    this.attachmentUrl = '',
  });

  /// Maps a `chat_messages` row that embeds `profiles` as a to-one relation.
  factory ChatMessage.fromJson(
    Map<String, dynamic> json, {
    required String currentUserId,
  }) {
    final profile = json['profiles'];
    final profileMap = profile is Map
        ? Map<String, dynamic>.from(profile)
        : const <String, dynamic>{};
    final senderId = json['sender_id'] as String? ?? '';
    final firstName = profileMap['first_name'] as String? ?? '';
    final lastName = profileMap['last_name'] as String? ?? '';
    final senderName = [
      firstName,
      lastName,
    ].where((part) => part.trim().isNotEmpty).join(' ');

    return ChatMessage(
      id: json['id'] as String,
      senderId: senderId,
      senderName: senderName.isEmpty
          ? (senderId == currentUserId ? 'You' : 'Teammate')
          : senderName,
      senderAvatar: profileMap['avatar_url'] as String? ?? '',
      content: json['content'] as String? ?? '',
      timestamp: DateTime.parse(json['created_at'] as String).toLocal(),
      isMe: senderId == currentUserId,
      type: _parseType(json['type']),
      attachmentPath: json['attachment_path'] as String? ?? '',
      attachmentName: json['attachment_name'] as String? ?? '',
      attachmentSize: (json['attachment_size'] as num?)?.toInt() ?? 0,
      attachmentMime: json['attachment_mime'] as String? ?? '',
    );
  }

  ChatMessage copyWith({String? attachmentUrl}) {
    return ChatMessage(
      id: id,
      senderId: senderId,
      senderName: senderName,
      senderAvatar: senderAvatar,
      content: content,
      timestamp: timestamp,
      isMe: isMe,
      type: type,
      attachmentPath: attachmentPath,
      attachmentName: attachmentName,
      attachmentSize: attachmentSize,
      attachmentMime: attachmentMime,
      attachmentUrl: attachmentUrl ?? this.attachmentUrl,
    );
  }

  /// Maps a database message type without relying on enum `.name`.
  static MessageType _parseType(dynamic value) {
    switch (value?.toString().toUpperCase()) {
      case 'IMAGE':
        return MessageType.image;
      case 'FILE':
        return MessageType.file;
      case 'AUDIO':
        return MessageType.audio;
      case 'TEXT':
      default:
        return MessageType.text;
    }
  }
}

/// A selectable person in the new-chat picker.
class ChatColleague {
  final String id;
  final String firstName;
  final String lastName;
  final String avatarUrl;
  final String department;
  final String position;
  final String role;

  const ChatColleague({
    required this.id,
    required this.firstName,
    required this.lastName,
    this.avatarUrl = '',
    this.department = '',
    this.position = '',
    this.role = '',
  });

  String get name {
    final parts = [
      firstName,
      lastName,
    ].where((part) => part.trim().isNotEmpty).join(' ');
    return parts.isEmpty ? 'Teammate' : parts;
  }

  String get subtitle {
    final parts = [
      position,
      department,
    ].where((part) => part.trim().isNotEmpty).join(' · ');
    return parts;
  }

  String get initials {
    final first = firstName.trim();
    final last = lastName.trim();
    if (first.isEmpty && last.isEmpty) return '?';
    final a = first.isEmpty ? '' : first.substring(0, 1);
    final b = last.isEmpty ? '' : last.substring(0, 1);
    return '$a$b'.toUpperCase();
  }

  factory ChatColleague.fromJson(Map<String, dynamic> json) {
    return ChatColleague(
      id: json['id'] as String,
      firstName: json['first_name'] as String? ?? '',
      lastName: json['last_name'] as String? ?? '',
      avatarUrl: json['avatar_url'] as String? ?? '',
      department: json['department'] as String? ?? '',
      position:
          json['job_title'] as String? ?? json['position'] as String? ?? '',
      role: json['role']?.toString() ?? '',
    );
  }
}

class ChatRoom {
  final String id;
  final String name;
  final String kind;
  final String lastMessage;
  final DateTime? lastMessageTime;
  final int unreadCount;
  final String avatarUrl;
  final bool isOnline;
  final String? otherUserId;

  const ChatRoom({
    required this.id,
    required this.name,
    this.kind = 'direct',
    required this.lastMessage,
    this.lastMessageTime,
    this.unreadCount = 0,
    this.avatarUrl = '',
    this.isOnline = false,
    this.otherUserId,
  });

  /// Maps a row from the `my_chat_rooms()` RPC.
  factory ChatRoom.fromJson(Map<String, dynamic> json) {
    final lastMessageAt = json['last_message_at'] as String?;

    return ChatRoom(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Conversation',
      kind: json['kind'] as String? ?? 'direct',
      lastMessage: json['last_message'] as String? ?? '',
      lastMessageTime: lastMessageAt == null
          ? null
          : DateTime.parse(lastMessageAt).toLocal(),
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      avatarUrl: json['avatar_url'] as String? ?? '',
      isOnline: json['is_online'] as bool? ?? false,
      otherUserId: json['other_user_id'] as String?,
    );
  }
}
