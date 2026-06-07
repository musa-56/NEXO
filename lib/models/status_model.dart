import 'package:cloud_firestore/cloud_firestore.dart';

class StatusItem {
  final String id;
  final String uid;
  final String name;
  final String photoURL;
  final String type; // 'text' or 'image'
  final String content; // text content or base64 image data URI
  final DateTime timestamp;

  StatusItem({
    required this.id,
    required this.uid,
    required this.name,
    required this.photoURL,
    required this.type,
    required this.content,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  factory StatusItem.fromMap(Map<String, dynamic> data, String id) {
    DateTime? ts;
    final raw = data['timestamp'];
    if (raw is Timestamp) {
      ts = raw.toDate();
    } else if (raw is String) {
      ts = DateTime.tryParse(raw);
    }
    return StatusItem(
      id: id,
      uid: data['uid'] ?? '',
      name: data['name'] ?? '',
      photoURL: data['photoURL'] ?? '',
      type: data['type'] ?? 'text',
      content: data['content'] ?? '',
      timestamp: ts ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'name': name,
      'photoURL': photoURL,
      'type': type,
      'content': content,
      'timestamp': timestamp,
    };
  }

  bool get isExpired => DateTime.now().difference(timestamp).inHours >= 24;
}
