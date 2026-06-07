import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/chat_user.dart';
import '../models/group_model.dart';
import '../models/message_model.dart';
import '../services/chat_service.dart';

class ChatProvider extends ChangeNotifier {
  final ChatService _chatService = ChatService();
  List<ChatUser> _users = [];
  List<ChatUser> _contacts = [];
  List<Map<String, dynamic>> _chats = [];
  List<GroupChat> _groups = [];
  List<ChatMessage> _messages = [];
  ChatUser? _selectedUser;
  bool _isLoading = false;
  StreamSubscription? _usersSub;
  StreamSubscription? _chatsSub;
  StreamSubscription? _contactsSub;
  StreamSubscription? _groupsSub;

  bool _chatsLoaded = false;
  bool _usersLoaded = false;

  List<ChatUser> get users => _users;
  List<ChatUser> get contacts => _contacts;
  List<Map<String, dynamic>> get chats => _chats;
  List<GroupChat> get groups => _groups;
  List<ChatMessage> get messages => _messages;
  ChatUser? get selectedUser => _selectedUser;
  bool get isLoading => _isLoading;
  bool get chatsLoaded => _chatsLoaded;
  bool get usersLoaded => _usersLoaded;

  @override
  void dispose() {
    _usersSub?.cancel();
    _chatsSub?.cancel();
    _contactsSub?.cancel();
    _groupsSub?.cancel();
    super.dispose();
  }

  void loadUsers() {
    _usersSub?.cancel();
    _usersSub = _chatService.getUsers().listen((users) {
      _users = users;
      _usersLoaded = true;
      notifyListeners();
    });
  }

  void loadChats() {
    _chatsSub?.cancel();
    _chatsSub = _chatService.getChats().listen((chats) {
      _chats = chats;
      _chatsLoaded = true;
      notifyListeners();
    }, onError: (error) {
      debugPrint('Error loading chats: $error');
      _chatsLoaded = true;
      notifyListeners();
    });
  }

  void loadContacts() {
    _contactsSub?.cancel();
    _contactsSub = _chatService.getContacts().listen((contacts) {
      _contacts = contacts;
      notifyListeners();
    });
  }

  void loadGroups() {
    _groupsSub?.cancel();
    _groupsSub = _chatService.getGroupChats().listen((groups) {
      _groups = groups;
      notifyListeners();
    });
  }

  StreamSubscription loadMessages(String userId) {
    return _chatService.getMessages(userId).listen((messages) {
      _messages = messages;
      notifyListeners();
    });
  }

  void setSelectedUser(ChatUser user) {
    _selectedUser = user;
    notifyListeners();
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
    await _chatService.sendMessage(
      receiverId: receiverId,
      text: text,
      type: type,
      imageUrl: imageUrl,
      fileUrl: fileUrl,
      fileName: fileName,
      replyToId: replyToId,
      replyToText: replyToText,
      replyToSender: replyToSender,
      replyToImageUrl: replyToImageUrl,
      replyToType: replyToType,
      forwardedFrom: forwardedFrom,
    );
  }

  Future<String?> uploadImage(dynamic image) async {
    return await _chatService.uploadImage(image);
  }

  Future<String?> uploadVideo(File video) async {
    return await _chatService.uploadVideo(video);
  }

  Future<String?> uploadProfileImage(dynamic image) async {
    return await _chatService.uploadProfileImage(image);
  }

  Future<String?> uploadVoice(File audio) async {
    return await _chatService.uploadVoice(audio);
  }

  Future<void> updateProfile({
    required String name,
    String? photoURL,
    String? status,
  }) async {
    _isLoading = true;
    notifyListeners();
    await _chatService.updateUserProfile(
      name: name,
      photoURL: photoURL,
      status: status,
    );
    _isLoading = false;
    notifyListeners();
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
  }) async {
    await _chatService.sendGroupMessage(
      groupId: groupId,
      text: text,
      type: type,
      imageUrl: imageUrl,
      fileUrl: fileUrl,
      fileName: fileName,
      replyToId: replyToId,
      replyToText: replyToText,
      replyToSender: replyToSender,
      replyToImageUrl: replyToImageUrl,
      replyToType: replyToType,
    );
  }

  StreamSubscription loadGroupMessages(String groupId) {
    return _chatService.getGroupMessages(groupId).listen((messages) {
      _messages = messages;
      notifyListeners();
    });
  }

  void markAsRead(String receiverId) {
    _chatService.markAsRead(receiverId);
  }

  void deleteMessage(String receiverId, String messageId) {
    _chatService.deleteForEveryone(receiverId, messageId);
  }

  Future<void> deleteForMe(String receiverId, String messageId) async {
    await _chatService.deleteForMe(receiverId, messageId);
  }

  Future<void> deleteForEveryone(String receiverId, String messageId) async {
    await _chatService.deleteForEveryone(receiverId, messageId);
  }

  Future<void> editMessage(String receiverId, String messageId, String newText) async {
    await _chatService.editMessage(receiverId, messageId, newText);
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
    await _chatService.sendLocation(
      receiverId: receiverId, lat: lat, lng: lng,
      replyToId: replyToId, replyToText: replyToText,
      replyToSender: replyToSender, replyToImageUrl: replyToImageUrl,
      replyToType: replyToType, forwardedFrom: forwardedFrom,
    );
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
    await _chatService.sendGroupLocation(
      groupId: groupId, lat: lat, lng: lng,
      replyToId: replyToId, replyToText: replyToText,
      replyToSender: replyToSender, replyToImageUrl: replyToImageUrl,
      replyToType: replyToType, forwardedFrom: forwardedFrom,
    );
  }

  Future<List<String>> uploadMultipleImages(List<File> images) async {
    return await _chatService.uploadMultipleImages(images);
  }

  Future<void> makeAdmin(String groupId, String uid) async {
    await _chatService.makeAdmin(groupId, uid);
  }

  Future<void> removeAdmin(String groupId, String uid) async {
    await _chatService.removeAdmin(groupId, uid);
  }

  Future<void> clearChat(String receiverId) async {
    await _chatService.clearChat(receiverId);
  }

  Stream<DateTime?> getClearedAt(String receiverId) {
    return _chatService.getClearedAt(receiverId);
  }

  String getChatPartnerId(Map<String, dynamic> chat) {
    return _chatService.getChatPartnerId(chat);
  }

  Future<ChatUser?> getUser(String uid) async {
    return await _chatService.getUser(uid);
  }

  Future<void> addContact(String uid) async {
    await _chatService.addContact(uid);
  }

  Future<void> removeContact(String uid) async {
    await _chatService.removeContact(uid);
  }

  Future<void> sendFriendRequest(String toUid) async {
    await _chatService.sendFriendRequest(toUid);
  }

  Future<void> acceptFriendRequest(String fromUid) async {
    await _chatService.acceptFriendRequest(fromUid);
  }

  Future<void> rejectFriendRequest(String fromUid) async {
    await _chatService.rejectFriendRequest(fromUid);
  }

  Stream<List<Map<String, dynamic>>> getPendingRequests() {
    return _chatService.getPendingRequests();
  }

  Future<bool> isFriend(String otherUid) async {
    return await _chatService.isFriend(otherUid);
  }

  Future<String?> getFriendRequestStatus(String otherUid) async {
    return await _chatService.getFriendRequestStatus(otherUid);
  }

  Future<File?> pickImage({ImageSource source = ImageSource.gallery}) async {
    return await _chatService.pickImage(source: source);
  }

  Future<File?> pickVideo() async {
    return await _chatService.pickVideo();
  }

  Future<void> sendImage({
    required String receiverId,
    required String imageUrl,
    String? replyToId,
    String? replyToText,
    String? replyToSender,
    String? replyToImageUrl,
    String? replyToType,
    String? forwardedFrom,
  }) async {
    await _chatService.sendMessage(
      receiverId: receiverId,
      text: '',
      type: MessageType.image,
      imageUrl: imageUrl,
      replyToId: replyToId,
      replyToText: replyToText,
      replyToSender: replyToSender,
      replyToImageUrl: replyToImageUrl,
      replyToType: replyToType,
      forwardedFrom: forwardedFrom,
    );
  }

  bool isContact(String uid) {
    return _contacts.any((c) => c.uid == uid);
  }

  Future<void> toggleReaction({
    required String receiverId,
    required String messageId,
    required String emoji,
  }) async {
    await _chatService.toggleReaction(
      receiverId: receiverId,
      messageId: messageId,
      emoji: emoji,
    );
  }

  Future<void> toggleGroupReaction({
    required String groupId,
    required String messageId,
    required String emoji,
  }) async {
    await _chatService.toggleGroupReaction(
      groupId: groupId,
      messageId: messageId,
      emoji: emoji,
    );
  }

  Future<void> togglePinChat(String receiverId, bool pin) async {
    await _chatService.togglePinChat(receiverId, pin);
  }

  Future<void> toggleMuteChat(String receiverId, bool mute) async {
    await _chatService.toggleMuteChat(receiverId, mute);
  }

  Future<void> togglePinGroup(String groupId, bool pin) async {
    await _chatService.togglePinGroup(groupId, pin);
  }

  Future<void> setDisappearingTimer(String receiverId, int? hours) async {
    await _chatService.setDisappearingTimer(receiverId, hours);
  }

  Future<void> sendPoll({
    required String receiverId,
    required String question,
    required List<String> options,
  }) async {
    await _chatService.sendPoll(
      receiverId: receiverId,
      question: question,
      options: options,
    );
  }

  Future<void> votePoll({
    required String receiverId,
    required String messageId,
    required int optionIndex,
  }) async {
    await _chatService.votePoll(
      receiverId: receiverId,
      messageId: messageId,
      optionIndex: optionIndex,
    );
  }

  Future<void> blockUser(String uid) async {
    await _chatService.blockUser(uid);
  }

  Future<void> unblockUser(String uid) async {
    await _chatService.unblockUser(uid);
  }
}
