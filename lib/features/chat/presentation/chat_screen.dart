import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:mime/mime.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show RealtimeChannel;
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_sizes.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/data/models/chat.dart';
import '../../../core/data/models/user.dart';
import '../../../core/data/repositories/chat_repository.dart';
import '../../../core/data/providers.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _searchController = TextEditingController();
  late Future<List<ChatRoom>> _rooms;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _rooms = _loadRooms();
  }

  Future<List<ChatRoom>> _loadRooms() {
    return ref.read(chatRepositoryProvider).getRooms();
  }

  Future<void> _refresh() async {
    final rooms = _loadRooms();
    setState(() {
      _rooms = rooms;
    });
    try {
      await rooms;
    } catch (_) {
      // The FutureBuilder renders the error and offers a retry.
    }
  }

  Future<void> _openChat(ChatRoom chat) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _ChatDetailScreen(chat: chat)),
    );
    if (mounted) await _refresh();
  }

  Future<void> _startNewChat() async {
    final roomId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _NewChatSheet(),
    );
    if (!mounted || roomId == null) return;

    try {
      final rooms = await _loadRooms();
      if (!mounted) return;
      setState(() {
        _rooms = Future.value(rooms);
      });

      ChatRoom? created;
      for (final room in rooms) {
        if (room.id == roomId) {
          created = room;
          break;
        }
      }
      if (created != null) await _openChat(created);
    } catch (_) {
      // The room exists; a refresh failure should not hide the list.
      if (mounted) await _refresh();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Column(
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.all(AppSizes.p16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  AppStrings.chatTitle,
                  style: GoogleFonts.inter(
                    fontSize: AppSizes.s28,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                IconButton(
                  onPressed: _startNewChat,
                  tooltip: AppStrings.newChat,
                  icon: const Icon(Icons.edit_square, size: 22),
                ),
              ],
            ),
          ).animate().fadeIn(duration: 600.ms),

          // Search bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSizes.p16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color:
                    theme.inputDecorationTheme.fillColor ??
                    theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(AppSizes.r12),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      cursorColor: theme.colorScheme.primary,
                      onChanged: (value) {
                        setState(() => _query = value.trim().toLowerCase());
                      },
                      decoration: InputDecoration(
                        hintText: AppStrings.searchConversations,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 14,
                        ),
                        hintStyle: GoogleFonts.inter(
                          fontSize: AppSizes.s14,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      style: GoogleFonts.inter(
                        fontSize: AppSizes.s14,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ).animate().fadeIn(delay: 200.ms, duration: 600.ms),

          const SizedBox(height: 16),

          // Chat rooms list
          Expanded(
            child: FutureBuilder<List<ChatRoom>>(
              future: _rooms,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (snapshot.hasError) {
                  return _ChatErrorState(
                    message: _errorMessage(snapshot.error),
                    onRetry: _refresh,
                  );
                }

                final allRooms = snapshot.data ?? const <ChatRoom>[];
                final rooms = _query.isEmpty
                    ? allRooms
                    : allRooms
                          .where(
                            (room) => room.name.toLowerCase().contains(_query),
                          )
                          .toList(growable: false);

                if (rooms.isEmpty) {
                  return _ChatEmptyState(
                    message: _query.isEmpty
                        ? AppStrings.noConversationsYet
                        : '${AppStrings.noConversationMatch} "$_query".',
                  );
                }

                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSizes.p16,
                    ),
                    itemCount: rooms.length,
                    itemBuilder: (context, index) {
                      final chat = rooms[index];
                      return _ChatRoomTile(
                        chat: chat,
                        onTap: () => _openChat(chat),
                      ).animate().fadeIn(
                        delay: Duration(milliseconds: 100 * index),
                        duration: 500.ms,
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet that lets the user pick one person (direct chat) or several
/// people (named group chat). Room creation is done by `create_chat_room()`;
/// the sheet only returns the new room id.
class _NewChatSheet extends ConsumerStatefulWidget {
  const _NewChatSheet();

  @override
  ConsumerState<_NewChatSheet> createState() => _NewChatSheetState();
}

class _NewChatSheetState extends ConsumerState<_NewChatSheet> {
  final _searchController = TextEditingController();
  final _nameController = TextEditingController();
  final Set<String> _selected = <String>{};

  late Future<List<ChatColleague>> _colleagues;
  String _query = '';
  bool _creating = false;
  String? _error;

  bool get _isGroup => _selected.length > 1;

  @override
  void initState() {
    super.initState();
    _colleagues = ref.read(chatRepositoryProvider).getColleagues();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _toggle(String id) {
    setState(() {
      if (!_selected.add(id)) _selected.remove(id);
      if (!_isGroup) _nameController.clear();
      _error = null;
    });
  }

  Future<void> _create() async {
    if (_selected.isEmpty) {
      setState(() => _error = AppStrings.selectAtLeastOnePerson);
      return;
    }

    final name = _nameController.text.trim();
    if (_isGroup && name.isEmpty) {
      setState(() => _error = AppStrings.enterGroupName);
      return;
    }

    setState(() {
      _creating = true;
      _error = null;
    });

    try {
      final roomId = await ref
          .read(chatRepositoryProvider)
          .createRoom(
            memberIds: _selected.toList(growable: false),
            name: _isGroup ? name : null,
          );
      if (!mounted) return;
      Navigator.of(context).pop(roomId);
    } catch (error) {
      if (!mounted) return;
      final message = _errorMessage(error);
      final friendly = message.toLowerCase().contains('group name')
          ? AppStrings.enterGroupName
          : message.toLowerCase().contains('at least one')
          ? AppStrings.selectAtLeastOnePerson
          : '${AppStrings.couldNotCreateChat}: $message';
      setState(() {
        _creating = false;
        _error = friendly;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final available = MediaQuery.sizeOf(context).height - keyboard;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height: available * 0.9,
        child: Material(
          color: theme.scaffoldBackgroundColor,
          clipBehavior: Clip.antiAlias,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppSizes.r24),
            ),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSizes.p20,
                  AppSizes.p16,
                  AppSizes.p12,
                  0,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            AppStrings.newChat,
                            style: GoogleFonts.inter(
                              fontSize: AppSizes.s20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (_selected.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              AppStrings.selectedCount(_selected.length),
                              style: GoogleFonts.inter(
                                fontSize: AppSizes.s12,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSizes.p20,
                  AppSizes.p4,
                  AppSizes.p20,
                  0,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    AppStrings.choosePeople,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s13,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSizes.p16),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color:
                        theme.inputDecorationTheme.fillColor ??
                        theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(AppSizes.r12),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: (value) => setState(
                            () => _query = value.trim().toLowerCase(),
                          ),
                          decoration: InputDecoration(
                            hintText: AppStrings.searchPeople,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                            hintStyle: GoogleFonts.inter(
                              fontSize: AppSizes.s14,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          style: GoogleFonts.inter(
                            fontSize: AppSizes.s14,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: FutureBuilder<List<ChatColleague>>(
                  future: _colleagues,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    if (snapshot.hasError) {
                      return _ChatErrorState(
                        message: _errorMessage(snapshot.error),
                        onRetry: () async {
                          setState(() {
                            _colleagues = ref
                                .read(chatRepositoryProvider)
                                .getColleagues();
                          });
                        },
                      );
                    }

                    final people = (snapshot.data ?? const <ChatColleague>[])
                        .where((person) {
                          if (_query.isEmpty) return true;
                          return person.name.toLowerCase().contains(_query) ||
                              person.department.toLowerCase().contains(
                                _query,
                              ) ||
                              person.position.toLowerCase().contains(_query);
                        })
                        .toList(growable: false);

                    if (people.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSizes.p24),
                          child: Text(
                            AppStrings.noColleaguesFound,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: AppSizes.s14,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSizes.p12,
                      ),
                      itemCount: people.length,
                      itemBuilder: (context, index) {
                        final person = people[index];
                        final selected = _selected.contains(person.id);
                        return ListTile(
                          onTap: _creating ? null : () => _toggle(person.id),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppSizes.r12),
                          ),
                          selected: selected,
                          selectedTileColor: AppColors.primarySurface,
                          leading: CircleAvatar(
                            radius: 20,
                            backgroundColor: AppColors.primarySurface,
                            backgroundImage: person.avatarUrl.isEmpty
                                ? null
                                : NetworkImage(person.avatarUrl),
                            child: person.avatarUrl.isEmpty
                                ? Text(
                                    person.initials,
                                    style: GoogleFonts.inter(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primary,
                                    ),
                                  )
                                : null,
                          ),
                          title: Text(
                            person.name,
                            style: GoogleFonts.inter(
                              fontSize: AppSizes.s14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: person.subtitle.isEmpty
                              ? null
                              : Text(
                                  person.subtitle,
                                  style: GoogleFonts.inter(
                                    fontSize: AppSizes.s12,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                          trailing: Checkbox(
                            value: selected,
                            onChanged: _creating
                                ? null
                                : (_) => _toggle(person.id),
                            activeColor: AppColors.primary,
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              if (_isGroup)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSizes.p16,
                    AppSizes.p8,
                    AppSizes.p16,
                    0,
                  ),
                  child: TextField(
                    controller: _nameController,
                    enabled: !_creating,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                    decoration: InputDecoration(
                      labelText: AppStrings.groupName,
                      hintText: AppStrings.groupNameHint,
                      prefixIcon: const Icon(Icons.groups_rounded),
                    ),
                  ),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSizes.p20,
                    AppSizes.p8,
                    AppSizes.p20,
                    0,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      _error!,
                      style: GoogleFonts.inter(
                        fontSize: AppSizes.s12,
                        color: AppColors.error,
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(AppSizes.p16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _creating ? null : _create,
                    child: _creating
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(AppStrings.createChat),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChatRoomTile extends StatelessWidget {
  final ChatRoom chat;
  final VoidCallback onTap;

  const _ChatRoomTile({required this.chat, required this.onTap});

  String get _initials {
    final parts = chat.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSizes.p12),
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppSizes.r12),
        ),
        child: Row(
          children: [
            // Avatar
            Stack(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: AppColors.primarySurface,
                  backgroundImage: chat.avatarUrl.isEmpty
                      ? null
                      : NetworkImage(chat.avatarUrl),
                  child: chat.avatarUrl.isEmpty
                      ? Text(
                          _initials,
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                        )
                      : null,
                ),
                if (chat.isOnline)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.scaffoldBackgroundColor,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),

            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    chat.name,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    chat.lastMessage.isEmpty
                        ? AppStrings.noMessagesYet
                        : chat.lastMessage,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s13,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),

            const SizedBox(width: 8),

            // Time + unread badge
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (chat.lastMessageTime != null)
                  Text(
                    _formatRoomTime(chat.lastMessageTime!),
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                if (chat.unreadCount > 0) ...[
                  const SizedBox(height: 6),
                  Container(
                    constraints: const BoxConstraints(minWidth: 20),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${chat.unreadCount}',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatDetailScreen extends ConsumerStatefulWidget {
  final ChatRoom chat;

  const _ChatDetailScreen({required this.chat});

  @override
  ConsumerState<_ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends ConsumerState<_ChatDetailScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final List<ChatMessage> _messages = [];

  late final ChatService _repository;
  RealtimeChannel? _channel;
  bool _loading = true;
  bool _sending = false;
  bool _uploading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repository = ref.read(chatRepositoryProvider);
    _loadMessages();
  }

  Future<void> _loadMessages() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final messages = await _repository.getMessages(widget.chat.id);
      if (!mounted) return;

      setState(() {
        _messages
          ..clear()
          ..addAll(messages);
        _loading = false;
      });

      try {
        await _repository.markRead(widget.chat.id);
      } catch (_) {
        // A failed read receipt should not hide the conversation.
      }
      _listenForMessages();
      _scrollToBottom();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _errorMessage(error);
      });
    }
  }

  void _listenForMessages() {
    _channel ??= _repository.subscribeToRoom(
      roomId: widget.chat.id,
      onMessage: (message) {
        if (!mounted || _messages.any((item) => item.id == message.id)) return;

        setState(() => _messages.add(message));
        _scrollToBottom();

        if (!message.isMe) {
          unawaited(_repository.markRead(widget.chat.id));
        }
      },
    );
  }

  Future<void> _sendMessage() async {
    final content = _messageController.text.trim();
    if (content.isEmpty || _sending) return;

    setState(() => _sending = true);
    _messageController.clear();

    try {
      final message = await _repository.sendMessage(
        roomId: widget.chat.id,
        content: content,
      );
      if (!mounted) return;

      if (!_messages.any((item) => item.id == message.id)) {
        setState(() => _messages.add(message));
      }
      _scrollToBottom();
    } catch (error) {
      if (!mounted) return;
      if (_messageController.text.isEmpty) {
        _messageController.text = content;
        _messageController.selection = TextSelection.collapsed(
          offset: content.length,
        );
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${AppStrings.messageNotSent}: ${_errorMessage(error)}',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  static const _maxAttachmentBytes = 20 * 1024 * 1024;

  Future<void> _pickAttachment() async {
    final kind = await showModalBottomSheet<_AttachmentKind>(
      context: context,
      useSafeArea: true,
      builder: (_) => const _AttachmentSourceSheet(),
    );
    if (!mounted || kind == null) return;

    try {
      if (kind == _AttachmentKind.photo || kind == _AttachmentKind.camera) {
        final picked = await ImagePicker().pickImage(
          source: kind == _AttachmentKind.camera
              ? ImageSource.camera
              : ImageSource.gallery,
          maxWidth: 2048,
          imageQuality: 88,
        );
        if (picked == null) return;
        final bytes = await picked.readAsBytes();
        await _uploadAttachment(
          name: picked.name,
          bytes: bytes,
          type: MessageType.image,
          mimeType: picked.mimeType ?? lookupMimeType(picked.name),
        );
      } else {
        final picked = await openFile();
        if (!mounted || picked == null) return;
        final bytes = await picked.readAsBytes();
        final mime =
            picked.mimeType ?? lookupMimeType(picked.name, headerBytes: bytes);
        await _uploadAttachment(
          name: picked.name,
          bytes: bytes,
          type: (mime?.startsWith('image/') ?? false)
              ? MessageType.image
              : MessageType.file,
          mimeType: mime,
        );
      }
    } catch (error) {
      _showAttachmentError(AppStrings.couldNotPickAttachment, error);
    }
  }

  Future<void> _uploadAttachment({
    required String name,
    required List<int> bytes,
    required MessageType type,
    String? mimeType,
  }) async {
    if (bytes.length > _maxAttachmentBytes) {
      _showAttachmentError(AppStrings.attachmentTooLarge, null);
      return;
    }

    setState(() => _uploading = true);
    try {
      final message = await _repository.sendAttachment(
        roomId: widget.chat.id,
        fileName: name,
        bytes: bytes,
        type: type,
        mimeType: mimeType,
      );
      if (!mounted) return;

      if (!_messages.any((item) => item.id == message.id)) {
        setState(() => _messages.add(message));
      }
      _scrollToBottom();
    } catch (error) {
      _showAttachmentError(AppStrings.attachmentNotSent, error);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _showAttachmentError(String message, Object? error) {
    if (!mounted) return;
    final detail = error == null ? '' : ': ${_errorMessage(error)}';
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$message$detail')));
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      unawaited(_repository.unsubscribe(channel));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAnnouncement = widget.chat.kind == 'announcement';
    // Only announcement rooms need the signed-in role. Reading it lazily keeps
    // ordinary conversations usable before the auth provider is available and
    // avoids a hard dependency on Supabase during widget tests.
    var canPost = true;
    if (isAnnouncement) {
      try {
        final role = ref.read(authRepositoryProvider).currentUser?.role;
        canPost = role?.canPostAnnouncements ?? false;
      } catch (_) {
        canPost = false;
      }
    }
    final composerFillColor =
        theme.inputDecorationTheme.fillColor ??
        theme.colorScheme.surfaceContainerHighest;
    final composerTextColor =
        theme.textTheme.bodyLarge?.color ?? theme.colorScheme.onSurface;
    final composerHintStyle =
        theme.inputDecorationTheme.hintStyle ??
        theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        );

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.chat.name),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: [
          IconButton(
            onPressed: () => ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(AppStrings.comingSoon))),
            icon: const Icon(Icons.videocam_outlined, size: 22),
          ),
          IconButton(
            onPressed: () => ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(AppStrings.comingSoon))),
            icon: const Icon(Icons.phone_outlined, size: 22),
          ),
        ],
      ),
      body: Column(
        children: [
          // Messages
          Expanded(child: _buildMessages(theme)),

          // Input
          if (canPost)
            Container(
              padding: const EdgeInsets.all(AppSizes.p16),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: SafeArea(
                child: Row(
                  children: [
                    IconButton(
                      onPressed: _uploading ? null : _pickAttachment,
                      tooltip: AppStrings.addAttachment,
                      icon: _uploading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.attach_file_rounded, size: 22),
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: composerFillColor,
                          borderRadius: BorderRadius.circular(AppSizes.rFull),
                        ),
                        child: TextField(
                          controller: _messageController,
                          cursorColor: theme.colorScheme.primary,
                          decoration: InputDecoration(
                            hintText: AppStrings.typeMessage,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                            hintStyle: composerHintStyle,
                          ),
                          style: GoogleFonts.inter(
                            fontSize: AppSizes.s14,
                            color: composerTextColor,
                          ),
                          onSubmitted: (_) => _sendMessage(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _sending ? null : _sendMessage,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        child: _sending
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.send_rounded,
                                size: 20,
                                color: Colors.white,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(AppSizes.p16),
              child: SafeArea(
                child: Row(
                  children: [
                    Icon(
                      Icons.campaign_outlined,
                      size: 20,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        AppStrings.announcementReadOnly,
                        style: GoogleFonts.inter(
                          fontSize: AppSizes.s13,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMessages(ThemeData theme) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return _ChatErrorState(message: _error!, onRetry: _loadMessages);
    }

    if (_messages.isEmpty) {
      final greeting = widget.chat.kind == 'direct'
          ? widget.chat.name.split(' ').first
          : widget.chat.name;
      return _ChatEmptyState(
        message:
            '${AppStrings.noMessagesYet}.\n${AppStrings.sayHelloTo} $greeting.',
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(AppSizes.p16),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        return _MessageBubble(message: _messages[index]);
      },
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessage message;

  const _MessageBubble({required this.message});

  bool get _isImage =>
      message.type == MessageType.image && message.attachmentUrl.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMe = message.isMe;
    final fg = isMe ? Colors.white : theme.colorScheme.onSurface;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: _isImage
            ? const EdgeInsets.all(6)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        decoration: BoxDecoration(
          color: isMe ? AppColors.primary : theme.cardColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMe ? 16 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 16),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isImage)
              _ImageAttachment(message: message)
            else if (message.type != MessageType.text)
              _FileAttachment(message: message, isMe: isMe)
            else
              Text(
                message.content,
                style: GoogleFonts.inter(fontSize: AppSizes.s14, color: fg),
              ),
            const SizedBox(height: 4),
            Text(
              DateFormat('HH:mm').format(message.timestamp),
              style: GoogleFonts.inter(
                fontSize: 10,
                color: isMe
                    ? Colors.white.withValues(alpha: 0.7)
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImageAttachment extends StatelessWidget {
  final ChatMessage message;

  const _ImageAttachment({required this.message});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width * 0.68;

    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => _FullScreenImage(
            url: message.attachmentUrl,
            title: message.attachmentName,
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          message.attachmentUrl,
          width: width,
          height: width * 0.75,
          fit: BoxFit.cover,
          loadingBuilder: (context, child, progress) {
            if (progress == null) return child;
            return _AttachmentPlaceholder(
              width: width,
              height: width * 0.75,
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            );
          },
          errorBuilder: (context, error, stackTrace) => _AttachmentPlaceholder(
            width: width,
            height: width * 0.75,
            child: const Icon(
              Icons.broken_image_outlined,
              color: Colors.white70,
            ),
          ),
        ),
      ),
    );
  }
}

class _AttachmentPlaceholder extends StatelessWidget {
  final double width;
  final double height;
  final Widget child;

  const _AttachmentPlaceholder({
    required this.width,
    required this.height,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      color: Colors.black.withValues(alpha: 0.2),
      alignment: Alignment.center,
      child: child,
    );
  }
}

class _FileAttachment extends StatelessWidget {
  final ChatMessage message;
  final bool isMe;

  const _FileAttachment({required this.message, required this.isMe});

  String get _name => message.attachmentName.isNotEmpty
      ? message.attachmentName
      : message.content;

  Future<void> _open(BuildContext context) async {
    final uri = Uri.tryParse(message.attachmentUrl);
    if (uri == null) return;

    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.couldNotOpenAttachment)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = isMe ? Colors.white : theme.colorScheme.onSurface;
    final sub = isMe
        ? Colors.white.withValues(alpha: 0.7)
        : theme.colorScheme.onSurfaceVariant;
    final iconColor = isMe ? Colors.white : AppColors.primary;

    return InkWell(
      onTap: message.attachmentUrl.isEmpty ? null : () => _open(context),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.insert_drive_file_rounded, color: iconColor, size: 28),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      fontSize: AppSizes.s14,
                      fontWeight: FontWeight.w500,
                      color: fg,
                    ),
                  ),
                  if (message.attachmentSize > 0)
                    Text(
                      _formatBytes(message.attachmentSize),
                      style: GoogleFonts.inter(fontSize: 11, color: sub),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullScreenImage extends StatelessWidget {
  final String url;
  final String title;

  const _FullScreenImage({required this.url, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.inter(fontSize: AppSizes.s15),
        ),
      ),
      body: InteractiveViewer(
        minScale: 0.8,
        maxScale: 4,
        child: Center(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return const CircularProgressIndicator(color: Colors.white);
            },
            errorBuilder: (context, error, stackTrace) => const Icon(
              Icons.broken_image_outlined,
              color: Colors.white70,
              size: 48,
            ),
          ),
        ),
      ),
    );
  }
}

enum _AttachmentKind { photo, camera, document }

class _AttachmentSourceSheet extends StatelessWidget {
  const _AttachmentSourceSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.p16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppStrings.addAttachment,
              style: GoogleFonts.inter(
                fontSize: AppSizes.s16,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(AppStrings.photo),
              onTap: () => Navigator.of(context).pop(_AttachmentKind.photo),
            ),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(AppStrings.camera),
              onTap: () => Navigator.of(context).pop(_AttachmentKind.camera),
            ),
            ListTile(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              leading: const Icon(Icons.insert_drive_file_outlined),
              title: Text(AppStrings.document),
              onTap: () => Navigator.of(context).pop(_AttachmentKind.document),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatErrorState extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;

  const _ChatErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.p24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 40,
              color: AppColors.grey400,
            ),
            const SizedBox(height: 12),
            Text(
              AppStrings.couldNotLoadMessages,
              style: GoogleFonts.inter(
                fontSize: AppSizes.s15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: AppSizes.s13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: Text(AppStrings.retry)),
          ],
        ),
      ),
    );
  }
}

class _ChatEmptyState extends StatelessWidget {
  final String message;

  const _ChatEmptyState({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSizes.p24),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: AppSizes.s14,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

String _formatRoomTime(DateTime time) {
  final now = DateTime.now();
  final isToday =
      time.year == now.year && time.month == now.month && time.day == now.day;
  if (isToday) return DateFormat('HH:mm').format(time);

  final yesterday = now.subtract(const Duration(days: 1));
  final isYesterday =
      time.year == yesterday.year &&
      time.month == yesterday.month &&
      time.day == yesterday.day;
  if (isYesterday) return AppStrings.yesterday;

  return DateFormat('MMM d').format(time);
}

String _errorMessage(Object? error) {
  if (error == null) return AppStrings.unknownError;
  return error.toString().replaceFirst('Exception: ', '');
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
