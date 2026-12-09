import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/date_time_formatter.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../data/models/chat_model.dart';
import '../../auth/view_model/auth_view_model.dart';
import '../../profile/view/user_profile_screen.dart';
import '../view_model/chat_view_model.dart';

class ChatDetailScreen extends ConsumerStatefulWidget {
  final ConversationDto conversation;

  const ChatDetailScreen({super.key, required this.conversation});

  @override
  ConsumerState<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends ConsumerState<ChatDetailScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref
          .read(chatViewModelProvider.notifier)
          .loadMessages(widget.conversation.id);
      ref.read(chatViewModelProvider.notifier).markRead(widget.conversation.id);
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    setState(() => _sending = true);
    final ok = await ref
        .read(chatViewModelProvider.notifier)
        .sendMessage(widget.conversation.id, text);
    if (mounted) {
      setState(() => _sending = false);
      if (ok) {
        _messageController.clear();
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(authViewModelProvider).user;
    final currentUserId = currentUser?.id ?? '';
    final chatState = ref.watch(chatViewModelProvider);
    final messages = chatState.messagesByConvId[widget.conversation.id] ?? [];
    final directoryById = {
      for (final user in chatState.directory) user.id: user,
    };
    final myName = currentUser?.displayName ?? 'Bạn';
    final isGroup = widget.conversation.type == 'group';
    final title = widget.conversation.title ?? 'Tin nhắn';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(0.5),
          child: Divider(height: 0.5, thickness: 0.5, color: AppColors.border),
        ),
        title: isGroup
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '${widget.conversation.memberCount} thành viên',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              )
            : Text(
                title,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.more_horiz_rounded,
              color: AppColors.textPrimary,
            ),
            onPressed: () {},
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Message List (full-width left-aligned stream like sample 4)
            Expanded(
              child: messages.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppAvatar(name: title, size: 64),
                          const SizedBox(height: 12),
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Gửi tin nhắn để bắt đầu cuộc trò chuyện!',
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final msg = messages[index];
                        final prevMsg = index > 0 ? messages[index - 1] : null;
                        final isGrouped =
                            prevMsg != null &&
                            prevMsg.senderUserId == msg.senderUserId;

                        final isMe = msg.senderUserId == currentUserId;
                        final directoryUser = directoryById[msg.senderUserId];
                        final senderName = isMe
                            ? myName
                            : (directoryUser?.displayName ?? 'Thành viên');
                        final senderAvatar = isMe
                            ? currentUser?.avatarUrl
                            : directoryUser?.avatarKey;

                        if (isGrouped) {
                          return Padding(
                            padding: const EdgeInsets.only(
                              left: 64,
                              right: 16,
                              top: 2,
                              bottom: 4,
                            ),
                            child: Text(
                              msg.bodyPlaintext,
                              style: const TextStyle(
                                fontSize: 15,
                                height: 1.4,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          );
                        }

                        return Padding(
                          padding: EdgeInsets.only(
                            left: 16,
                            right: 16,
                            top: index == 0 ? 8 : 14,
                            bottom: 4,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              GestureDetector(
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => UserProfileScreen(
                                      userId: msg.senderUserId,
                                      displayName: senderName,
                                      avatarUrl: senderAvatar,
                                      role: directoryUser?.jobTitle,
                                    ),
                                  ),
                                ),
                                child: AppAvatar(
                                  name: senderName,
                                  avatarUrl: senderAvatar,
                                  size: 36,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.baseline,
                                      textBaseline: TextBaseline.alphabetic,
                                      children: [
                                        Flexible(
                                          child: GestureDetector(
                                            onTap: () => Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) => UserProfileScreen(
                                                  userId: msg.senderUserId,
                                                  displayName: senderName,
                                                  avatarUrl: senderAvatar,
                                                  role: directoryUser?.jobTitle,
                                                ),
                                              ),
                                            ),
                                            child: Text(
                                              senderName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 14.5,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.textPrimary,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          DateTimeFormatter.formatRelativeTime(
                                            msg.sentAt,
                                          ),
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      msg.bodyPlaintext,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        height: 1.4,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),

            // Message Composer Input Box (clean full-width bar like sample 4)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: AppColors.border, width: 0.5),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _messageController,
                    decoration: InputDecoration(
                      hintText: 'Nhắn tin tới $title',
                      hintStyle: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 14.5,
                      ),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                    ),
                    maxLines: null,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendMessage(),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.add_circle_outline_rounded,
                          color: AppColors.textSecondary,
                          size: 22,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {},
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.alternate_email_rounded,
                          color: AppColors.textSecondary,
                          size: 20,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {},
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.sentiment_satisfied_alt_outlined,
                          color: AppColors.textSecondary,
                          size: 21,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {},
                      ),
                      const Spacer(),
                      _sending
                          ? const SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : SizedBox(
                              height: 34,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  elevation: 0,
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                ),
                                onPressed: _sendMessage,
                                child: const Icon(Icons.send_rounded, size: 18),
                              ),
                            ),
                    ],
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
