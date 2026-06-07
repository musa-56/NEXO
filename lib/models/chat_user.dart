class ChatUser {
  final String uid;
  final String name;
  final String email;
  final String phoneNumber;
  final String photoURL;
  final String status;
  final bool isOnline;
  final DateTime lastSeen;
  final DateTime createdAt;
  final List<String> blockedUsers;
  final List<String> contacts;

  ChatUser({
    required this.uid,
    this.name = '',
    this.email = '',
    this.phoneNumber = '',
    this.photoURL = '',
    this.status = 'Hey there! I am using Nexo',
    this.isOnline = false,
    DateTime? lastSeen,
    DateTime? createdAt,
    this.blockedUsers = const [],
    this.contacts = const [],
  })  : lastSeen = lastSeen ?? DateTime.now(),
        createdAt = createdAt ?? DateTime.now();

  factory ChatUser.fromMap(Map<String, dynamic> data, String uid) {
    return ChatUser(
      uid: uid,
      name: data['name'] ?? '',
      email: data['email'] ?? '',
      phoneNumber: data['phoneNumber'] ?? '',
      photoURL: data['photoURL'] ?? '',
      status: data['status'] ?? 'Hey there! I am using Nexo',
      isOnline: data['isOnline'] ?? false,
      lastSeen: (data['lastSeen'] as dynamic)?.toDate() ?? DateTime.now(),
      createdAt: (data['createdAt'] as dynamic)?.toDate() ?? DateTime.now(),
      blockedUsers: List<String>.from(data['blockedUsers'] ?? []),
      contacts: List<String>.from(data['contacts'] ?? []),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'email': email,
      'phoneNumber': phoneNumber,
      'photoURL': photoURL,
      'status': status,
      'isOnline': isOnline,
      'lastSeen': lastSeen,
      'createdAt': createdAt,
      'blockedUsers': blockedUsers,
      'contacts': contacts,
    };
  }
}
