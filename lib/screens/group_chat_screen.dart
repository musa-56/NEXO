import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/chat_user.dart';
import '../models/message_model.dart';
import '../services/chat_service.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/glass_card.dart';
import 'group_info_screen.dart';

class GroupChatScreen extends StatefulWidget {
  final String groupId;
  final String groupName;

  const GroupChatScreen({
    super.key,
    required this.groupId,
    required this.groupName,
  });

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final ChatService _chatService = ChatService();
  final _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  final Map<String, String> _senderNames = {};
  StreamSubscription? _messagesSub;
  List<ChatMessage> _messages = [];
  int _prevMsgCount = 0;
  String _groupPhotoURL = '';
  ChatMessage? _replyToMessage;

  @override
  void initState() {
    super.initState();
    _chatService.getGroup(widget.groupId).then((group) {
      if (group != null && mounted) {
        setState(() => _groupPhotoURL = group.photoURL);
      }
    });
    _messagesSub = _chatService.getGroupMessages(widget.groupId).listen((msgs) {
      for (final msg in msgs) {
        if (!_senderNames.containsKey(msg.senderId)) {
          _chatService.getUser(msg.senderId).then((user) {
            if (user != null && mounted) {
              setState(() => _senderNames[msg.senderId] = user.name);
            }
          });
        }
      }
      if (mounted) setState(() => _messages = msgs);
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _messagesSub?.cancel();
    super.dispose();
  }

  void _scrollToBottom({bool animated = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        if (animated) {
          _scrollController.animateTo(0,
              duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
        } else {
          _scrollController.jumpTo(0);
        }
      }
    });
  }

  void _sendMessage() {
    if (_messageController.text.trim().isEmpty) return;
    _chatService.sendGroupMessage(
      groupId: widget.groupId,
      text: _messageController.text.trim(),
      replyToId: _replyToMessage?.id,
      replyToText: _replyToMessage?.text ?? '',
      replyToSender: _replyToMessage?.senderId == _currentUserId
          ? 'You'
          : (_senderNames[_replyToMessage?.senderId] ?? 'Someone'),
      replyToImageUrl: _replyToMessage?.imageUrl ?? '',
      replyToType: _replyToMessage?.type.name,
    );
    _messageController.clear();
    _replyToMessage = null;
    _scrollToBottom(animated: false);
  }

  Future<void> _sendImage({ImageSource source = ImageSource.gallery}) async {
    final image = await _chatService.pickImage(source: source);
    if (image == null) return;
    final imageUrl = await _chatService.uploadImage(image);
    if (imageUrl != null) {
      _chatService.sendGroupMessage(
        groupId: widget.groupId,
        text: '',
        type: MessageType.image,
        imageUrl: imageUrl,
        replyToId: _replyToMessage?.id,
        replyToText: _replyToMessage?.text ?? '',
        replyToSender: _replyToMessage?.senderId == _currentUserId
            ? 'You'
            : (_senderNames[_replyToMessage?.senderId] ?? 'Someone'),
        replyToImageUrl: _replyToMessage?.imageUrl ?? '',
        replyToType: _replyToMessage?.type.name,
      );
      _replyToMessage = null;
    }
  }

  void _showAttachmentSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Gallery'),
              onTap: () {
                Navigator.pop(ctx);
                _sendImage();
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Camera'),
              onTap: () {
                Navigator.pop(ctx);
                _sendImage(source: ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.videocam),
              title: const Text('Video'),
              onTap: () async {
                Navigator.pop(ctx);
                final video = await _chatService.pickVideo();
                if (video == null) return;
                final videoUrl = await _chatService.uploadVideo(video);
                if (videoUrl != null) {
                  _chatService.sendGroupMessage(
                    groupId: widget.groupId,
                    text: '',
                    type: MessageType.video,
                    fileUrl: videoUrl,
                    fileName: 'video.mp4',
                    replyToId: _replyToMessage?.id,
                    replyToText: _replyToMessage?.text ?? '',
                    replyToSender: _replyToMessage?.senderId == _currentUserId
                        ? 'You'
                        : (_senderNames[_replyToMessage?.senderId] ?? 'Someone'),
                    replyToImageUrl: _replyToMessage?.imageUrl ?? '',
                    replyToType: _replyToMessage?.type.name,
                  );
                  _replyToMessage = null;
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;
    final isLandscape = size.width > size.height;

    if (_messages.isNotEmpty) {
      final isNewMessage = _messages.length != _prevMsgCount;
      final isAtBottom = _scrollController.hasClients &&
          _scrollController.offset < 100;
      if (isNewMessage && (_prevMsgCount == 0 || isAtBottom)) {
        _scrollToBottom(animated: _prevMsgCount > 0);
      }
    }
    _prevMsgCount = _messages.length;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: isLandscape ? 48 : null,
        title: Row(
          children: [
            _buildGroupAvatar(size, isLandscape),
            const SizedBox(width: 10),
            Text(
              widget.groupName,
              style: TextStyle(fontSize: isLandscape ? 14 : size.width * 0.04),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => GroupInfoScreen(
                    groupId: widget.groupId,
                    groupName: widget.groupName,
                  ),
                ),
              );
              if (result == 'exited' && mounted) {
                Navigator.of(context).pop();
              }
              if (mounted) {
                final group = await _chatService.getGroup(widget.groupId);
                if (group != null) {
                  setState(() => _groupPhotoURL = group.photoURL);
                }
              }
            },
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isDark
                ? [const Color(0xFF111B21), const Color(0xFF1F2C33)]
                : [const Color(0xFF075E54), const Color(0xFF128C7E)],
          ),
        ),
        child: Column(
          children: [
            Expanded(
              child: _messages.isEmpty
                  ? Center(
                      child: Text(
                        'Group created!',
                        style: TextStyle(
                          color: isDark ? Colors.white38 : Colors.black38,
                          fontSize: isLandscape ? 14 : 16,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scrollController,
                      padding: EdgeInsets.all(isLandscape ? 6 : 12),
                      itemCount: _messages.length,
                      reverse: true,
                      itemBuilder: (context, index) {
                        final message = _messages[index];
                        final isMe = message.senderId == _currentUserId;

                        if (message.isDeleted) return const SizedBox.shrink();

                        return ChatBubble(
                          message: message,
                          isMe: isMe,
                          senderName: isMe ? null : _senderNames[message.senderId],
                          onReply: () {
                            setState(() => _replyToMessage = message);
                            _scrollToBottom();
                          },
                        );
                      },
                    ),
            ),
            if (_replyToMessage != null)
              _buildReplyBar(isDark, isLandscape),
            _buildMessageInput(size, isDark, isLandscape),
          ],
        ),
      ),
    );
  }

  Widget _buildReplyBar(bool isDark, bool isLandscape) {
    final msg = _replyToMessage!;
    final replySender = msg.senderId == _currentUserId
        ? 'You'
        : (_senderNames[msg.senderId] ?? 'Someone');
    return Container(
      padding: EdgeInsets.all(isLandscape ? 6 : 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1F2C33) : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? Colors.white10 : Colors.black12,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 36,
            color: const Color(0xFF00A884),
            margin: const EdgeInsets.only(right: 8),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  replySender,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF00A884),
                  ),
                ),
                if (msg.imageUrl.isNotEmpty)
                  Row(
                    children: [
                      const Icon(Icons.image, size: 14),
                      const SizedBox(width: 4),
                      const Flexible(
                        child: Text('Photo',
                            style: TextStyle(fontSize: 13),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  )
                else
                  Text(
                    msg.text,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: () => setState(() => _replyToMessage = null),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupAvatar(Size size, bool isLandscape) {
    final radius = isLandscape ? 14.0 : size.width * 0.045;
    if (_groupPhotoURL.isNotEmpty) {
      final provider = _groupPhotoURL.startsWith('data:')
          ? MemoryImage(base64Decode(_groupPhotoURL.split(',')[1])) as ImageProvider
          : NetworkImage(_groupPhotoURL);
      return CircleAvatar(radius: radius, backgroundImage: provider);
    }
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.group, color: Colors.white),
    );
  }

  Widget _buildMessageInput(Size size, bool isDark, bool isLandscape) {
    final hasText = _messageController.text.trim().isNotEmpty;
    return Container(
      padding: EdgeInsets.all(isLandscape ? 6 : size.width * 0.03),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1F2C33).withValues(alpha: 0.8)
            : Colors.white.withValues(alpha: 0.8),
        border: Border(
          top: BorderSide(
            color: isDark
                ? Colors.white.withValues(alpha: 0.1)
                : Colors.black.withValues(alpha: 0.1),
          ),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              Icons.attach_file,
              color: isDark
                  ? const Color(0xFF00A884)
                  : const Color(0xFF075E54),
            ),
            onPressed: _showAttachmentSheet,
          ),
          Expanded(
            child: GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              borderRadius: BorderRadius.circular(25),
              hasBorder: false,
              child: TextField(
                controller: _messageController,
                onChanged: (v) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Type a message',
                  hintStyle: TextStyle(
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(
                    vertical: isLandscape ? 8 : 12,
                  ),
                ),
                style: TextStyle(
                  fontSize: isLandscape ? 14 : 16,
                  color: isDark ? Colors.white : Colors.black87,
                ),
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? const Color(0xFF00A884)
                  : const Color(0xFF075E54),
            ),
            child: IconButton(
              icon: const Icon(Icons.send, color: Colors.white, size: 20),
              onPressed: hasText ? _sendMessage : null,
            ),
          ),
        ],
      ),
    );
  }
}
