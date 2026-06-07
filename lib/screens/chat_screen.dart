import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import '../models/chat_user.dart';
import '../models/message_model.dart';
import '../providers/chat_provider.dart';
import '../services/chat_service.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/emoji_picker.dart';

const Color _primaryPurple = Color(0xFF6C63FF);
const Color _secondaryCyan = Color(0xFF00E5FF);
const Color _accentGreen = Color(0xFF00FF88);
const Color _darkBg = Color(0xFF0D0D1A);
const Color _cardBg = Color(0xFF1A1A2E);

class ChatScreen extends StatefulWidget {
  final ChatUser user;

  const ChatScreen({super.key, required this.user});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  final ChatService _chatService = ChatService();
  final _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  StreamSubscription? _messagesSub;
  StreamSubscription? _typingSub;
  StreamSubscription? _clearedAtSub;
  DateTime? _clearedAt;
  int _prevMsgCount = 0;
  bool _isTyping = false;
  Timer? _typingTimer;
  bool _partnerTyping = false;
  ChatMessage? _replyToMessage;
  Color _bubbleColor = const Color(0xFF6C63FF);
  bool _showEmoji = false;
  bool _isSearching = false;
  String _searchQuery = '';
  String? _wallpaperBase64;
  bool _isMuted = false;
  bool _isPinned = false;
  int? _disappearHours;
  int _editMsgIndex = -1;
  ChatMessage? _editingMessage;
  bool _showMention = false;
  int _mentionIndex = -1;
  String _mentionQuery = '';
  final _audioRecorder = AudioRecorder();
  bool _isRecording = false;
  String? _recordingPath;
  Timer? _recordingTimer;
  int _recordingSeconds = 0;
  bool _isSendingVoice = false;

  @override
  void initState() {
    super.initState();
    _messagesSub = context.read<ChatProvider>().loadMessages(widget.user.uid);
    _clearedAtSub = context.read<ChatProvider>().getClearedAt(widget.user.uid).listen((t) {
      if (mounted) setState(() => _clearedAt = t);
    });
    _chatService.markAsRead(widget.user.uid);
    _chatService.markAsDelivered(widget.user.uid);
    _typingSub = _chatService.getTypingStatus(widget.user.uid).listen((v) {
      if (mounted) setState(() => _partnerTyping = v);
    });
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _bubbleColor = Color(prefs.getInt('bubble_color_${widget.user.uid}') ?? 0xFF6C63FF);
      _wallpaperBase64 = prefs.getString('wallpaper_${widget.user.uid}');
    });
  }

  Future<void> _saveBubbleColor(Color c) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('bubble_color_${widget.user.uid}', c.value);
  }

  Future<void> _startRecording() async {
    final status = await _audioRecorder.hasPermission();
    if (!status) return;
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _audioRecorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
    setState(() {
      _isRecording = true;
      _recordingPath = path;
      _recordingSeconds = 0;
    });
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _recordingSeconds++);
    });
  }

  Future<void> _stopRecording() async {
    _recordingTimer?.cancel();
    final path = await _audioRecorder.stop();
    if (path == null) {
      setState(() => _isRecording = false);
      return;
    }
    setState(() {
      _isRecording = false;
      _isSendingVoice = true;
    });
    try {
      final file = File(path);
      final url = await context.read<ChatProvider>().uploadVoice(file);
      if (url != null) {
        await context.read<ChatProvider>().sendMessage(
          receiverId: widget.user.uid,
          text: '',
          type: MessageType.audio,
          fileUrl: url,
          replyToId: _replyToMessage?.id ?? '',
          replyToText: _replyToMessage?.text ?? '',
          replyToSender: _replyToMessage?.senderId ?? '',
          replyToImageUrl: _replyToMessage?.imageUrl ?? '',
          replyToType: _replyToMessage != null ? _replyToMessage!.type.name : '',
          forwardedFrom: '',
        );
        _replyToMessage = null;
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Voice upload failed'), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
    if (mounted) setState(() => _isSendingVoice = false);
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _messagesSub?.cancel();
    _clearedAtSub?.cancel();
    _typingSub?.cancel();
    _typingTimer?.cancel();
    _recordingTimer?.cancel();
    _audioRecorder.dispose();
    _chatService.updateTypingStatus(widget.user.uid, false);
    super.dispose();
  }

  void _onTextChanged(String v) {
    if (v.trim().isNotEmpty && !_isTyping) {
      _isTyping = true;
      _chatService.updateTypingStatus(widget.user.uid, true);
    }
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 1), () {
      if (_isTyping) {
        _isTyping = false;
        _chatService.updateTypingStatus(widget.user.uid, false);
      }
    });
    final cursorPos = _messageController.selection.baseOffset;
    if (cursorPos >= 0) _checkMention(v, cursorPos);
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
    if (_editingMessage != null) {
      context.read<ChatProvider>().editMessage(
        widget.user.uid, _editingMessage!.id, _messageController.text.trim(),
      );
      _messageController.clear();
      _editingMessage = null;
      setState(() {});
      return;
    }
    _doSend();
  }

  void _doSend() async {
    try {
      await context.read<ChatProvider>().sendMessage(
            receiverId: widget.user.uid,
            text: _messageController.text.trim(),
            replyToId: _replyToMessage?.id,
            replyToText: _replyToMessage?.text ?? '',
            replyToSender: _replyToMessage?.senderId == _currentUserId ? 'You' : widget.user.name,
            replyToImageUrl: _replyToMessage?.imageUrl ?? '',
            replyToType: _replyToMessage?.type.name,
          );
      _messageController.clear();
      _isTyping = false;
      _replyToMessage = null;
      _showEmoji = false;
      _chatService.updateTypingStatus(widget.user.uid, false);
      _scrollToBottom(animated: false);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', '')), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showAttachmentSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: _cardBg.withValues(alpha: 0.95),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 40, height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white54),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 2.2,
                      children: [
                        _attachmentItem(ctx, Icons.photo_library, 'Gallery', _primaryPurple, () { Navigator.pop(ctx); _sendImageFrom(ImageSource.gallery); }),
                        _attachmentItem(ctx, Icons.camera_alt, 'Camera', _secondaryCyan, () { Navigator.pop(ctx); _sendImageFrom(ImageSource.camera); }),
                        _attachmentItem(ctx, Icons.collections, 'Multiple', _accentGreen, () { Navigator.pop(ctx); _sendMultipleImages(); }),
                        _attachmentItem(ctx, Icons.videocam, 'Video', const Color(0xFFFF6B6B), () async {
                          Navigator.pop(ctx);
                          final video = await _chatService.pickVideo();
                          if (video == null) return;
                          final videoUrl = await _chatService.uploadVideo(video);
                          if (videoUrl != null) {
                            context.read<ChatProvider>().sendMessage(
                                  receiverId: widget.user.uid, text: '',
                                  type: MessageType.video, fileUrl: videoUrl,
                                  replyToId: _replyToMessage?.id,
                                  replyToText: _replyToMessage?.text ?? '',
                                  replyToSender: _replyToMessage?.senderId == _currentUserId ? 'You' : widget.user.name,
                                  replyToImageUrl: _replyToMessage?.imageUrl ?? '',
                                  replyToType: _replyToMessage?.type.name,
                                );
                            _replyToMessage = null; _scrollToBottom();
                          }
                        }),
                        _attachmentItem(ctx, Icons.location_on, 'Location', const Color(0xFFFFA726), () { Navigator.pop(ctx); _sendLocation(); }),
                        _attachmentItem(ctx, Icons.poll, 'Poll', const Color(0xFFAB47BC), () { Navigator.pop(ctx); _showPollDialog(); }),
                        _attachmentItem(ctx, Icons.description, 'Document', const Color(0xFF42A5F5), () {
                          Navigator.pop(ctx);
                        }),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _attachmentItem(BuildContext ctx, IconData icon, String label, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [color, color.withValues(alpha: 0.7)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Future<void> _sendLocation() async {
    try {
      final pos = await Geolocator.getCurrentPosition();
      if (pos != null) {
        context.read<ChatProvider>().sendLocation(
          receiverId: widget.user.uid, lat: pos.latitude, lng: pos.longitude,
        );
        _scrollToBottom();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not get location'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _sendMultipleImages() async {
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage();
    if (picked.isEmpty) return;
    final files = picked.map((p) => File(p.path)).toList();
    final urls = await _chatService.uploadMultipleImages(files);
    for (final url in urls) {
      if (url != null) {
        context.read<ChatProvider>().sendImage(
          receiverId: widget.user.uid, imageUrl: url,
        );
      }
    }
    _scrollToBottom();
  }

  Future<void> _sendImageFrom(ImageSource source) async {
    final image = await _chatService.pickImage(source: source);
    if (image == null) return;
    final imageUrl = await _chatService.uploadImage(image);
    if (imageUrl != null) {
      context.read<ChatProvider>().sendImage(
            receiverId: widget.user.uid, imageUrl: imageUrl,
            replyToId: _replyToMessage?.id,
            replyToText: _replyToMessage?.text ?? '',
            replyToSender: _replyToMessage?.senderId == _currentUserId ? 'You' : widget.user.name,
            replyToImageUrl: _replyToMessage?.imageUrl ?? '',
            replyToType: _replyToMessage?.type.name,
          );
      _replyToMessage = null; _scrollToBottom();
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to upload image')),
      );
    }
  }

  void _deleteForMe(ChatMessage msg) {
    context.read<ChatProvider>().deleteForMe(widget.user.uid, msg.id);
  }

  void _deleteForEveryone(ChatMessage msg) {
    context.read<ChatProvider>().deleteForEveryone(widget.user.uid, msg.id);
  }

  void _editMessage(ChatMessage msg) {
    _messageController.text = msg.text;
    _editingMessage = msg;
    setState(() {});
    _scrollToBottom();
  }

  void _forwardMessage(ChatMessage msg) {
    Navigator.pop(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Forward to'),
        content: SizedBox(
          width: double.maxFinite,
          child: Consumer<ChatProvider>(
            builder: (ctx, chatProvider, _) {
              final users = chatProvider.users.where((u) => u.uid != _currentUserId).toList();
              return ListView.builder(
                shrinkWrap: true,
                itemCount: users.length,
                itemBuilder: (ctx, i) {
                  return ListTile(
                    title: Text(users[i].name),
                    subtitle: Text(users[i].phoneNumber),
                    onTap: () {
                      Navigator.pop(ctx);
                      final forwardText = msg.text.isNotEmpty ? msg.text : (msg.type == MessageType.image ? 'Photo' : 'Forwarded message');
                      _chatService.sendMessage(
                        receiverId: users[i].uid, text: forwardText,
                        imageUrl: msg.imageUrl.isNotEmpty ? msg.imageUrl : null,
                        type: msg.type == MessageType.image ? MessageType.image : MessageType.text,
                        forwardedFrom: widget.user.name,
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Forwarded to ${users[i].name}'),
                            backgroundColor: const Color(0xFF25D366)),
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  void _showMessageActions(ChatMessage message) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: _cardBg.withValues(alpha: 0.95),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: SafeArea(
              child: Wrap(
                children: [
                  _bottomSheetTile(Icons.reply, 'Reply', () { Navigator.pop(ctx); setState(() => _replyToMessage = message); _scrollToBottom(); }),
                  _bottomSheetTile(Icons.forward, 'Forward', () { Navigator.pop(ctx); _forwardMessage(message); }),
                  if (message.senderId == _currentUserId && message.text.isNotEmpty)
                    _bottomSheetTile(Icons.edit, 'Edit', () { Navigator.pop(ctx); _editMessage(message); }),
                  _bottomSheetTile(Icons.delete_outline, 'Delete', () {
                    Navigator.pop(ctx);
                    if (message.senderId == _currentUserId) {
                      _deleteForEveryone(message);
                    } else {
                      _deleteForMe(message);
                    }
                  }, isDestructive: true),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomSheetTile(IconData icon, String label, VoidCallback onTap, {bool isDestructive = false}) {
    return ListTile(
      leading: Icon(icon, color: isDestructive ? Colors.redAccent : Colors.white70),
      title: Text(label, style: TextStyle(color: isDestructive ? Colors.redAccent : Colors.white)),
      onTap: onTap,
    );
  }

  void _showBubbleColorPicker() {
    final colors = [
      const Color(0xFF6C63FF), const Color(0xFF3F51B5), const Color(0xFF00E5FF),
      const Color(0xFF00FF88), const Color(0xFFFF6B6B), const Color(0xFFFFA726),
      const Color(0xFFAB47BC), const Color(0xFF42A5F5),
    ];
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [_cardBg, _cardBg.withValues(alpha: 0.95)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [_primaryPurple, _secondaryCyan],
                    ).createShader(bounds),
                    child: const Text('Bubble Color',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                  ),
                  const SizedBox(height: 20),
                  Wrap(spacing: 16, runSpacing: 16,
                    children: colors.map((c) => GestureDetector(
                      onTap: () { setState(() => _bubbleColor = c); _saveBubbleColor(c); Navigator.pop(ctx); },
                      child: Container(
                        width: 48, height: 48,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [c, c.withValues(alpha: 0.7)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          shape: BoxShape.circle,
                          border: _bubbleColor == c ? Border.all(color: Colors.white, width: 3) : null,
                          boxShadow: [
                            BoxShadow(
                              color: c.withValues(alpha: 0.4),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    )).toList(),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showDisappearDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [_cardBg, _cardBg.withValues(alpha: 0.95)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [_primaryPurple, _secondaryCyan],
                    ).createShader(bounds),
                    child: const Text('Disappearing Messages',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                  ),
                  const SizedBox(height: 16),
                  _disappearOption(ctx, 'Off', null),
                  _disappearOption(ctx, '24 hours', 24),
                  _disappearOption(ctx, '7 days', 168),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _disappearOption(BuildContext ctx, String label, int? value) {
    final selected = _disappearHours == value;
    return GestureDetector(
      onTap: () { setState(() => _disappearHours = value); _chatService.setDisappearingTimer(widget.user.uid, value); Navigator.pop(ctx); },
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? _primaryPurple.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? _primaryPurple : Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 20, height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: selected ? _primaryPurple : Colors.white38, width: 2),
                color: selected ? _primaryPurple : Colors.transparent,
              ),
              child: selected ? const Icon(Icons.check, size: 14, color: Colors.white) : null,
            ),
            const SizedBox(width: 12),
            Text(label, style: TextStyle(color: selected ? Colors.white : Colors.white70, fontSize: 15)),
          ],
        ),
      ),
    );
  }

  void _setWallpaper() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final base64 = base64Encode(bytes);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('wallpaper_${widget.user.uid}', base64);
    setState(() => _wallpaperBase64 = base64);
  }

  void _removeWallpaper() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('wallpaper_${widget.user.uid}');
    setState(() => _wallpaperBase64 = null);
  }

  void _showClearChatDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [_cardBg, _cardBg.withValues(alpha: 0.95)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.delete_sweep, size: 48, color: Colors.redAccent),
                  const SizedBox(height: 12),
                  const Text('Clear chat',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                  const SizedBox(height: 8),
                  Text('Delete all messages in this chat?',
                      style: TextStyle(color: Colors.white60, fontSize: 14)),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => Navigator.pop(ctx),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Center(child: Text('Cancel', style: TextStyle(color: Colors.white70))),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: () { Navigator.pop(ctx); context.read<ChatProvider>().clearChat(widget.user.uid); },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Colors.redAccent, Color(0xFFD32F2F)],
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Center(child: Text('Clear', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
                          ),
                        ),
                      ),
                    ],
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showPollDialog() {
    final questionCtrl = TextEditingController();
    final optionsCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [_cardBg, _cardBg.withValues(alpha: 0.95)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [_primaryPurple, _secondaryCyan],
                    ).createShader(bounds),
                    child: const Text('Create Poll',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: questionCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Question',
                      labelStyle: const TextStyle(color: Colors.white54),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _primaryPurple),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: optionsCtrl,
                    style: const TextStyle(color: Colors.white),
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'Options (one per line)',
                      labelStyle: const TextStyle(color: Colors.white54),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _primaryPurple),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => Navigator.pop(ctx),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Center(child: Text('Cancel', style: TextStyle(color: Colors.white70))),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            if (questionCtrl.text.trim().isEmpty || optionsCtrl.text.trim().isEmpty) return;
                            final options = optionsCtrl.text
                                .split('\n')
                                .map((e) => e.trim())
                                .where((e) => e.isNotEmpty)
                                .toList();
                            if (options.length < 2) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('At least 2 options required')),
                              );
                              return;
                            }
                            Navigator.pop(ctx);
                            context.read<ChatProvider>().sendPoll(
                              receiverId: widget.user.uid,
                              question: questionCtrl.text.trim(),
                              options: options,
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [_primaryPurple, _secondaryCyan],
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Center(child: Text('Send Poll', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
                          ),
                        ),
                      ),
                    ],
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;
    final isLandscape = size.width > size.height;
    final chatProvider = context.watch<ChatProvider>();
    var messages = chatProvider.messages;
    if (_clearedAt != null) {
      messages = messages.where((m) => m.timestamp.isAfter(_clearedAt!)).toList();
    }

    if (_searchQuery.isNotEmpty) {
      messages = messages.where((m) =>
          m.text.toLowerCase().contains(_searchQuery.toLowerCase())).toList();
    }

    if (messages.isNotEmpty) {
      final isNew = messages.length != _prevMsgCount;
      final atBottom = _scrollController.hasClients && _scrollController.offset < 100;
      if (isNew && (_prevMsgCount == 0 || atBottom)) _scrollToBottom(animated: _prevMsgCount > 0);
    }
    _prevMsgCount = messages.length;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: _isSearching ? _buildSearchBar(isDark) : _buildAppBar(size, isDark, isLandscape),
      body: Container(
        decoration: BoxDecoration(
          image: _wallpaperBase64 != null
              ? DecorationImage(
                  image: MemoryImage(base64Decode(_wallpaperBase64!)),
                  fit: BoxFit.cover, opacity: 0.3)
              : null,
          gradient: _wallpaperBase64 == null
              ? LinearGradient(
                  begin: Alignment.topLeft, end: Alignment.bottomRight,
                  colors: [
                    const Color(0xFF0D0D1A),
                    const Color(0xFF1A0A2E),
                    const Color(0xFF0A1628),
                  ])
              : null,
        ),
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: messages.isEmpty && !_partnerTyping
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: _cardBg.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: BackdropFilter(
                                  filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                                  child: Icon(Icons.chat_bubble_outline, size: 48,
                                      color: Colors.white.withValues(alpha: 0.2)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            ShaderMask(
                              shaderCallback: (bounds) => const LinearGradient(
                                colors: [_primaryPurple, _secondaryCyan],
                              ).createShader(bounds),
                              child: Text(
                                'Say hello to ${widget.user.name}!',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: isLandscape ? 14 : 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: EdgeInsets.only(
                          left: isLandscape ? 6 : 12,
                          right: isLandscape ? 6 : 12,
                          top: isLandscape ? 6 : 12,
                          bottom: 8,
                        ),
                        itemCount: messages.length,
                        reverse: true,
                        itemBuilder: (context, index) {
                          final message = messages[index];
                          final isMe = message.senderId == _currentUserId;
                          final showDateSep = index == messages.length - 1 ||
                              messages[index].timestamp.day != messages[index + 1].timestamp.day ||
                              messages[index].timestamp.month != messages[index + 1].timestamp.month ||
                              messages[index].timestamp.year != messages[index + 1].timestamp.year;
                          final sender = context.read<ChatProvider>().users
                              .firstWhere((u) => u.uid == message.senderId,
                                  orElse: () => ChatUser(uid: '', name: ''));
                          final senderPhoto = sender.uid.isNotEmpty ? sender.photoURL : null;
                          return Column(
                            children: [
                              if (showDateSep)
                                _buildDateSeparator(message.timestamp, isDark),
                              ChatBubble(
                                message: message,
                                isMe: isMe,
                                senderPhotoURL: isMe ? null : senderPhoto,
                                bubbleColor: _bubbleColor,
                                currentUserId: _currentUserId,
                                onReply: () => setState(() => _replyToMessage = message),
                                onForward: () => _forwardMessage(message),
                                onDelete: () => _deleteForMe(message),
                                onEdit: () => _editMessage(message),
                                onVote: (idx) => context.read<ChatProvider>().votePoll(
                                  receiverId: widget.user.uid,
                                  messageId: message.id,
                                  optionIndex: idx,
                                ),
                                onReact: (emoji) async {
                                  await context.read<ChatProvider>().toggleReaction(
                                    receiverId: widget.user.uid,
                                    messageId: message.id,
                                    emoji: emoji,
                                  );
                                },
                              ),
                            ],
                          );
                        },
                      ),
              ),
              if (_partnerTyping)
                Padding(
                  padding: EdgeInsets.only(left: 16, bottom: isLandscape ? 2 : 4),
                  child: Row(
                    children: [
                      SizedBox(width: isLandscape ? 12 : 16, height: isLandscape ? 12 : 16,
                          child: const CircularProgressIndicator(strokeWidth: 2, color: _secondaryCyan)),
                      const SizedBox(width: 8),
                      ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          colors: [_primaryPurple, _secondaryCyan],
                        ).createShader(bounds),
                        child: Text('${widget.user.name} is typing...',
                            style: TextStyle(fontSize: isLandscape ? 11 : 12,
                                color: Colors.white,
                                fontStyle: FontStyle.italic)),
                      ),
                    ],
                  ),
                ),
              if (_replyToMessage != null) _buildReplyBar(isDark, isLandscape),
              if (_showEmoji) EmojiPicker(
                onEmojiSelected: (e) {
                  _messageController.text += e;
                  _messageController.selection = TextSelection.fromPosition(
                    TextPosition(offset: _messageController.text.length));
                  setState(() {});
                },
              ),
              if (_showMention)
                Container(
                  constraints: const BoxConstraints(maxHeight: 150),
                  decoration: BoxDecoration(
                    color: _cardBg.withValues(alpha: 0.95),
                    border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.06))),
                  ),
                  child: ListView(
                    shrinkWrap: true,
                    children: chatProvider.users
                        .where((u) => u.uid != _currentUserId)
                        .where((u) => u.name.toLowerCase().contains(_mentionQuery.toLowerCase()))
                        .map((u) => ListTile(
                          dense: true,
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundImage: u.photoURL.isNotEmpty ? ChatService.imageProvider(u.photoURL) : null,
                            child: u.photoURL.isEmpty ? const Icon(Icons.person, size: 16) : null,
                          ),
                          title: Text(u.name, style: const TextStyle(fontSize: 14, color: Colors.white)),
                          onTap: () => _insertMention(u),
                        ))
                        .toList(),
                  ),
                ),
              _buildMessageInput(size, isDark, isLandscape),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateSeparator(DateTime timestamp, bool isDark) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final msgDate = DateTime(timestamp.year, timestamp.month, timestamp.day);
    String dateText;
    if (msgDate == todayStart) {
      dateText = 'Today';
    } else if (msgDate == todayStart.subtract(const Duration(days: 1))) {
      dateText = 'Yesterday';
    } else {
      dateText = DateFormat('MMM dd, yyyy').format(timestamp);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          decoration: BoxDecoration(
            color: _cardBg.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
              child: Text(
                dateText,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.7),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildSearchBar(bool isDark) {
    return AppBar(
      backgroundColor: _cardBg.withValues(alpha: 0.95),
      elevation: 0,
      flexibleSpace: ClipRRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(color: Colors.transparent),
        ),
      ),
      leading: IconButton(
        icon: const Icon(Icons.arrow_back, color: Colors.white),
        onPressed: () { setState(() { _isSearching = false; _searchQuery = ''; _searchController.clear(); }); },
      ),
      title: TextField(
        controller: _searchController,
        autofocus: true,
        decoration: InputDecoration(
          hintText: 'Search messages...',
          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.4)),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
        style: const TextStyle(color: Colors.white),
        onChanged: (v) => setState(() => _searchQuery = v),
      ),
      actions: [
        if (_searchQuery.isNotEmpty)
          IconButton(
            icon: Icon(Icons.clear, color: Colors.white.withValues(alpha: 0.6)),
            onPressed: () { setState(() { _searchQuery = ''; _searchController.clear(); }); },
          ),
      ],
    );
  }

  PreferredSizeWidget _buildAppBar(Size size, bool isDark, bool isLandscape) {
    return AppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      toolbarHeight: isLandscape ? 48 : null,
      flexibleSpace: ClipRRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  _darkBg.withValues(alpha: 0.7),
                  _darkBg.withValues(alpha: 0.3),
                ],
              ),
            ),
          ),
        ),
      ),
      leading: IconButton(
        icon: const Icon(Icons.arrow_back, color: Colors.white),
        onPressed: () => Navigator.pop(context),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.search, color: Colors.white70),
          onPressed: () => setState(() => _isSearching = true),
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, color: Colors.white70),
          onSelected: (value) {
            if (value == 'color') _showBubbleColorPicker();
            else if (value == 'wallpaper') _setWallpaper();
            else if (value == 'remove_wall') _removeWallpaper();
            else if (value == 'disappear') _showDisappearDialog();
            else if (value == 'block') {
              context.read<ChatProvider>().blockUser(widget.user.uid);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('User blocked'), backgroundColor: Colors.red));
            } else if (value == 'unblock') {
              context.read<ChatProvider>().unblockUser(widget.user.uid);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('User unblocked'), backgroundColor: Color(0xFF25D366)));
            } else if (value == 'pin') {
              _isPinned = !_isPinned;
              context.read<ChatProvider>().togglePinChat(widget.user.uid, true);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Chat pinned'), backgroundColor: const Color(0xFF25D366)));
            } else if (value == 'unpin') {
              _isPinned = false;
              context.read<ChatProvider>().togglePinChat(widget.user.uid, false);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Chat unpinned'), backgroundColor: const Color(0xFF25D366)));
            } else if (value == 'mute') {
              _isMuted = true;
              context.read<ChatProvider>().toggleMuteChat(widget.user.uid, true);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Notifications muted'), backgroundColor: const Color(0xFF25D366)));
            } else if (value == 'unmute') {
              _isMuted = false;
              context.read<ChatProvider>().toggleMuteChat(widget.user.uid, false);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Notifications unmuted'), backgroundColor: const Color(0xFF25D366)));
            } else if (value == 'clear') _showClearChatDialog();
          },
          itemBuilder: (_) => [
            if (!_isPinned)
              const PopupMenuItem(value: 'pin', child: Text('Pin chat')),
            if (_isPinned)
              const PopupMenuItem(value: 'unpin', child: Text('Unpin chat')),
            if (!_isMuted)
              const PopupMenuItem(value: 'mute', child: Text('Mute notifications')),
            if (_isMuted)
              const PopupMenuItem(value: 'unmute', child: Text('Unmute notifications')),
            const PopupMenuItem(value: 'color', child: Text('Bubble color')),
            const PopupMenuItem(value: 'wallpaper', child: Text('Set wallpaper')),
            if (_wallpaperBase64 != null)
              const PopupMenuItem(value: 'remove_wall', child: Text('Remove wallpaper')),
            const PopupMenuItem(value: 'disappear', child: Text('Disappearing messages')),
            const PopupMenuItem(value: 'block', child: Text('Block user')),
            const PopupMenuItem(value: 'unblock', child: Text('Unblock user')),
            const PopupMenuItem(value: 'clear', child: Text('Clear chat')),
          ],
        ),
      ],
      title: Row(
        children: [
          CircleAvatar(
            radius: isLandscape ? 14 : size.width * 0.045,
            backgroundImage: widget.user.photoURL.isNotEmpty
                ? ChatService.imageProvider(widget.user.photoURL) : null,
            child: widget.user.photoURL.isEmpty
                ? const Icon(Icons.person, color: Colors.white) : null,
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.user.name.isNotEmpty ? widget.user.name : widget.user.phoneNumber,
                  style: TextStyle(fontSize: isLandscape ? 14 : size.width * 0.04, color: Colors.white),
                  overflow: TextOverflow.ellipsis,
                ),
                if (_partnerTyping)
                  ShaderMask(
                    shaderCallback: (bounds) => const LinearGradient(
                      colors: [_primaryPurple, _secondaryCyan],
                    ).createShader(bounds),
                    child: Text('typing...',
                        style: TextStyle(fontSize: isLandscape ? 11 : size.width * 0.03,
                            color: Colors.white, fontStyle: FontStyle.italic)),
                  )
                else
                  Text(
                    widget.user.isOnline ? 'Online'
                        : 'Last seen ${_formatLastSeen(widget.user.lastSeen)}',
                    style: TextStyle(fontSize: isLandscape ? 11 : size.width * 0.03,
                        color: Colors.white54),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReplyBar(bool isDark, bool isLandscape) {
    final msg = _replyToMessage!;
    final replySender = msg.senderId == _currentUserId ? 'You' : widget.user.name;
    return Container(
      padding: EdgeInsets.all(isLandscape ? 6 : 10),
      decoration: BoxDecoration(
        color: _cardBg.withValues(alpha: 0.9),
        border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.06))),
      ),
      child: ClipRRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Row(
            children: [
              Container(
                width: 3, height: 36,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [_primaryPurple, _secondaryCyan],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
                margin: const EdgeInsets.only(right: 8),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
                  children: [
                    ShaderMask(
                      shaderCallback: (bounds) => const LinearGradient(
                        colors: [_primaryPurple, _secondaryCyan],
                      ).createShader(bounds),
                      child: Text(replySender,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
                    ),
                    if (msg.imageUrl.isNotEmpty)
                      const Row(children: [Icon(Icons.image, size: 14, color: Colors.white54), SizedBox(width: 4),
                        Flexible(child: Text('Photo', style: TextStyle(fontSize: 13, color: Colors.white60), maxLines: 1, overflow: TextOverflow.ellipsis))])
                    else
                      Text(msg.text, style: const TextStyle(fontSize: 13, color: Colors.white54),
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 18, color: Colors.white54),
                onPressed: () => setState(() => _replyToMessage = null),
                padding: EdgeInsets.zero, constraints: const BoxConstraints(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessageInput(Size size, bool isDark, bool isLandscape) {
    final hasText = _messageController.text.trim().isNotEmpty;
    return Container(
      padding: EdgeInsets.all(isLandscape ? 6 : size.width * 0.03),
      decoration: BoxDecoration(
        color: _cardBg.withValues(alpha: 0.85),
        border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.06))),
      ),
      child: ClipRRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_editingMessage != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  margin: const EdgeInsets.only(bottom: 4),
                  decoration: BoxDecoration(
                    color: _primaryPurple.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _primaryPurple.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.edit, size: 14, color: _primaryPurple),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('Editing message', style: TextStyle(fontSize: 12, color: _primaryPurple))),
                      GestureDetector(
                        onTap: () { setState(() { _editingMessage = null; _messageController.clear(); }); },
                        child: const Icon(Icons.close, size: 16, color: _primaryPurple),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.emoji_emotions,
                        color: _showEmoji ? _secondaryCyan : Colors.white54),
                    onPressed: () => setState(() => _showEmoji = !_showEmoji),
                  ),
                  IconButton(
                    icon: const Icon(Icons.attach_file, color: Colors.white54),
                    onPressed: _showAttachmentSheet,
                  ),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(25),
                        border: Border.all(
                          color: hasText
                              ? _primaryPurple.withValues(alpha: 0.5)
                              : Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      child: TextField(
                        controller: _messageController,
                        onChanged: (v) { _onTextChanged(v); setState(() {}); },
                        decoration: InputDecoration(
                          hintText: _editingMessage != null ? 'Edit message' : 'Type a message',
                          hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.3)),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: isLandscape ? 8 : 12),
                        ),
                        style: TextStyle(fontSize: isLandscape ? 14 : 16, color: Colors.white),
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _sendMessage(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (_isRecording)
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('${_recordingSeconds}s',
                          style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
                      const SizedBox(width: 4),
                      Container(
                        width: 8, height: 8,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle, color: Colors.redAccent,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [Colors.redAccent, Colors.orange],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.stop, color: Colors.white, size: 20),
                          onPressed: _isSendingVoice ? null : _stopRecording,
                        ),
                      ),
                    ])
                  else
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: hasText
                            ? const LinearGradient(
                                colors: [_primaryPurple, _secondaryCyan],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              )
                            : null,
                        color: hasText ? null : Colors.white.withValues(alpha: 0.1),
                      ),
                      child: IconButton(
                        icon: Icon(
                          _editingMessage != null
                              ? Icons.check
                              : hasText
                                  ? Icons.send
                                  : Icons.mic,
                          color: hasText || _editingMessage != null
                              ? Colors.white
                              : Colors.white54,
                          size: 20,
                        ),
                        onPressed: _editingMessage != null
                            ? _sendMessage
                            : hasText
                                ? _sendMessage
                                : _startRecording,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _checkMention(String text, int cursorPos) {
    if (cursorPos <= 0) { setState(() => _showMention = false); return; }
    final beforeCursor = text.substring(0, cursorPos);
    final atIndex = beforeCursor.lastIndexOf('@');
    if (atIndex >= 0 && (atIndex == 0 || beforeCursor[atIndex - 1] == ' ')) {
      final query = beforeCursor.substring(atIndex + 1);
      if (!query.contains(' ')) {
        setState(() { _showMention = true; _mentionQuery = query; _mentionIndex = atIndex; });
        return;
      }
    }
    setState(() => _showMention = false);
  }

  void _insertMention(ChatUser user) {
    final text = _messageController.text;
    final before = text.substring(0, _mentionIndex);
    final after = text.substring(_mentionIndex + _mentionQuery.length + 1);
    _messageController.text = '${before}@${user.name} $after';
    _messageController.selection = TextSelection.collapsed(offset: _messageController.text.length);
    setState(() => _showMention = false);
  }

  String _formatLastSeen(DateTime lastSeen) {
    final now = DateTime.now();
    final diff = now.difference(lastSeen);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes}m ago';
    if (diff.inDays < 1) return '${diff.inHours}h ago';
    return DateFormat('dd/MM/yy').format(lastSeen);
  }
}
