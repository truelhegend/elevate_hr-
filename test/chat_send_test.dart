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
