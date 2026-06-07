import 'dart:convert';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/chat_user.dart';
import 'glass_card.dart';

class UserTile extends StatelessWidget {
  final ChatUser user;
  final String? lastMessage;
  final DateTime? lastMessageTime;
  final bool? isLastMessageRead;
  final int unreadCount;
  final bool isPinned;
  final bool isMuted;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onPin;
  final VoidCallback? onMute;

  const UserTile({
    super.key,
    required this.user,
    this.lastMessage,
    this.lastMessageTime,
    this.isLastMessageRead,
    this.unreadCount = 0,
    this.isPinned = false,
    this.isMuted = false,
    required this.onTap,
    this.onLongPress,
    this.onPin,
    this.onMute,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;

    return GlassCard(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Row(
          children: [
            Stack(
              children: [
                CircleAvatar(
                  radius: size.width * 0.065,
                  backgroundColor: isDark ? Colors.white12 : Colors.white,
                      child: ClipOval(
                        child: user.photoURL.isNotEmpty
                            ? (user.photoURL.startsWith('data:')
                                ? Image.memory(
                                    base64Decode(user.photoURL.split(',')[1]),
                                    width: size.width * 0.13,
                                    height: size.width * 0.13,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => _defaultAvatar(context),
                                  )
                                : CachedNetworkImage(
                                    imageUrl: user.photoURL,
                                    width: size.width * 0.13,
                                    height: size.width * 0.13,
                                    fit: BoxFit.cover,
                                    errorWidget: (context, url, error) =>
                                        _defaultAvatar(context),
                                  ))
                            : _defaultAvatar(context),
                      ),
                ),
                if (user.isOnline)
                  Positioned(
                    bottom: 2,
                    right: 2,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: const Color(0xFF25D366),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF111B21)
                              : const Color(0xFFF0F2F5),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          user.name.isNotEmpty ? user.name : user.phoneNumber,
                          style: TextStyle(
                            fontSize: size.width * 0.04,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isPinned)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(Icons.push_pin, size: size.width * 0.035,
                              color: isDark ? Colors.white38 : Colors.black38),
                        ),
                      if (isMuted)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(Icons.notifications_off_outlined, size: size.width * 0.035,
                              color: isDark ? Colors.white38 : Colors.black38),
                        ),
                      if (lastMessageTime != null)
                        Text(
                          _formatTime(lastMessageTime!),
                          style: TextStyle(
                            fontSize: size.width * 0.03,
                            color: isDark ? Colors.white38 : Colors.black45,
                          ),
                        ),
                      if (unreadCount > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [Color(0xFF6C63FF), Color(0xFF3F51B5)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              unreadCount > 99 ? '99+' : '$unreadCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (lastMessage != null && lastMessage!.isNotEmpty)
                        Expanded(
                          child: Text(
                            lastMessage!,
                            style: TextStyle(
                              fontSize: size.width * 0.035,
                              fontWeight: unreadCount > 0 ? FontWeight.w600 : FontWeight.normal,
                              color: isDark ? Colors.white54 : Colors.black54,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        )
                      else
                        Text(
                          user.status,
                          style: TextStyle(
                            fontSize: size.width * 0.035,
                            color: isDark ? Colors.white38 : Colors.black45,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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

  Widget _defaultAvatar(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      color: isDark ? const Color(0xFF2A3942) : const Color(0xFF075E54),
      child: Icon(
        Icons.person,
        size: MediaQuery.of(context).size.width * 0.07,
        color: Colors.white,
      ),
    );
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);

    if (diff.inDays == 0) {
      return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    } else if (diff.inDays == 1) {
      return 'Yesterday';
    } else {
      return '${time.day}/${time.month}/${time.year}';
    }
  }
}
