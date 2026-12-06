import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show RealtimeChannel;

import 'package:elevate_hr/core/data/models/chat.dart';
import 'package:elevate_hr/core/data/providers.dart';
import 'package:elevate_hr/core/data/repositories/chat_repository.dart';
import 'package:elevate_hr/features/chat/presentation/chat_screen.dart';

class _FakeChatService implements ChatService {
  final rooms = <ChatRoom>[];
  final messages = <String, List<ChatMessage>>{};
  String? sentTo;
  String? sentContent;
  String? sentAttachmentName;
  MessageType? sentAttachmentType;
  List<int>? sentAttachmentBytes;
  List<String>? createdMembers;
  String? createdName;

  _FakeChatService() {
    rooms.add(
      ChatRoom(
        id: 'r1',
        name: 'Michael Brown',
        lastMessage: 'Hi Sarah, how is the project going?',
        lastMessageTime: DateTime.now(),
      ),
    );
    messages['r1'] = [
      ChatMessage(
        id: 'm1',
        senderId: 'u2',
        senderName: 'Michael Brown',
        content: 'Hi Sarah, how is the project going?',
        timestamp: DateTime.now().subtract(const Duration(minutes: 5)),
        isMe: false,
      ),
    ];
  }

  @override
  Future<List<ChatRoom>> getRooms() async => List.of(rooms);

  @override
  Future<List<ChatColleague>> getColleagues() async => const [
    ChatColleague(
      id: 'u2',
      firstName: 'Michael',
      lastName: 'Brown',
      department: 'Executive',
      position: 'CEO',
    ),
    ChatColleague(
      id: 'u3',
      firstName: 'Sarah',
      lastName: 'Johnson',
      department: 'Human Resources',
      position: 'HR Manager',
    ),
  ];

  @override
  Future<String> createRoom({
    required List<String> memberIds,
    String? name,
  }) async {
    createdMembers = List.of(memberIds);
    createdName = name;

    final id = 'r${rooms.length + 1}';
    final directName = memberIds.length == 1
        ? (memberIds.first == 'u2' ? 'Michael Brown' : 'Sarah Johnson')
        : name!;
    rooms.add(
      ChatRoom(
        id: id,
        name: directName,
        kind: memberIds.length == 1 ? 'direct' : 'group',
        lastMessage: '',
        lastMessageTime: DateTime.now(),
      ),
    );
    messages[id] = [];
    return id;
  }

  @override
  Future<List<ChatMessage>> getMessages(String roomId) async {
    return List.of(messages[roomId] ?? const []);
  }

  @override
  Future<ChatMessage> sendMessage({
    required String roomId,
    required String content,
  }) async {
    sentTo = roomId;
    sentContent = content;

    final message = ChatMessage(
      id: 'm${(messages[roomId]?.length ?? 0) + 1}',
      senderId: 'me',
      senderName: 'Me',
      content: content,
      timestamp: DateTime.now(),
      isMe: true,
    );
    (messages[roomId] ??= []).add(message);
    return message;
  }

  @override
  Future<ChatMessage> sendAttachment({
    required String roomId,
    required String fileName,
    required List<int> bytes,
    required MessageType type,
    String? mimeType,
  }) async {
    sentTo = roomId;
    sentAttachmentName = fileName;
    sentAttachmentBytes = List.of(bytes);
    sentAttachmentType = type;

    final message = ChatMessage(
      id: 'm${(messages[roomId]?.length ?? 0) + 1}',
      senderId: 'me',
      senderName: 'Me',
      content: fileName,
      timestamp: DateTime.now(),
      isMe: true,
      type: type,
      attachmentPath: '$roomId/fake-$fileName',
      attachmentName: fileName,
      attachmentSize: bytes.length,
      attachmentMime: mimeType ?? '',
      attachmentUrl: 'https://example.test/$fileName',
    );
    (messages[roomId] ??= []).add(message);
    return message;
  }

  @override
  Future<void> markRead(String roomId) async {}

  @override
  RealtimeChannel? subscribeToRoom({
    required String roomId,
    required void Function(ChatMessage message) onMessage,
  }) {
    return null;
  }

  @override
  Future<void> unsubscribe(RealtimeChannel channel) async {}
}

void main() {
  test('ChatColleague parses the server job_title column', () {
    final person = ChatColleague.fromJson({
      'id': 'u2',
      'first_name': 'Sarah',
      'last_name': 'Johnson',
      'avatar_url': '',
      'department': 'Human Resources',
      'job_title': 'HR Manager',
      'role': 'ADMIN',
    });

    expect(person.name, 'Sarah Johnson');
    expect(person.position, 'HR Manager');
    expect(person.subtitle, 'HR Manager · Human Resources');
  });

  test('ChatMessage parses attachment metadata', () {
    final message = ChatMessage.fromJson({
      'id': 'm1',
      'sender_id': 'u2',
      'content': 'report.pdf',
      'type': 'file',
      'created_at': DateTime.now().toIso8601String(),
      'attachment_path': 'r1/123-report.pdf',
      'attachment_name': 'report.pdf',
      'attachment_size': 2048,
      'attachment_mime': 'application/pdf',
      'profiles': {'first_name': 'Michael', 'last_name': 'Brown'},
    }, currentUserId: 'me');

    expect(message.type, MessageType.file);
    expect(message.attachmentPath, 'r1/123-report.pdf');
    expect(message.attachmentName, 'report.pdf');
    expect(message.attachmentSize, 2048);
    expect(message.attachmentMime, 'application/pdf');
    expect(message.isMe, isFalse);
  });

  Future<void> pumpChat(WidgetTester tester, _FakeChatService fake) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [chatRepositoryProvider.overrideWithValue(fake)],
        child: const MaterialApp(home: Scaffold(body: ChatScreen())),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the attachment button offers photos, camera and documents', (
    tester,
  ) async {
    final fake = _FakeChatService();
    await pumpChat(tester, fake);

    await tester.tap(find.text('Michael Brown'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.attach_file_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Add attachment'), findsOneWidget);
    expect(find.text('Photo'), findsOneWidget);
    expect(find.text('Camera'), findsOneWidget);
    expect(find.text('Document'), findsOneWidget);
  });

  testWidgets('file attachments render the name and size', (tester) async {
    final fake = _FakeChatService();
    fake.messages['r1'] = [
      ChatMessage(
        id: 'm1',
        senderId: 'u2',
        senderName: 'Michael Brown',
        content: 'report.pdf',
        timestamp: DateTime.now(),
        isMe: false,
        type: MessageType.file,
        attachmentPath: 'r1/report.pdf',
        attachmentName: 'report.pdf',
        attachmentSize: 2048,
        attachmentMime: 'application/pdf',
        attachmentUrl: 'https://example.test/report.pdf',
      ),
    ];

    await pumpChat(tester, fake);
    await tester.tap(find.text('Michael Brown'));
    await tester.pumpAndSettle();

    expect(find.text('report.pdf'), findsOneWidget);
    expect(find.text('2.0 KB'), findsOneWidget);
    expect(find.byIcon(Icons.insert_drive_file_rounded), findsOneWidget);
  });

  testWidgets('compose creates a direct chat with one person', (tester) async {
    final fake = _FakeChatService();
    await pumpChat(tester, fake);

    await tester.tap(find.byIcon(Icons.edit_square));
    await tester.pumpAndSettle();
    expect(find.text('New chat'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, 'Michael Brown'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);

    await tester.tap(find.text('Create chat'));
    await tester.pumpAndSettle();

    expect(fake.createdMembers, ['u2']);
    expect(fake.createdName, isNull);
    // The new conversation opens straight away.
    expect(find.text('No messages yet'), findsNothing);
    expect(find.textContaining('Say hello to'), findsOneWidget);
  });

  testWidgets('compose requires a name for a group and creates it', (
    tester,
  ) async {
    final fake = _FakeChatService();
    await pumpChat(tester, fake);

    await tester.tap(find.byIcon(Icons.edit_square));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ListTile, 'Michael Brown'));
    await tester.tap(find.widgetWithText(ListTile, 'Sarah Johnson'));
    await tester.pumpAndSettle();
    expect(find.text('2 selected'), findsOneWidget);

    await tester.tap(find.text('Create chat'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a group name'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'Project Alpha');
    await tester.tap(find.text('Create chat'));
    await tester.pumpAndSettle();

    expect(fake.createdMembers, containsAll(['u2', 'u3']));
    expect(fake.createdName, 'Project Alpha');
    // Groups greet the whole room, not just the first word of the name.
    expect(find.textContaining('Say hello to Project Alpha'), findsOneWidget);
  });

  testWidgets('a sent chat message is stored and stays visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fake = _FakeChatService();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [chatRepositoryProvider.overrideWithValue(fake)],
        child: const MaterialApp(home: Scaffold(body: ChatScreen())),
      ),
    );

    await tester.pumpAndSettle();
    await tester.tap(find.text('Michael Brown'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'Test message 123');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(fake.sentTo, 'r1');
    expect(fake.sentContent, 'Test message 123');
    expect(find.text('Test message 123'), findsOneWidget);
  });
}
