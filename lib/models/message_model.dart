import 'package:cloud_firestore/cloud_firestore.dart';

enum MessageType { text, image, video, audio, file, poll }

class ChatMessage {
  final String id;
  final String senderId;
  final String receiverId;
  final String text;
  final String imageUrl;
  final String fileUrl;
  final String fileName;
  final MessageType type;
  final DateTime timestamp;
  final bool isRead;
  final bool isDelivered;
  final bool isEdited;
  final bool isDeleted;
  final DateTime? deliveredAt;
  final DateTime? readAt;
  final String replyToId;
  final String replyToText;
  final String replyToSender;
  final String replyToImageUrl;
  final MessageType replyToType;
  final Map<String, String> reactions;
  final String forwardedFrom;
  final double? lat;
  final double? lng;
  final List<String> readBy;
  final String voiceUrl;
  final String pollQuestion;
  final List<String> pollOptions;
  final Map<String, List<String>> pollVotes;

  ChatMessage({
    required this.id,
    required this.senderId,
    required this.receiverId,
    this.text = '',
    this.imageUrl = '',
    this.fileUrl = '',
    this.fileName = '',
    this.type = MessageType.text,
    DateTime? timestamp,
    this.isRead = false,
    this.isDelivered = false,
    this.isEdited = false,
    this.isDeleted = false,
    this.deliveredAt,
    this.readAt,
    this.replyToId = '',
    this.replyToText = '',
    this.replyToSender = '',
    this.replyToImageUrl = '',
    this.replyToType = MessageType.text,
    this.reactions = const {},
    this.forwardedFrom = '',
    this.lat,
    this.lng,
    this.readBy = const [],
    this.voiceUrl = '',
    this.pollQuestion = '',
    this.pollOptions = const [],
    this.pollVotes = const {},
  }) : timestamp = timestamp ?? DateTime.now();

  factory ChatMessage.fromMap(Map<String, dynamic> data, String id) {
    return ChatMessage(
      id: id,
      senderId: data['senderId'] ?? '',
      receiverId: data['receiverId'] ?? '',
      text: data['text'] ?? '',
      imageUrl: data['imageUrl'] ?? '',
      fileUrl: data['fileUrl'] ?? '',
      fileName: data['fileName'] ?? '',
      type: MessageType.values.firstWhere(
        (e) => e.name == data['type'],
        orElse: () => MessageType.text,
      ),
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      isRead: data['isRead'] ?? false,
      isDelivered: data['isDelivered'] ?? false,
      isEdited: data['isEdited'] ?? false,
      isDeleted: data['isDeleted'] ?? false,
      deliveredAt: (data['deliveredAt'] as Timestamp?)?.toDate(),
      readAt: (data['readAt'] as Timestamp?)?.toDate(),
      replyToId: data['replyToId'] ?? '',
      replyToText: data['replyToText'] ?? '',
      replyToSender: data['replyToSender'] ?? '',
      replyToImageUrl: data['replyToImageUrl'] ?? '',
      replyToType: MessageType.values.firstWhere(
        (e) => e.name == data['replyToType'],
        orElse: () => MessageType.text,
      ),
      reactions: Map<String, String>.from(data['reactions'] ?? {}),
      forwardedFrom: data['forwardedFrom'] ?? '',
      lat: (data['lat'] as num?)?.toDouble(),
      lng: (data['lng'] as num?)?.toDouble(),
      readBy: List<String>.from(data['readBy'] ?? []),
      voiceUrl: data['voiceUrl'] ?? '',
      pollQuestion: data['pollQuestion'] ?? '',
      pollOptions: List<String>.from(data['pollOptions'] ?? []),
      pollVotes: (data['pollVotes'] as Map<String, dynamic>?)?.map(
        (k, v) => MapEntry(k, List<String>.from(v)),
      ) ?? {},
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'senderId': senderId,
      'receiverId': receiverId,
      'text': text,
      'imageUrl': imageUrl,
      'fileUrl': fileUrl,
      'fileName': fileName,
      'type': type.name,
      'timestamp': timestamp,
      'isRead': isRead,
      'isDelivered': isDelivered,
      'isEdited': isEdited,
      'isDeleted': isDeleted,
      'deliveredAt': deliveredAt,
      'readAt': readAt,
      'replyToId': replyToId,
      'replyToText': replyToText,
      'replyToSender': replyToSender,
      'replyToImageUrl': replyToImageUrl,
      'replyToType': replyToType.name,
      'reactions': reactions,
      'forwardedFrom': forwardedFrom,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      'readBy': readBy,
      'voiceUrl': voiceUrl,
      'pollQuestion': pollQuestion,
      'pollOptions': pollOptions,
      'pollVotes': pollVotes.map((k, v) => MapEntry(k, v)),
    };
  }
}
