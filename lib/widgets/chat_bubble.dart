import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:http/http.dart' as http;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import '../models/message_model.dart';
import '../screens/image_viewer_screen.dart';

const List<String> _reactionEmojis = ['👍', '❤️', '😂', '😮', '😢', '🙏'];
const Color _primaryPurple = Color(0xFF6C63FF);
const Color _secondaryCyan = Color(0xFF00E5FF);
const Color _cardBg = Color(0xFF1A1A2E);

class ChatBubble extends StatefulWidget {
  final ChatMessage message;
  final bool isMe;
  final String? senderName;
  final String? senderPhotoURL;
  final VoidCallback? onReply;
  final VoidCallback? onForward;
  final VoidCallback? onDelete;
  final VoidCallback? onEdit;
  final void Function(String emoji)? onReact;
  final void Function(int optionIndex)? onVote;
  final Color? bubbleColor;
  final String? currentUserId;

  const ChatBubble({
    super.key,
    required this.message,
    required this.isMe,
    this.senderName,
    this.senderPhotoURL,
    this.onReply,
    this.onForward,
    this.onDelete,
    this.onEdit,
    this.onReact,
    this.onVote,
    this.bubbleColor,
    this.currentUserId,
  });

  @override
  State<ChatBubble> createState() => _ChatBubbleState();
}

class _ChatBubbleState extends State<ChatBubble> {
  bool _showReactionBar = false;
  Timer? _reactionTimer;
  Map<String, dynamic>? _linkPreview;
  bool _loadingPreview = false;
  final _audioPlayer = AudioPlayer();
  bool _isPlaying = false;
  double _playProgress = 0.0;
  Duration? _audioDuration;

  @override
  void initState() {
    super.initState();
    _audioPlayer.onPositionChanged.listen((p) {
      if (_audioDuration != null && mounted) {
        setState(() => _playProgress = p.inMilliseconds / _audioDuration!.inMilliseconds);
      }
    });
    _audioPlayer.onDurationChanged.listen((d) {
      if (mounted) setState(() => _audioDuration = d);
    });
    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() { _isPlaying = false; _playProgress = 0.0; });
    });
    _audioPlayer.onPlayerStateChanged.listen((s) {
      if (mounted) setState(() => _isPlaying = s == PlayerState.playing);
    });
    final url = _extractUrl(widget.message.text);
    if (url != null) _fetchLinkPreview(url);
  }

  @override
  void dispose() {
    _reactionTimer?.cancel();
    _audioPlayer.dispose();
    super.dispose();
  }

  void _handleLongPress() {
    setState(() => _showReactionBar = !_showReactionBar);
    if (_showReactionBar) {
      _reactionTimer?.cancel();
      _reactionTimer = Timer(const Duration(seconds: 6), () {
        if (mounted) setState(() => _showReactionBar = false);
      });
    }
  }

  void _handleReact(String emoji) {
    widget.onReact?.call(emoji);
    setState(() => _showReactionBar = false);
    _reactionTimer?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;

    if (widget.message.isDeleted) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text('This message was deleted',
              style: TextStyle(fontSize: 12, color: isDark ? Colors.white38 : Colors.black38, fontStyle: FontStyle.italic)),
        ),
      );
    }

    final useCustomColor = widget.bubbleColor != null;

    return Column(
      crossAxisAlignment: widget.isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Align(
          alignment: widget.isMe ? Alignment.centerRight : Alignment.centerLeft,
          child: GestureDetector(
            onLongPress: _handleLongPress,
            onHorizontalDragEnd: (details) {
              if (details.primaryVelocity != null && details.primaryVelocity!.abs() > 200) {
                widget.onReply?.call();
              }
            },
            child: Container(
              constraints: BoxConstraints(maxWidth: size.width * 0.82),
              margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                gradient: useCustomColor
                    ? null
                    : (widget.isMe
                        ? const LinearGradient(
                            colors: [Color(0xFF6C63FF), Color(0xFF3F51B5)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null),
                color: useCustomColor
                    ? widget.bubbleColor
                    : (widget.isMe
                        ? null
                        : (isDark
                            ? _cardBg.withValues(alpha: 0.75)
                            : Colors.white.withValues(alpha: 0.85))),
                borderRadius: BorderRadius.circular(16).copyWith(
                  bottomRight: widget.isMe ? const Radius.circular(4) : const Radius.circular(16),
                  bottomLeft: widget.isMe ? const Radius.circular(16) : const Radius.circular(4),
                ),
                border: !useCustomColor && !widget.isMe
                    ? Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.white.withValues(alpha: 0.3),
                        width: 1,
                      )
                    : null,
                boxShadow: [
                  BoxShadow(
                    color: widget.isMe
                        ? _primaryPurple.withValues(alpha: 0.25)
                        : Colors.black.withValues(alpha: 0.1),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16).copyWith(
                  bottomRight: widget.isMe ? const Radius.circular(4) : const Radius.circular(16),
                  bottomLeft: widget.isMe ? const Radius.circular(16) : const Radius.circular(4),
                ),
                child: (!useCustomColor && !widget.isMe)
                    ? BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: _buildBubbleContent(isDark),
                      )
                    : _buildBubbleContent(isDark),
              ),
            ),
          ),
        ),
        if (_showReactionBar && widget.onReact != null)
          Padding(
            padding: EdgeInsets.only(
              right: widget.isMe ? 12 : 0,
              left: widget.isMe ? 0 : 12,
              bottom: 4,
            ),
            child: _buildReactionBar(isDark),
          ),
      ],
    );
  }

  Widget _buildBubbleContent(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.message.replyToId.isNotEmpty)
          _buildReplyPreview(isDark),
        if (widget.message.forwardedFrom.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Icon(Icons.forward, size: 14,
                    color: widget.isMe ? Colors.white60 : Colors.white54),
                const SizedBox(width: 4),
                Text('Forwarded from ${widget.message.forwardedFrom}',
                    style: TextStyle(fontSize: 11,
                        color: widget.isMe ? Colors.white60 : Colors.white54,
                        fontStyle: FontStyle.italic)),
              ],
            ),
          ),
        if (widget.senderName != null && !widget.isMe)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(widget.senderName!,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: _secondaryCyan)),
          ),
        if (widget.message.type == MessageType.image)
          _buildImage(context)
        else if (widget.message.type == MessageType.video)
          _buildVideo(context)
        else if (widget.message.type == MessageType.file)
          _buildFile(context)
        else if (widget.message.type == MessageType.audio)
          _buildVoice(context)
        else if (widget.message.type == MessageType.poll)
          _buildPoll(context)
        else if (widget.message.lat != null && widget.message.lng != null)
          _buildLocation(context)
        else
          _buildText(context),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.message.isEdited)
              Text('edited ', style: TextStyle(fontSize: 10,
                  color: widget.isMe ? Colors.white38 : Colors.white38,
                  fontStyle: FontStyle.italic)),
            Text(
              DateFormat('HH:mm').format(widget.message.timestamp),
              style: TextStyle(fontSize: 11,
                  color: widget.isMe
                      ? Colors.white60
                      : Colors.white38),
            ),
            const SizedBox(width: 4),
            if (widget.isMe) _buildStatusIcon(),
          ],
        ),
        if (widget.message.reactions.isNotEmpty) _buildReactions(isDark),
      ],
    );
  }

  Widget _buildReactionBar(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? _cardBg.withValues(alpha: 0.9)
            : Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: _reactionEmojis.map((emoji) {
              final isSelected = widget.message.reactions.containsValue(emoji) &&
                  widget.message.reactions[widget.currentUserId] == emoji;
              return GestureDetector(
                onTap: () => _handleReact(emoji),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? _primaryPurple.withValues(alpha: 0.3)
                        : null,
                    shape: BoxShape.circle,
                    border: isSelected
                        ? Border.all(color: _primaryPurple, width: 1.5)
                        : null,
                  ),
                  child: Text(emoji, style: const TextStyle(fontSize: 20)),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildReactions(bool isDark) {
    final grouped = <String, int>{};
    for (final e in widget.message.reactions.values) {
      grouped[e] = (grouped[e] ?? 0) + 1;
    }
    if (grouped.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: grouped.entries.map((e) {
          return Padding(
            padding: const EdgeInsets.only(right: 2),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: widget.isMe
                    ? Colors.white.withValues(alpha: 0.15)
                    : (isDark ? Colors.white.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.08)),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: widget.isMe
                      ? Colors.white.withValues(alpha: 0.2)
                      : Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(e.key, style: const TextStyle(fontSize: 13)),
                  if (e.value > 1)
                    Padding(
                      padding: const EdgeInsets.only(left: 2),
                      child: Text('${e.value}',
                          style: TextStyle(fontSize: 11,
                              color: widget.isMe ? Colors.white70 : Colors.white60)),
                    ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildReplyPreview(bool isDark) {
    final accentColor = widget.isMe
        ? _secondaryCyan
        : _primaryPurple;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: widget.isMe
            ? Colors.white.withValues(alpha: 0.12)
            : (isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06)),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: accentColor, width: 3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(widget.message.replyToSender.isNotEmpty ? widget.message.replyToSender : 'Reply',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: accentColor)),
        const SizedBox(height: 2),
        if (widget.message.replyToImageUrl.isNotEmpty)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.image, size: 14, color: widget.isMe ? Colors.white54 : Colors.white54),
            const SizedBox(width: 4),
            Flexible(child: Text('Photo',
                style: TextStyle(fontSize: 12, color: widget.isMe ? Colors.white70 : Colors.white60),
                maxLines: 1, overflow: TextOverflow.ellipsis)),
          ])
        else
          Text(widget.message.replyToText,
              style: TextStyle(fontSize: 12, color: widget.isMe ? Colors.white70 : Colors.white60),
              maxLines: 2, overflow: TextOverflow.ellipsis),
      ]),
    );
  }

  Widget _buildImage(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;
    final url = widget.message.imageUrl;
    Widget image;
    if (url.startsWith('data:')) {
      image = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.memory(base64Decode(url.split(',')[1]),
            width: size.width * 0.55, height: size.width * 0.45,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _buildPlaceholder(isDark, 'Image')),
      );
    } else {
      image = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(url,
            width: size.width * 0.55, height: size.width * 0.45,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _buildPlaceholder(isDark, 'Image'),
            loadingBuilder: (_, child, progress) {
              if (progress == null) return child;
              return Container(
                  width: size.width * 0.55, height: size.width * 0.45,
                  color: isDark ? Colors.white12 : Colors.black12,
                  child: const Center(child: CircularProgressIndicator(strokeWidth: 2, color: _primaryPurple)));
            }),
      );
    }
    return GestureDetector(
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => ImageViewerScreen(imageUrl: url))),
      child: Stack(
        children: [
          image,
          if (widget.message.type == MessageType.video)
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Center(
                  child: Icon(Icons.play_circle_fill, size: 48, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVideo(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;
    final videoUrl = widget.message.fileUrl;
    final thumbUrl = widget.message.imageUrl.isNotEmpty ? widget.message.imageUrl : null;

    Widget displayWidget;
    if (thumbUrl != null) {
      displayWidget = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: (thumbUrl.startsWith('data:'))
            ? Image.memory(base64Decode(thumbUrl.split(',')[1]),
                width: size.width * 0.55, height: size.width * 0.35,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _buildVideoPlaceholder(isDark, size))
            : Image.network(thumbUrl,
                width: size.width * 0.55, height: size.width * 0.35,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _buildVideoPlaceholder(isDark, size)),
      );
    } else {
      displayWidget = _buildVideoPlaceholder(isDark, size);
    }

    return GestureDetector(
      onTap: () async {
        if (videoUrl.isEmpty) return;
        try {
          final dir = await getTemporaryDirectory();
          final ext = videoUrl.contains('video/mp4') || !videoUrl.startsWith('data:') ? 'mp4' : 'mp4';
          final file = File('${dir.path}/video_${DateTime.now().millisecondsSinceEpoch}.$ext');
          if (videoUrl.startsWith('data:')) {
            await file.writeAsBytes(base64Decode(videoUrl.split(',')[1]));
          } else {
            final response = await http.get(Uri.parse(videoUrl));
            await file.writeAsBytes(response.bodyBytes);
          }
          final result = await OpenFilex.open(file.path);
          if (result.type != ResultType.done && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Could not open video')),
            );
          }
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Could not open video')),
            );
          }
        }
      },
      child: Stack(
        children: [
          displayWidget,
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Center(
                child: Icon(Icons.play_circle_fill, size: 48, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoPlaceholder(bool isDark, Size size) {
    return Container(
      width: size.width * 0.55, height: size.width * 0.35,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF1A1A2E), const Color(0xFF2D2D44)]
              : [Colors.grey.shade200, Colors.grey.shade300],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.videocam, size: 32, color: isDark ? Colors.white38 : Colors.black38),
        const SizedBox(height: 4),
        Text('Video', style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)),
      ]),
    );
  }

  Widget _buildFile(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fileName = widget.message.fileName.isNotEmpty ? widget.message.fileName : 'File';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: widget.isMe
            ? Colors.white.withValues(alpha: 0.1)
            : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04)),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: widget.isMe
              ? Colors.white.withValues(alpha: 0.15)
              : Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _primaryPurple.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Icon(Icons.insert_drive_file, color: _primaryPurple, size: 20),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(fileName,
                  style: TextStyle(color: widget.isMe ? Colors.white : Colors.white, fontWeight: FontWeight.w500),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              Text('File', style: TextStyle(fontSize: 11, color: widget.isMe ? Colors.white54 : Colors.white38)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Icon(Icons.download, size: 18, color: widget.isMe ? Colors.white : _primaryPurple),
      ]),
    );
  }

  Widget _buildVoice(BuildContext context) {
    final audioUrl = widget.message.fileUrl;
    return Padding(
      padding: EdgeInsets.only(
        left: widget.isMe ? 0 : 4,
        right: widget.isMe ? 4 : 0,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!widget.isMe && widget.senderPhotoURL != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: CircleAvatar(
                radius: 16,
                backgroundImage: widget.senderPhotoURL!.startsWith('data:')
                    ? MemoryImage(base64Decode(widget.senderPhotoURL!.split(',')[1]))
                    : NetworkImage(widget.senderPhotoURL!) as ImageProvider,
                onBackgroundImageError: (_, __) {},
              ),
            ),
          GestureDetector(
            onTap: () async {
              if (audioUrl.isEmpty) return;
              if (_isPlaying) {
                await _audioPlayer.pause();
              } else {
                if (_playProgress > 0 && _playProgress < 1.0) {
                  await _audioPlayer.resume();
                } else {
                  await _audioPlayer.stop();
                  final src = audioUrl.startsWith('data:')
                      ? BytesSource(base64Decode(audioUrl.split(',')[1]))
                      : UrlSource(audioUrl);
                  await _audioPlayer.play(src);
                }
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              constraints: const BoxConstraints(minWidth: 180, maxWidth: 260),
              decoration: BoxDecoration(
                color: widget.isMe
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36, height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: _isPlaying
                          ? const LinearGradient(colors: [Color(0xFF00E5FF), Color(0xFF6C63FF)])
                          : const LinearGradient(colors: [Color(0xFF6C63FF), Color(0xFF00E5FF)]),
                    ),
                    child: Icon(
                      _isPlaying ? Icons.pause : Icons.play_arrow,
                      color: Colors.white, size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: Container(
                            height: 3,
                            child: LinearProgressIndicator(
                              value: _playProgress,
                              backgroundColor: Colors.white12,
                              color: const Color(0xFF00E5FF),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              _formatDuration(_audioDuration),
                              style: TextStyle(
                                fontSize: 11,
                                color: widget.isMe ? Colors.white60 : Colors.white38,
                              ),
                            ),
                            const Spacer(),
                            Icon(Icons.mic, size: 14,
                                color: widget.isMe ? Colors.white38 : Colors.white24),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.isMe && widget.senderPhotoURL != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: CircleAvatar(
                radius: 16,
                backgroundImage: widget.senderPhotoURL!.startsWith('data:')
                    ? MemoryImage(base64Decode(widget.senderPhotoURL!.split(',')[1]))
                    : NetworkImage(widget.senderPhotoURL!) as ImageProvider,
                onBackgroundImageError: (_, __) {},
              ),
            ),
        ],
      ),
    );
  }

  String _formatDuration(Duration? d) {
    if (d == null && _audioDuration == null) return '0:00';
    final duration = d ?? _audioDuration!;
    final twoDigits = (n) => n.toString().padLeft(2, '0');
    final minutes = duration.inMinutes.remainder(60);
    final seconds = duration.inSeconds.remainder(60);
    return '${twoDigits(minutes)}:${twoDigits(seconds)}';
  }

  Widget _buildLocation(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: () async {
        final uri = Uri.parse('https://www.google.com/maps?q=${widget.message.lat},${widget.message.lng}');
        if (await canLaunchUrl(uri)) await launchUrl(uri);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: widget.isMe
              ? Colors.white.withValues(alpha: 0.1)
              : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: widget.isMe
                ? Colors.white.withValues(alpha: 0.15)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF00E5FF).withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.location_on, color: Color(0xFF00E5FF), size: 20),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Location',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500,
                      color: widget.isMe ? Colors.white : Colors.white)),
              Text('${widget.message.lat?.toStringAsFixed(4)}, ${widget.message.lng?.toStringAsFixed(4)}',
                  style: TextStyle(fontSize: 11, color: widget.isMe ? Colors.white54 : Colors.white38)),
            ],
          ),
        ]),
      ),
    );
  }

  Widget _buildText(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final url = _extractUrl(widget.message.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.message.text,
            style: const TextStyle(fontSize: 15, color: Colors.white)),
        if (url != null) ...[
          const SizedBox(height: 4),
          if (_loadingPreview)
            const Padding(
              padding: EdgeInsets.all(8),
              child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: _primaryPurple)),
            )
          else if (_linkPreview != null)
            _buildLinkPreviewCard(context, isDark, _linkPreview!)
          else
            _buildSimpleLink(url, isDark),
        ],
      ],
    );
  }

  String? _extractUrl(String text) {
    final regex = RegExp(r'https?://[^\s]+');
    final match = regex.firstMatch(text);
    return match?.group(0);
  }

  Future<void> _fetchLinkPreview(String url) async {
    if (_loadingPreview) return;
    setState(() => _loadingPreview = true);
    try {
      final uri = Uri.parse(url);
      final response = await http.get(uri).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        final body = response.body;
        String title = '';
        String description = '';
        String image = '';

        final ogTitle = RegExp(r'<meta\s+property="og:title"\s+content="([^"]+)"').firstMatch(body);
        if (ogTitle != null) title = ogTitle.group(1)!;

        final ogDesc = RegExp(r'<meta\s+property="og:description"\s+content="([^"]*)"').firstMatch(body);
        if (ogDesc != null) description = ogDesc.group(1)!;

        final ogImage = RegExp(r'<meta\s+property="og:image"\s+content="([^"]+)"').firstMatch(body);
        if (ogImage != null) image = ogImage.group(1)!;

        if (title.isEmpty) {
          final titleTag = RegExp(r'<title>([^<]+)</title>').firstMatch(body);
          if (titleTag != null) title = titleTag.group(1)!;
        }
        if (description.isEmpty) {
          final metaDesc = RegExp(r'<meta\s+name="description"\s+content="([^"]*)"').firstMatch(body);
          if (metaDesc != null) description = metaDesc.group(1)!;
        }

        if (title.isNotEmpty) {
          setState(() {
            _linkPreview = {
              'title': _decodeHtmlEntities(title),
              'description': _decodeHtmlEntities(description),
              'image': image,
              'url': url,
            };
          });
        }
      }
    } catch (_) {}
    setState(() => _loadingPreview = false);
  }

  String _decodeHtmlEntities(String text) {
    return text
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");
  }

  Widget _buildLinkPreviewCard(BuildContext context, bool isDark, Map<String, dynamic> preview) {
    return GestureDetector(
      onTap: () async {
        final uri = Uri.parse(preview['url']);
        if (await canLaunchUrl(uri)) await launchUrl(uri);
      },
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        decoration: BoxDecoration(
          color: widget.isMe
              ? Colors.white.withValues(alpha: 0.1)
              : (isDark ? _cardBg.withValues(alpha: 0.5) : Colors.white.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: widget.isMe
                ? Colors.white.withValues(alpha: 0.15)
                : Colors.white.withValues(alpha: 0.1),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (preview['image'] != null && preview['image'].isNotEmpty)
              Image.network(preview['image'],
                  height: 120, width: double.infinity, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink()),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (preview['title'].isNotEmpty)
                    Text(preview['title'],
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
                  if (preview['description'].isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(preview['description'],
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: Colors.white54)),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(Uri.parse(preview['url']).host,
                        style: TextStyle(fontSize: 11, color: Colors.white38)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSimpleLink(String url, bool isDark) {
    return GestureDetector(
      onTap: () async {
        final uri = Uri.parse(url);
        if (await canLaunchUrl(uri)) await launchUrl(uri);
      },
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: widget.isMe
              ? Colors.white.withValues(alpha: 0.1)
              : (isDark ? _cardBg.withValues(alpha: 0.5) : Colors.white.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: widget.isMe
                ? Colors.white.withValues(alpha: 0.15)
                : Colors.white.withValues(alpha: 0.1),
          ),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.link, size: 16, color: _secondaryCyan),
          const SizedBox(width: 4),
          Text(Uri.parse(url).host,
              style: const TextStyle(fontSize: 12, color: _secondaryCyan,
                  decoration: TextDecoration.underline)),
        ]),
      ),
    );
  }

  Widget _buildPoll(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalVotes = widget.message.pollVotes.values.fold<int>(0, (s, v) => s + v.length);
    return Container(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.65),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.message.pollQuestion,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.white)),
          const SizedBox(height: 8),
          ...widget.message.pollOptions.asMap().entries.map((entry) {
            final idx = entry.key;
            final option = entry.value;
            final voteCount = widget.message.pollVotes['$idx']?.length ?? 0;
            final pct = totalVotes > 0 ? voteCount / totalVotes : 0.0;
            final hasVoted = widget.message.pollVotes['$idx']?.contains(widget.currentUserId) ?? false;
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: GestureDetector(
                onTap: () => widget.onVote?.call(idx),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: widget.isMe
                        ? Colors.white.withValues(alpha: 0.1)
                        : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04)),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: hasVoted ? _primaryPurple : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text(option, style: const TextStyle(fontSize: 13, color: Colors.white)),
                        ),
                        if (totalVotes > 0)
                          Text('${(pct * 100).round()}% ($voteCount)',
                              style: TextStyle(fontSize: 12, color: hasVoted ? _primaryPurple : Colors.grey)),
                      ]),
                      const SizedBox(height: 4),
                      if (totalVotes > 0)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: pct,
                            backgroundColor: widget.isMe
                                ? Colors.white.withValues(alpha: 0.1)
                                : Colors.white.withValues(alpha: 0.08),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              hasVoted ? _primaryPurple : _secondaryCyan,
                            ),
                            minHeight: 4,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          }),
          if (totalVotes > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('$totalVotes votes',
                  style: TextStyle(fontSize: 11, color: widget.isMe ? Colors.white38 : Colors.white38)),
            ),
        ],
      ),
    );
  }

  Widget _buildPlaceholder(bool isDark, String label) {
    return Container(
      width: 150, height: 120,
      decoration: BoxDecoration(
        color: isDark ? Colors.white12 : Colors.black12,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
          child: Text(label,
              style: TextStyle(color: isDark ? Colors.white38 : Colors.black38))),
    );
  }

  Widget _buildStatusIcon() {
    if (widget.message.readBy.length > 1) {
      return const Icon(Icons.done_all, size: 16, color: _secondaryCyan);
    }
    if (widget.message.isRead) {
      return const Icon(Icons.done_all, size: 16, color: _secondaryCyan);
    }
    if (widget.message.isDelivered) {
      return const Icon(Icons.done_all, size: 16, color: Colors.white60);
    }
    return const Icon(Icons.done, size: 16, color: Colors.white60);
  }
}
