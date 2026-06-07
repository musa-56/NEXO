import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import '../config/constants.dart';
import '../models/chat_user.dart';
import '../models/message_model.dart';
import '../models/group_model.dart';
import 'fcm_notification_service.dart';

class ChatService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  Stream<List<ChatUser>> getUsers() {
    final uid = _auth.currentUser!.uid;
    return _firestore.collection(AppConstants.usersCollection).snapshots().map(
      (snapshot) {
        return snapshot.docs
            .where((doc) => doc.id != uid)
            .map((doc) => ChatUser.fromMap(doc.data(), doc.id))
            .toList();
      },
    );
  }

  Future<ChatUser?> getUser(String uid) async {
    final doc =
        await _firestore.collection(AppConstants.usersCollection).doc(uid).get();
    if (doc.exists) {
      return ChatUser.fromMap(doc.data()!, uid);
    }
    return null;
  }

  String getChatRoomId(String uid1, String uid2) {
    final ids = [uid1, uid2]..sort();
    return ids.join('_');
  }

  Future<void> sendMessage({
    required String receiverId,
    required String text,
    MessageType type = MessageType.text,
    String? imageUrl,
    String? fileUrl,
    String? fileName,
    String? replyToId,
    String? replyToText,
    String? replyToSender,
    String? replyToImageUrl,
    String? replyToType,
    String? forwardedFrom,
  }) async {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);

    // Check if blocked
    final receiverDoc = await _firestore
        .collection(AppConstants.usersCollection)
        .doc(receiverId)
        .get();
    final blockedByReceiver = List<String>.from(receiverDoc.data()?['blockedUsers'] ?? []);
    if (blockedByReceiver.contains(senderId)) {
      throw Exception('You are blocked by this user');
    }
    // Check if sender blocked receiver
    final senderDoc = await _firestore
        .collection(AppConstants.usersCollection)
        .doc(senderId)
        .get();
    final blockedBySender = List<String>.from(senderDoc.data()?['blockedUsers'] ?? []);
    if (blockedBySender.contains(receiverId)) {
      throw Exception('You have blocked this user. Unblock to send messages.');
    }

    final chatRef = _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId);

    final msgRef = chatRef
        .collection(AppConstants.messagesCollection)
        .doc();

    final message = ChatMessage(
      id: msgRef.id,
      senderId: senderId,
      receiverId: receiverId,
      text: text,
      type: type,
      imageUrl: imageUrl ?? '',
      fileUrl: fileUrl ?? '',
      fileName: fileName ?? '',
      replyToId: replyToId ?? '',
      replyToText: replyToText ?? '',
      replyToSender: replyToSender ?? '',
      replyToImageUrl: replyToImageUrl ?? '',
      replyToType: replyToType != null
          ? MessageType.values.firstWhere((e) => e.name == replyToType,
              orElse: () => MessageType.text)
          : MessageType.text,
      forwardedFrom: forwardedFrom ?? '',
    );

    final batch = _firestore.batch();

    final displayText = text.isEmpty
        ? (type == MessageType.image ? 'Photo'
            : type == MessageType.video ? 'Video'
            : type == MessageType.audio ? 'Voice message'
            : type == MessageType.file ? 'File'
            : '')
        : text;
    batch.set(chatRef, {
      'participants': [senderId, receiverId],
      'lastMessage': displayText,
      'lastMessageTime': DateTime.now(),
      'lastMessageSender': senderId,
      'lastMessageType': type.name,
      'unreadCount_$receiverId': FieldValue.increment(1),
    }, SetOptions(merge: true));

    batch.set(msgRef, message.toMap());

    await batch.commit();

    _sendFcmNotification(
      receiverId: receiverId,
      senderId: senderId,
      text: displayText,
    );
  }

  Future<void> _sendFcmNotification({
    required String receiverId,
    required String senderId,
    required String text,
  }) async {
    try {
      final receiverDoc = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(receiverId)
          .get();
      final token = receiverDoc.data()?['fcmToken'] as String?;
      if (token == null || token.isEmpty) return;

      final senderDoc = await _firestore
          .collection(AppConstants.usersCollection)
          .doc(senderId)
          .get();
      final senderName = senderDoc.data()?['name'] as String? ?? 'Someone';

      await FcmNotificationService().sendNotification(
        token: token,
        title: senderName,
        body: text,
        chatId: getChatRoomId(senderId, receiverId),
        senderId: senderId,
      );
    } catch (_) {}
  }

  Stream<List<ChatMessage>> getMessages(String receiverId) {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);

    return _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .collection(AppConstants.messagesCollection)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => ChatMessage.fromMap(doc.data(), doc.id))
          .toList();
    });
  }

  Stream<List<Map<String, dynamic>>> getChats() {
    final uid = _auth.currentUser!.uid;
    return _firestore
        .collection(AppConstants.chatsCollection)
        .where('participants', arrayContains: uid)
        .snapshots()
        .map((snapshot) {
      final chats = snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return data;
      }).toList();
      chats.sort((a, b) {
        final aTime = (a['lastMessageTime'] as Timestamp?)?.toDate() ?? DateTime(0);
        final bTime = (b['lastMessageTime'] as Timestamp?)?.toDate() ?? DateTime(0);
        return bTime.compareTo(aTime);
      });
      return chats;
    });
  }

  Future<String?> uploadImage(File image) async {
    try {
      final ref = _storage
          .ref()
          .child('chat_images/${DateTime.now().millisecondsSinceEpoch}.jpg');
      final uploadTask = await ref.putFile(image);
      return await uploadTask.ref.getDownloadURL();
    } catch (e) {
      final original = img.decodeImage(await image.readAsBytes());
      final resized = img.copyResize(original!, width: 1024);
      final jpeg = img.encodeJpg(resized, quality: 80);
      return 'data:image/jpeg;base64,${base64Encode(jpeg)}';
    }
  }

  Future<String?> uploadFile(File file, String fileName) async {
    try {
      final ref = _storage.ref().child('chat_files/$fileName');
      final uploadTask = await ref.putFile(file);
      return await uploadTask.ref.getDownloadURL();
    } catch (e) {
      return null;
    }
  }

  Future<File?> pickImage({ImageSource source = ImageSource.gallery}) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: source);
    if (picked != null) {
      return File(picked.path);
    }
    return null;
  }

  Future<File?> pickVideo() async {
    final picker = ImagePicker();
    final picked = await picker.pickVideo(source: ImageSource.gallery);
    if (picked != null) {
      return File(picked.path);
    }
    return null;
  }

  Future<String?> uploadVideo(File video) async {
    try {
      final ref = _storage
          .ref()
          .child('chat_videos/${DateTime.now().millisecondsSinceEpoch}.mp4');
      final uploadTask = await ref.putFile(video);
      return await uploadTask.ref.getDownloadURL();
    } catch (e) {
      final bytes = await video.readAsBytes();
      return 'data:video/mp4;base64,${base64Encode(bytes)}';
    }
  }

  Future<String?> uploadVoice(File audio) async {
    try {
      final ref = _storage
          .ref()
          .child('voice_messages/${DateTime.now().millisecondsSinceEpoch}.m4a');
      final uploadTask = await ref.putFile(audio);
      return await uploadTask.ref.getDownloadURL();
    } catch (e) {
      return null;
    }
  }

  Future<void> updateUserProfile({
    required String name,
    String? photoURL,
    String? status,
  }) async {
    final uid = _auth.currentUser!.uid;
    final data = <String, dynamic>{'name': name};
    if (photoURL != null) data['photoURL'] = photoURL;
    if (status != null) data['status'] = status;

    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(uid)
        .update(data);
  }

  Future<String?> uploadProfileImage(File image) async {
    try {
      final ref = _storage
          .ref()
          .child('profile_images/${_auth.currentUser!.uid}.jpg');
      final uploadTask = await ref.putFile(image);
      return await uploadTask.ref.getDownloadURL();
    } catch (e) {
      final original = img.decodeImage(await image.readAsBytes());
      final resized = img.copyResize(original!, width: 256, height: 256);
      final jpeg = img.encodeJpg(resized, quality: 70);
      return 'data:image/jpeg;base64,${base64Encode(jpeg)}';
    }
  }

  Future<void> markAsRead(String receiverId) async {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);

    final messages = await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .collection(AppConstants.messagesCollection)
        .where('receiverId', isEqualTo: senderId)
        .where('isRead', isEqualTo: false)
        .get();

    final batch = _firestore.batch();

    batch.update(
      _firestore.collection(AppConstants.chatsCollection).doc(chatRoomId),
      {'unreadCount_$senderId': 0},
    );

    for (var msg in messages.docs) {
      batch.update(msg.reference, {
        'isRead': true,
        'readAt': FieldValue.serverTimestamp(),
        'readBy': FieldValue.arrayUnion([senderId]),
      });
    }
    await batch.commit();
  }

  Future<void> deleteForMe(String receiverId, String messageId) async {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);
    await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .collection(AppConstants.messagesCollection)
        .doc(messageId)
        .update({'isDeleted': true});
  }

  Future<void> deleteGroupMessageForMe(String groupId, String messageId) async {
    await _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .collection(AppConstants.messagesCollection)
        .doc(messageId)
        .update({'isDeleted': true});
  }

  Future<void> deleteGroupMessageForEveryone(String groupId, String messageId) async {
    await _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .collection(AppConstants.messagesCollection)
        .doc(messageId)
        .update({'isDeleted': true, 'text': 'This message was deleted'});
  }

  Future<void> deleteForEveryone(String receiverId, String messageId) async {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);
    await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .collection(AppConstants.messagesCollection)
        .doc(messageId)
        .update({'isDeleted': true, 'text': 'This message was deleted'});
  }

  // alias for backward compatibility
  Future<void> deleteMessage(String receiverId, String messageId) async {
    await deleteForEveryone(receiverId, messageId);
  }

  Future<void> editMessage(String receiverId, String messageId, String newText) async {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);
    await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .collection(AppConstants.messagesCollection)
        .doc(messageId)
        .update({'text': newText, 'isEdited': true});
  }

  Future<void> editGroupMessage(String groupId, String messageId, String newText) async {
    await _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .collection(AppConstants.messagesCollection)
        .doc(messageId)
        .update({'text': newText, 'isEdited': true});
  }

  Future<void> sendLocation({
    required String receiverId,
    required double lat,
    required double lng,
    String? replyToId,
    String? replyToText,
    String? replyToSender,
    String? replyToImageUrl,
    String? replyToType,
    String? forwardedFrom,
  }) async {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);
    final chatRef = _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId);
    final msgRef = chatRef
        .collection(AppConstants.messagesCollection)
        .doc();
    final message = ChatMessage(
      id: msgRef.id, senderId: senderId, receiverId: receiverId,
      text: '📍 Location', type: MessageType.text,
      lat: lat, lng: lng,
      replyToId: replyToId ?? '', replyToText: replyToText ?? '',
      replyToSender: replyToSender ?? '', replyToImageUrl: replyToImageUrl ?? '',
      replyToType: replyToType != null
          ? MessageType.values.firstWhere((e) => e.name == replyToType, orElse: () => MessageType.text)
          : MessageType.text,
      forwardedFrom: forwardedFrom ?? '',
    );
    final batch = _firestore.batch();
    batch.set(chatRef, {
      'participants': [senderId, receiverId],
      'lastMessage': '📍 Location',
      'lastMessageTime': DateTime.now(),
      'lastMessageSender': senderId,
      'lastMessageType': 'text',
      'unreadCount_$receiverId': FieldValue.increment(1),
    }, SetOptions(merge: true));
    batch.set(msgRef, message.toMap());
    await batch.commit();
    _sendFcmNotification(receiverId: receiverId, senderId: senderId, text: '📍 Location');
  }

  Future<void> sendGroupLocation({
    required String groupId,
    required double lat,
    required double lng,
    String? replyToId,
    String? replyToText,
    String? replyToSender,
    String? replyToImageUrl,
    String? replyToType,
    String? forwardedFrom,
  }) async {
    final senderId = _auth.currentUser!.uid;
    final msgRef = _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .collection(AppConstants.messagesCollection)
        .doc();
    final message = ChatMessage(
      id: msgRef.id, senderId: senderId, receiverId: groupId,
      text: '📍 Location', type: MessageType.text,
      lat: lat, lng: lng,
      replyToId: replyToId ?? '', replyToText: replyToText ?? '',
      replyToSender: replyToSender ?? '', replyToImageUrl: replyToImageUrl ?? '',
      replyToType: replyToType != null
          ? MessageType.values.firstWhere((e) => e.name == replyToType, orElse: () => MessageType.text)
          : MessageType.text,
      forwardedFrom: forwardedFrom ?? '',
    );
    final batch = _firestore.batch();
    batch.set(msgRef, message.toMap());
    batch.update(
      _firestore.collection(AppConstants.groupsCollection).doc(groupId),
      {'lastMessage': '📍 Location', 'lastMessageTime': DateTime.now(),
       'lastMessageSender': senderId, 'lastMessageType': 'text'},
    );
    await batch.commit();
    _sendGroupFcmNotification(groupId: groupId, senderId: senderId, text: '📍 Location');
  }

  Future<List<String>> uploadMultipleImages(List<File> images) async {
    final urls = <String>[];
    for (final image in images) {
      final url = await uploadImage(image);
      if (url != null) urls.add(url);
    }
    return urls;
  }

  Future<void> makeAdmin(String groupId, String uid) async {
    await _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .update({'admins': FieldValue.arrayUnion([uid])});
  }

  Future<void> removeAdmin(String groupId, String uid) async {
    await _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .update({'admins': FieldValue.arrayRemove([uid])});
  }

  Future<void> updateGroupDescription(String groupId, String description) async {
    await _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .update({'description': description});
  }

  Future<void> clearAllChats() async {
    final uid = _auth.currentUser!.uid;
    final snapshot = await _firestore
        .collection(AppConstants.chatsCollection)
        .where('participants', arrayContains: uid)
        .get();
    final batch = _firestore.batch();
    for (final doc in snapshot.docs) {
      final messages = await doc.reference
          .collection(AppConstants.messagesCollection)
          .get();
      for (final msg in messages.docs) {
        batch.delete(msg.reference);
      }
      batch.delete(doc.reference);
    }
    await batch.commit();
  }

  Future<void> clearChat(String receiverId) async {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);
    await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .update({'clearedAt_$senderId': FieldValue.serverTimestamp()});
  }

  Stream<DateTime?> getClearedAt(String receiverId) {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);
    return _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .snapshots()
        .map((snap) {
      if (!snap.exists) return null;
      final ts = snap.data()?['clearedAt_$senderId'] as Timestamp?;
      return ts?.toDate();
    });
  }

  void updateTypingStatus(String receiverId, bool isTyping) {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);
    _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .update({'typing_$senderId': isTyping});
  }

  Stream<bool> getTypingStatus(String receiverId) {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);
    return _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .snapshots()
        .map((snap) {
      if (!snap.exists) return false;
      final data = snap.data() as Map<String, dynamic>;
      return data['typing_$receiverId'] == true;
    });
  }

  void markAsDelivered(String receiverId) async {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);
    final messages = await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .collection(AppConstants.messagesCollection)
        .where('receiverId', isEqualTo: senderId)
        .where('isDelivered', isEqualTo: false)
        .get();

    final batch = _firestore.batch();
    for (var msg in messages.docs) {
      batch.update(msg.reference, {
        'isDelivered': true,
        'deliveredAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  String getChatPartnerId(Map<String, dynamic> chat) {
    final participants = List<String>.from(chat['participants']);
    return participants.firstWhere((id) => id != _auth.currentUser!.uid);
  }

  Future<String?> createGroup({
    required String name,
    required List<String> participants,
    String? photoURL,
  }) async {
    final uid = _auth.currentUser!.uid;
    final allParticipants = [uid, ...participants.where((p) => p != uid)];
    final docRef = _firestore.collection(AppConstants.groupsCollection).doc();
    await docRef.set({
      'name': name,
      'photoURL': photoURL ?? '',
      'createdBy': uid,
      'participants': allParticipants,
      'createdAt': FieldValue.serverTimestamp(),
      'lastMessage': 'Group created',
      'lastMessageTime': FieldValue.serverTimestamp(),
      'lastMessageSender': uid,
    });
    return docRef.id;
  }

  Future<String?> uploadGroupPhoto(File image) async {
    try {
      final ref = _storage.ref().child(
        'group_photos/${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      final uploadTask = await ref.putFile(image);
      return await uploadTask.ref.getDownloadURL();
    } catch (e) {
      final original = img.decodeImage(await image.readAsBytes());
      final resized = img.copyResize(original!, width: 256, height: 256);
      final jpeg = img.encodeJpg(resized, quality: 70);
      return 'data:image/jpeg;base64,${base64Encode(jpeg)}';
    }
  }

  Future<void> sendGroupMessage({
    required String groupId,
    required String text,
    MessageType type = MessageType.text,
    String? imageUrl,
    String? fileUrl,
    String? fileName,
    String? replyToId,
    String? replyToText,
    String? replyToSender,
    String? replyToImageUrl,
    String? replyToType,
    String? forwardedFrom,
  }) async {
    final senderId = _auth.currentUser!.uid;
    final msgRef = _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .collection(AppConstants.messagesCollection)
        .doc();

    final message = ChatMessage(
      id: msgRef.id,
      senderId: senderId,
      receiverId: groupId,
      text: text,
      type: type,
      imageUrl: imageUrl ?? '',
      fileUrl: fileUrl ?? '',
      fileName: fileName ?? '',
      replyToId: replyToId ?? '',
      replyToText: replyToText ?? '',
      replyToSender: replyToSender ?? '',
      replyToImageUrl: replyToImageUrl ?? '',
      replyToType: replyToType != null
          ? MessageType.values.firstWhere((e) => e.name == replyToType,
              orElse: () => MessageType.text)
          : MessageType.text,
      forwardedFrom: forwardedFrom ?? '',
    );

    final batch = _firestore.batch();
    batch.set(msgRef, message.toMap());
    final groupDisplayText = text.isEmpty
        ? (type == MessageType.image ? 'Photo'
            : type == MessageType.video ? 'Video'
            : type == MessageType.audio ? 'Voice message'
            : type == MessageType.file ? 'File'
            : '')
        : text;
    batch.update(
      _firestore.collection(AppConstants.groupsCollection).doc(groupId),
      {
        'lastMessage': groupDisplayText,
        'lastMessageTime': DateTime.now(),
        'lastMessageSender': senderId,
        'lastMessageType': type.name,
      },
    );
    await batch.commit();

    _sendGroupFcmNotification(
      groupId: groupId,
      senderId: senderId,
      text: groupDisplayText,
    );
  }

  static ImageProvider imageProvider(String url) {
    if (url.startsWith('data:')) {
      final parts = url.split(',');
      if (parts.length < 2) return const AssetImage(''); 
      return MemoryImage(base64Decode(parts[1]));
    }
    if (url.isEmpty) return const AssetImage('');
    return NetworkImage(url);
  }

  Future<void> _sendGroupFcmNotification({
    required String groupId,
    required String senderId,
    required String text,
  }) async {
    try {
      final groupDoc = await _firestore
          .collection(AppConstants.groupsCollection)
          .doc(groupId)
          .get();
      final participants = List<String>.from(groupDoc.data()?['participants'] ?? []);
      for (final uid in participants) {
        if (uid == senderId) continue;
        final userDoc = await _firestore
            .collection(AppConstants.usersCollection)
            .doc(uid)
            .get();
        final token = userDoc.data()?['fcmToken'] as String?;
        if (token == null || token.isEmpty) continue;
        await FcmNotificationService().sendNotification(
          token: token,
          title: groupDoc.data()?['name'] ?? 'Group',
          body: text,
          chatId: groupId,
          senderId: senderId,
        );
      }
    } catch (_) {}
  }

  Stream<List<ChatMessage>> getGroupMessages(String groupId) {
    return _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .collection(AppConstants.messagesCollection)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs
          .map((doc) => ChatMessage.fromMap(doc.data(), doc.id))
          .toList();
    });
  }

  Stream<List<GroupChat>> getGroupChats() {
    final uid = _auth.currentUser!.uid;
    return _firestore
        .collection(AppConstants.groupsCollection)
        .where('participants', arrayContains: uid)
        .snapshots()
        .map((snapshot) {
      final groups = snapshot.docs.map((doc) {
        return GroupChat.fromMap(doc.data(), doc.id, currentUserId: uid);
      }).toList();
      groups.sort((a, b) {
        final aTime = a.lastMessageTime ?? DateTime(0);
        final bTime = b.lastMessageTime ?? DateTime(0);
        return bTime.compareTo(aTime);
      });
      return groups;
    });
  }

  Future<GroupChat?> getGroup(String groupId) async {
    final uid = _auth.currentUser!.uid;
    final doc = await _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .get();
    if (doc.exists) {
      return GroupChat.fromMap(doc.data()!, groupId, currentUserId: uid);
    }
    return null;
  }

    Future<void> updateGroupPhoto(String groupId, String photoURL) async {
    await _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .update({'photoURL': photoURL});
  }

Future<void> updateGroupName(String groupId, String newName) async {
    await _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .update({'name': newName});
  }

  Future<void> addParticipant(String groupId, String uid) async {
    await _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .update({
      'participants': FieldValue.arrayUnion([uid]),
    });
  }

  Future<void> removeParticipant(String groupId, String uid) async {
    await _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .update({
      'participants': FieldValue.arrayRemove([uid]),
    });
  }

  Future<void> sendFriendRequest(String toUid) async {
    final uid = _auth.currentUser!.uid;
    final requestId = getChatRoomId(uid, toUid);
    await _firestore.collection('requests').doc(requestId).set({
      'from': uid,
      'to': toUid,
      'status': 'pending',
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Future<void> acceptFriendRequest(String fromUid) async {
    final uid = _auth.currentUser!.uid;
    final requestId = getChatRoomId(fromUid, uid);
    await _firestore.collection('requests').doc(requestId).update({'status': 'accepted'});
    await addContact(fromUid);
  }

  Future<void> rejectFriendRequest(String fromUid) async {
    final uid = _auth.currentUser!.uid;
    final requestId = getChatRoomId(fromUid, uid);
    await _firestore.collection('requests').doc(requestId).update({'status': 'rejected'});
  }

  Stream<List<Map<String, dynamic>>> getPendingRequests() {
    final uid = _auth.currentUser!.uid;
    return _firestore
        .collection('requests')
        .where('to', isEqualTo: uid)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snap) => snap.docs.map((d) {
              final data = d.data();
              data['id'] = d.id;
              return data;
            }).toList());
  }

  Future<bool> isFriend(String otherUid) async {
    final uid = _auth.currentUser!.uid;
    final doc = await _firestore.collection(AppConstants.usersCollection).doc(uid).get();
    final contacts = List<String>.from(doc.data()?['contacts'] ?? []);
    return contacts.contains(otherUid);
  }

  Future<String?> getFriendRequestStatus(String otherUid) async {
    final uid = _auth.currentUser!.uid;
    final requestId = getChatRoomId(uid, otherUid);
    final doc = await _firestore.collection('requests').doc(requestId).get();
    if (!doc.exists) return null;
    return doc.data()?['status'] as String?;
  }

  Future<void> addContact(String contactUid) async {
    final uid = _auth.currentUser!.uid;
    await _firestore.collection(AppConstants.usersCollection).doc(uid).update({
      'contacts': FieldValue.arrayUnion([contactUid]),
    });
  }

  Future<void> removeContact(String contactUid) async {
    final uid = _auth.currentUser!.uid;
    await _firestore.collection(AppConstants.usersCollection).doc(uid).update({
      'contacts': FieldValue.arrayRemove([contactUid]),
    });
  }

  Stream<List<ChatUser>> getContacts() {
    final uid = _auth.currentUser!.uid;
    return _firestore
        .collection(AppConstants.usersCollection)
        .doc(uid)
        .snapshots()
        .asyncMap((snapshot) async {
      if (!snapshot.exists) return [];
      final contactIds = List<String>.from(snapshot.data()?['contacts'] ?? []);
      if (contactIds.isEmpty) return [];
      final contacts = <ChatUser>[];
      for (final id in contactIds) {
        final doc = await _firestore
            .collection(AppConstants.usersCollection)
            .doc(id)
            .get();
        if (doc.exists) {
          contacts.add(ChatUser.fromMap(doc.data()!, id));
        }
      }
      return contacts;
    });
  }

  Future<void> toggleReaction({
    required String receiverId,
    required String messageId,
    required String emoji,
  }) async {
    final uid = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(uid, receiverId);
    final msgRef = _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .collection(AppConstants.messagesCollection)
        .doc(messageId);
    final doc = await msgRef.get();
    if (!doc.exists) return;
    final reactions = Map<String, String>.from(doc.data()?['reactions'] ?? {});
    if (reactions[uid] == emoji) {
      reactions.remove(uid);
    } else {
      reactions[uid] = emoji;
    }
    await msgRef.update({'reactions': reactions});
  }

  Future<void> toggleGroupReaction({
    required String groupId,
    required String messageId,
    required String emoji,
  }) async {
    final uid = _auth.currentUser!.uid;
    final msgRef = _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .collection(AppConstants.messagesCollection)
        .doc(messageId);
    final doc = await msgRef.get();
    if (!doc.exists) return;
    final reactions = Map<String, String>.from(doc.data()?['reactions'] ?? {});
    if (reactions[uid] == emoji) {
      reactions.remove(uid);
    } else {
      reactions[uid] = emoji;
    }
    await msgRef.update({'reactions': reactions});
  }

  Future<void> togglePinChat(String receiverId, bool pin) async {
    final uid = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(uid, receiverId);
    await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .update({'pinnedBy_$uid': pin});
  }

  Future<void> toggleMuteChat(String receiverId, bool mute) async {
    final uid = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(uid, receiverId);
    await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .update({'mutedBy_$uid': mute});
  }

  Future<void> togglePinGroup(String groupId, bool pin) async {
    final uid = _auth.currentUser!.uid;
    await _firestore
        .collection(AppConstants.groupsCollection)
        .doc(groupId)
        .update({'pinnedBy_$uid': pin});
  }

  Future<void> setDisappearingTimer(String receiverId, int? hours) async {
    final uid = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(uid, receiverId);
    await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .update({'disappearHours': hours});
  }

  Future<void> sendPoll({
    required String receiverId,
    required String question,
    required List<String> options,
  }) async {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);
    final msgRef = _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .collection(AppConstants.messagesCollection)
        .doc();

    final votes = <String, List<String>>{};
    for (int i = 0; i < options.length; i++) {
      votes['$i'] = [];
    }

    final message = ChatMessage(
      id: msgRef.id,
      senderId: senderId,
      receiverId: receiverId,
      text: question,
      type: MessageType.poll,
      pollQuestion: question,
      pollOptions: options,
      pollVotes: votes,
    );

    await msgRef.set(message.toMap());
    await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .set({
      'users': [senderId, receiverId],
      'lastMessage': '📊 Poll: $question',
      'lastMessageTime': DateTime.now(),
      'lastSenderId': senderId,
      'unreadCount_$receiverId': FieldValue.increment(1),
    }, SetOptions(merge: true));
  }

  Future<void> votePoll({
    required String receiverId,
    required String messageId,
    required int optionIndex,
  }) async {
    final senderId = _auth.currentUser!.uid;
    final chatRoomId = getChatRoomId(senderId, receiverId);
    final msgRef = _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatRoomId)
        .collection(AppConstants.messagesCollection)
        .doc(messageId);

    await _firestore.runTransaction((transaction) async {
      final doc = await transaction.get(msgRef);
      if (!doc.exists) return;
      final data = doc.data()!;
      final votes = Map<String, List<String>>.from(
        (data['pollVotes'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, List<String>.from(v)),
        ),
      );

      // Remove vote from all options first
      for (final key in votes.keys) {
        votes[key]!.remove(senderId);
      }
      // Add vote to selected option
      votes['$optionIndex']!.add(senderId);

      transaction.update(msgRef, {'pollVotes': votes});
    });
  }

  Future<void> blockUser(String blockedUid) async {
    final uid = _auth.currentUser!.uid;
    await _firestore.collection(AppConstants.usersCollection).doc(uid).update({
      'blockedUsers': FieldValue.arrayUnion([blockedUid]),
    });
  }

  Future<void> unblockUser(String blockedUid) async {
    final uid = _auth.currentUser!.uid;
    await _firestore.collection(AppConstants.usersCollection).doc(uid).update({
      'blockedUsers': FieldValue.arrayRemove([blockedUid]),
    });
  }
}
