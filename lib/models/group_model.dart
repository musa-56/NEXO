import 'package:cloud_firestore/cloud_firestore.dart';

class GroupChat {
  final String id;
  final String name;
  final String photoURL;
  final String createdBy;
  final List<String> participants;
  final DateTime createdAt;
  final String lastMessage;
  final DateTime? lastMessageTime;
  final String lastMessageSender;
  final String lastMessageType;
  final bool isPinned;
  final bool isMuted;
  final String description;
  final List<String> admins;

  GroupChat({
    required this.id,
    required this.name,
    this.photoURL = '',
    required this.createdBy,
    required this.participants,
    DateTime? createdAt,
    this.lastMessage = '',
    this.lastMessageTime,
    this.lastMessageSender = '',
    this.lastMessageType = 'text',
    this.isPinned = false,
    this.isMuted = false,
    this.description = '',
    this.admins = const [],
  }) : createdAt = createdAt ?? DateTime.now();

  factory GroupChat.fromMap(Map<String, dynamic> data, String id, {String? currentUserId}) {
    return GroupChat(
      id: id,
      name: data['name'] ?? '',
      photoURL: data['photoURL'] ?? '',
      createdBy: data['createdBy'] ?? '',
      participants: List<String>.from(data['participants'] ?? []),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      lastMessage: data['lastMessage'] ?? '',
      lastMessageTime: (data['lastMessageTime'] as Timestamp?)?.toDate(),
      lastMessageSender: data['lastMessageSender'] ?? '',
      lastMessageType: data['lastMessageType'] ?? 'text',
      isPinned: currentUserId != null && data['pinnedBy_$currentUserId'] == true,
      isMuted: currentUserId != null && data['mutedBy_$currentUserId'] == true,
      description: data['description'] ?? '',
      admins: List<String>.from(data['admins'] ?? []),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'photoURL': photoURL,
      'createdBy': createdBy,
      'participants': participants,
      'createdAt': createdAt,
      'lastMessage': lastMessage,
      'lastMessageTime': lastMessageTime,
      'lastMessageSender': lastMessageSender,
      'lastMessageType': lastMessageType,
    };
  }
}
