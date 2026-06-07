import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/chat_user.dart';
import '../models/group_model.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/theme_provider.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../widgets/user_tile.dart';
import '../widgets/shimmer_loading.dart';
import 'chat_screen.dart';
import 'group_chat_screen.dart';
import 'profile_screen.dart';
import 'status_screen.dart';
import 'create_group_screen.dart';
import 'pin_setup_screen.dart';
import 'login_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final AuthService _authService = AuthService();
  int _selectedIndex = 0;
  final _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isSearching = false;
  final _chatSearchController = TextEditingController();
  String _chatSearchQuery = '';

  static const Color _primaryColor = Color(0xFF6C63FF);
  static const Color _secondaryColor = Color(0xFF00E5FF);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authService.updateUserStatus(true);
    context.read<ChatProvider>().loadChats();
    context.read<ChatProvider>().loadUsers();
    context.read<ChatProvider>().loadContacts();
    context.read<ChatProvider>().loadGroups();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _chatSearchController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _authService.updateUserStatus(true);
    } else {
      _authService.updateUserStatus(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final auth = context.watch<AuthProviderModel>();
    final isDark = themeProvider.isDarkMode;

    return Scaffold(
      appBar: _buildAppBar(isDark, auth),
      body: _selectedIndex == 0
          ? _buildChats()
          : _selectedIndex == 1
              ? const StatusScreen()
              : _selectedIndex == 2
                  ? _buildContacts()
                  : _buildSettings(isDark, themeProvider),
      bottomNavigationBar: _buildBottomNav(isDark),
      floatingActionButton: _selectedIndex == 0
          ? _buildFab(isDark)
          : _selectedIndex == 1
              ? FloatingActionButton(
                  onPressed: () {},
                  backgroundColor: _primaryColor,
                  foregroundColor: Colors.white,
                  child: const Icon(Icons.edit),
                )
              : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
    );
  }

  PreferredSizeWidget _buildAppBar(bool isDark, AuthProviderModel auth) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(kToolbarHeight),
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: _isSearching ? 20 : 0,
            sigmaY: _isSearching ? 20 : 0,
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            decoration: BoxDecoration(
              color: _isSearching
                  ? (isDark ? const Color(0xFF1A1A2E) : Colors.white).withValues(alpha: 0.85)
                  : Colors.transparent,
              border: _isSearching
                  ? Border.all(color: Colors.white.withValues(alpha: 0.1))
                  : null,
            ),
            child: AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              leading: _isSearching
                  ? IconButton(
                      icon: Icon(Icons.arrow_back,
                          color: isDark ? Colors.white : Colors.black87),
                      onPressed: () {
                        setState(() {
                          _isSearching = false;
                          _chatSearchController.clear();
                          _chatSearchQuery = '';
                        });
                      },
                    )
                  : null,
              title: _isSearching
                  ? Container(
                      height: 40,
                      decoration: BoxDecoration(
                        color: (isDark ? Colors.white : Colors.black)
                            .withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(25),
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.15)),
                      ),
                      child: TextField(
                        controller: _chatSearchController,
                        autofocus: true,
                        style: TextStyle(
                            color: isDark ? Colors.white : Colors.black87),
                        decoration: InputDecoration(
                          hintText: 'Search chats...',
                          hintStyle: TextStyle(
                              color: isDark ? Colors.white38 : Colors.black38),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                        ),
                        onChanged: (v) =>
                            setState(() => _chatSearchQuery = v),
                      ),
                    )
                  : ShaderMask(
                      shaderCallback: (bounds) => const LinearGradient(
                        colors: [Color(0xFF6C63FF), Color(0xFF00E5FF)],
                      ).createShader(bounds),
                      child: const Text(
                        'Nexo',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 22,
                          color: Colors.white,
                        ),
                      ),
                    ),
              actions: _isSearching
                  ? [
                      if (_chatSearchQuery.isNotEmpty)
                        IconButton(
                          icon: Icon(Icons.clear,
                              color: isDark ? Colors.white : Colors.black87),
                          onPressed: () {
                            _chatSearchController.clear();
                            setState(() => _chatSearchQuery = '');
                          },
                        ),
                    ]
                  : [
                      IconButton(
                        icon: Icon(Icons.search,
                            color: isDark ? Colors.white70 : Colors.black54),
                        onPressed: () =>
                            setState(() => _isSearching = true),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const ProfileScreen()),
                        ),
                        child: CircleAvatar(
                          radius: 16,
                          backgroundImage:
                              auth.user?.photoURL.isNotEmpty == true
                                  ? ChatService.imageProvider(
                                      auth.user!.photoURL)
                                  : null,
                          child: auth.user?.photoURL.isEmpty ?? true
                              ? Icon(Icons.person,
                                  size: 16,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black54)
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBottomNav(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1A2E) : Colors.white,
        border: Border(
          top: BorderSide(
            color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _navItem(Icons.chat_bubble_rounded, 'Chats', 0, isDark),
              _navItem(Icons.circle, 'Status', 1, isDark),
              _navItem(Icons.people_rounded, 'Contacts', 2, isDark),
              _navItem(Icons.settings_rounded, 'Settings', 3, isDark),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(IconData icon, String label, int index, bool isDark) {
    final selected = _selectedIndex == index;
    return GestureDetector(
      onTap: () => setState(() => _selectedIndex = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? _primaryColor.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 24,
              color: selected ? _primaryColor : (isDark ? Colors.white38 : Colors.black38),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                color: selected ? _primaryColor : (isDark ? Colors.white38 : Colors.black38),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFab(bool isDark) {
    return SizedBox(
      width: 56,
      height: 56,
      child: FloatingActionButton(
        onPressed: () => _showNewChatSheet(context, isDark),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF6C63FF), Color(0xFF00E5FF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: _primaryColor.withValues(alpha: 0.4),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(Icons.add, color: Colors.white, size: 28),
        ),
      ),
    );
  }

  void _showNewChatSheet(BuildContext context, bool isDark) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
          top: 20,
          bottom: MediaQuery.of(context).padding.bottom + 20,
        ),
        decoration: BoxDecoration(
          color: (isDark ? const Color(0xFF1A1A2E) : Colors.white)
              .withValues(alpha: 0.95),
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(25)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: _primaryColor,
                  child: const Icon(Icons.chat, color: Colors.white),
                ),
                title: const Text('New Chat',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Start a new conversation',
                    style: TextStyle(fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _selectedIndex = 2);
                },
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: _secondaryColor,
                  child: const Icon(Icons.group, color: Colors.white),
                ),
                title: const Text('New Group',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Create a group chat',
                    style: TextStyle(fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const CreateGroupScreen()),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showChatLongPressMenu(
      BuildContext context, _ChatListItem item, String? partnerId) {
    final chatProvider = context.read<ChatProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
          top: 12,
          bottom: MediaQuery.of(context).padding.bottom + 12,
        ),
        decoration: BoxDecoration(
          color: (isDark ? const Color(0xFF1A1A2E) : Colors.white)
              .withValues(alpha: 0.95),
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(25)),
        ),
        child: SafeArea(
          child: Wrap(
            children: [
              if (item.isGroup) ...[
                ListTile(
                  leading: Icon(
                    item.group!.isPinned
                        ? Icons.push_pin
                        : Icons.push_pin_outlined,
                    color: _primaryColor,
                  ),
                  title: Text(item.group!.isPinned
                      ? 'Unpin group'
                      : 'Pin group'),
                  onTap: () {
                    Navigator.pop(ctx);
                    chatProvider
                        .togglePinGroup(item.group!.id, !item.group!.isPinned);
                  },
                ),
              ] else ...[
                ListTile(
                  leading: Icon(
                    item.chat!['pinnedBy_$_currentUserId'] == true
                        ? Icons.push_pin
                        : Icons.push_pin_outlined,
                    color: _primaryColor,
                  ),
                  title: Text(
                      item.chat!['pinnedBy_$_currentUserId'] == true
                          ? 'Unpin chat'
                          : 'Pin chat'),
                  onTap: () {
                    Navigator.pop(ctx);
                    chatProvider.togglePinChat(
                        partnerId!,
                        item.chat!['pinnedBy_$_currentUserId'] != true);
                  },
                ),
                ListTile(
                  leading: Icon(
                    item.chat!['mutedBy_$_currentUserId'] == true
                        ? Icons.notifications_off
                        : Icons.notifications_outlined,
                    color: Colors.orange,
                  ),
                  title: Text(
                      item.chat!['mutedBy_$_currentUserId'] == true
                          ? 'Unmute'
                          : 'Mute notifications'),
                  onTap: () {
                    Navigator.pop(ctx);
                    chatProvider.toggleMuteChat(
                        partnerId!,
                        item.chat!['mutedBy_$_currentUserId'] != true);
                  },
                ),
                ListTile(
                  leading:
                      const Icon(Icons.delete_outline, color: Colors.red),
                  title: const Text('Delete chat',
                      style: TextStyle(color: Colors.red)),
                  onTap: () {
                    Navigator.pop(ctx);
                    chatProvider.clearChat(partnerId!);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Chat cleared'),
                          backgroundColor: Colors.red),
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.block, color: Colors.red),
                  title: const Text('Block user',
                      style: TextStyle(color: Colors.red)),
                  onTap: () {
                    Navigator.pop(ctx);
                    chatProvider.blockUser(partnerId!);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('User blocked'),
                          backgroundColor: Colors.red),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  final _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';

  Widget _buildChats() {
    final chatProvider = context.watch<ChatProvider>();
    final chats = chatProvider.chats;
    final groups = chatProvider.groups;

    if (!chatProvider.chatsLoaded) {
      return const ChatListShimmer();
    }

    if (chats.isEmpty && groups.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.chat_bubble_outline,
              size: 80,
              color: Colors.grey[400],
            ),
            const SizedBox(height: 16),
            Text(
              'No chats yet',
              style: TextStyle(
                fontSize: 18,
                color: Colors.grey[400],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Start a new conversation',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[500],
              ),
            ),
          ],
        ),
      );
    }

    final allUsers = chatProvider.users;
    final partnerCache = {for (final u in allUsers) u.uid: u};

    final combined = <_ChatListItem>[];
    for (final group in groups) {
      combined.add(_ChatListItem(
        isGroup: true,
        group: group,
        chat: null,
        time: group.lastMessageTime ?? DateTime(0),
      ));
    }
    for (final chat in chats) {
      final chatTime =
          (chat['lastMessageTime'] as Timestamp?)?.toDate() ?? DateTime(0);
      combined.add(_ChatListItem(
        isGroup: false,
        group: null,
        chat: chat,
        time: chatTime,
      ));
    }
    combined.sort((a, b) => b.time.compareTo(a.time));

    final filtered = _isSearching && _chatSearchQuery.isNotEmpty
        ? combined.where((item) {
            if (item.isGroup) {
              return item.group!.name
                  .toLowerCase()
                  .contains(_chatSearchQuery.toLowerCase());
            }
            final chatMap = item.chat!;
            final pid = chatProvider.getChatPartnerId(chatMap);
            final usr = partnerCache[pid];
            return usr?.name
                    .toLowerCase()
                    .contains(_chatSearchQuery.toLowerCase()) ??
                false;
          }).toList()
        : combined;

    return ListView.builder(
      padding: const EdgeInsets.only(top: 8),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final item = filtered[index];
        if (item.isGroup) {
          final group = item.group!;
          final groupMsg = group.lastMessage;
          final groupDisplayText = groupMsg.isEmpty
              ? (group.lastMessageType == 'image'
                  ? '📷 Photo'
                  : group.lastMessageType == 'video'
                      ? '🎬 Video'
                      : group.lastMessageType == 'audio'
                          ? '🎤 Voice message'
                          : group.lastMessageType == 'file'
                              ? '📎 File'
                              : '')
              : groupMsg;
          return UserTile(
            user: ChatUser(
              uid: group.id,
              name: group.name,
              photoURL: group.photoURL,
            ),
            lastMessage: groupDisplayText,
            lastMessageTime: group.lastMessageTime,
            isPinned: group.isPinned,
            isMuted: group.isMuted,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => GroupChatScreen(
                    groupId: group.id,
                    groupName: group.name,
                  ),
                ),
              );
            },
            onLongPress: () => _showChatLongPressMenu(context, item, null),
          );
        }

        final chat = item.chat!;
        final partnerId = chatProvider.getChatPartnerId(chat);
        final user = partnerCache[partnerId];
        if (user == null) {
          chatProvider.getUser(partnerId).then((u) {
            if (u != null && mounted) {
              partnerCache[partnerId] = u;
              setState(() {});
            }
          });
        }
        final unreadCount =
            (chat['unreadCount_$_currentUserId'] as int?) ?? 0;
        final msgType = chat['lastMessageType'] as String? ?? 'text';
        final displayMsg = chat['lastMessage'] ?? '';
        final displayText = (displayMsg as String).isEmpty
            ? (msgType == 'image'
                ? '📷 Photo'
                : msgType == 'video'
                    ? '🎬 Video'
                    : msgType == 'audio'
                        ? '🎤 Voice message'
                        : msgType == 'file'
                            ? '📎 File'
                            : '')
            : displayMsg;
        return UserTile(
          user: user ?? ChatUser(uid: partnerId, name: 'Loading...'),
          lastMessage: displayText,
          lastMessageTime: (chat['lastMessageTime'] as dynamic)?.toDate(),
          unreadCount: unreadCount,
          isPinned: chat['pinnedBy_$_currentUserId'] == true,
          isMuted: chat['mutedBy_$_currentUserId'] == true,
          onTap: user != null
              ? () {
                  chatProvider.setSelectedUser(user);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(user: user),
                    ),
                  );
                }
              : () {},
          onLongPress: () =>
              _showChatLongPressMenu(context, item, partnerId),
        );
      },
    );
  }

  Widget _buildContacts() {
    final chatProvider = context.watch<ChatProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (!chatProvider.usersLoaded) {
      return const ChatListShimmer();
    }
    final allUsers = chatProvider.users.where((u) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return u.name.toLowerCase().contains(q) ||
          u.phoneNumber.toLowerCase().contains(q) ||
          u.email.toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Search contacts...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: isDark
                  ? const Color(0xFF2A3942).withValues(alpha: 0.5)
                  : Colors.white.withValues(alpha: 0.5),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(30),
                borderSide: BorderSide.none,
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
        ),
        Expanded(
          child: allUsers.isEmpty
              ? Center(
                  child: Text(
                    _searchQuery.isNotEmpty
                        ? 'No users found'
                        : 'No users available',
                    style: TextStyle(
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(top: 8),
                  itemCount: allUsers.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return StreamBuilder<QuerySnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('requests')
                            .where('to',
                                isEqualTo:
                                    FirebaseAuth.instance.currentUser!.uid)
                            .where('status', isEqualTo: 'pending')
                            .snapshots(),
                        builder: (ctx, snap) {
                          final requests = snap.data?.docs ?? [];
                          if (requests.isEmpty) {
                            return const SizedBox.shrink();
                          }
                          return Container(
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 4),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  Color(0xFF6C63FF),
                                  Color(0xFF3F51B5)
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: BackdropFilter(
                                filter: ImageFilter.blur(
                                    sigmaX: 10, sigmaY: 10),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white
                                        .withValues(alpha: 0.05),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 8),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            16, 4, 16, 4),
                                        child: Text(
                                          'Pending requests (${requests.length})',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white
                                                .withValues(alpha: 0.9),
                                          ),
                                        ),
                                      ),
                                      ...requests.map((doc) {
                                        final data =
                                            doc.data() as Map<String, dynamic>;
                                        final fromUid =
                                            data['from'] as String;
                                        return FutureBuilder<ChatUser?>(
                                          future: chatProvider
                                              .getUser(fromUid),
                                          builder: (ctx, userSnap) {
                                            final reqUser = userSnap.data;
                                            if (reqUser == null) {
                                              return const SizedBox
                                                  .shrink();
                                            }
                                            return ListTile(
                                              leading: CircleAvatar(
                                                backgroundImage: reqUser
                                                        .photoURL.isNotEmpty
                                                    ? ChatService
                                                        .imageProvider(
                                                            reqUser.photoURL)
                                                    : null,
                                                child: reqUser
                                                        .photoURL.isEmpty
                                                    ? const Icon(Icons.person,
                                                        color: Colors.white)
                                                    : null,
                                              ),
                                              title: Text(
                                                reqUser.name,
                                                style: const TextStyle(
                                                    color: Colors.white),
                                              ),
                                              subtitle: const Text(
                                                'Wants to connect',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.white70,
                                                ),
                                              ),
                                              trailing: Row(
                                                mainAxisSize:
                                                    MainAxisSize.min,
                                                children: [
                                                  IconButton(
                                                    icon:
                                                        const Icon(Icons.check_circle,
                                                            color: Color(
                                                                0xFF25D366)),
                                                    onPressed:
                                                        () async {
                                                      await chatProvider
                                                          .acceptFriendRequest(
                                                              fromUid);
                                                      if (context
                                                          .mounted) {
                                                        ScaffoldMessenger.of(
                                                                context)
                                                            .showSnackBar(
                                                          const SnackBar(
                                                            content: Text(
                                                                'Request accepted'),
                                                            backgroundColor:
                                                                Color(
                                                                    0xFF25D366),
                                                          ),
                                                        );
                                                      }
                                                    },
                                                  ),
                                                  IconButton(
                                                    icon: const Icon(
                                                        Icons.cancel,
                                                        color: Colors.red),
                                                    onPressed:
                                                        () async {
                                                      await chatProvider
                                                          .rejectFriendRequest(
                                                              fromUid);
                                                    },
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                        );
                                      }),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    }
                    final user = allUsers[index - 1];
                    final isContact = chatProvider.isContact(user.uid);
                    return GestureDetector(
                      onLongPress: () {
                        showModalBottomSheet(
                          context: context,
                          backgroundColor: Colors.transparent,
                          builder: (ctx) => Container(
                            padding: EdgeInsets.only(
                              top: 12,
                              bottom: MediaQuery.of(context).padding.bottom +
                                  12,
                            ),
                            decoration: BoxDecoration(
                              color: (isDark
                                      ? const Color(0xFF1A1A2E)
                                      : Colors.white)
                                  .withValues(alpha: 0.95),
                              borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(25)),
                            ),
                            child: SafeArea(
                              child: Wrap(
                                children: [
                                  if (isContact)
                                    ListTile(
                                      leading: const Icon(
                                          Icons.person_remove,
                                          color: Colors.red),
                                      title: const Text(
                                        'Remove from contacts',
                                        style:
                                            TextStyle(color: Colors.red),
                                      ),
                                      onTap: () async {
                                        Navigator.pop(ctx);
                                        await chatProvider
                                            .removeContact(user.uid);
                                      },
                                    ),
                                  ListTile(
                                    leading: const Icon(Icons.block,
                                        color: Colors.red),
                                    title: const Text('Block user',
                                        style:
                                            TextStyle(color: Colors.red)),
                                    onTap: () async {
                                      Navigator.pop(ctx);
                                      await chatProvider
                                          .blockUser(user.uid);
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content:
                                                Text('User blocked'),
                                            backgroundColor: Colors.red,
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundImage: user.photoURL.isNotEmpty
                              ? ChatService.imageProvider(user.photoURL)
                              : null,
                          child: user.photoURL.isEmpty
                              ? const Icon(Icons.person,
                                  color: Colors.white)
                              : null,
                        ),
                        title: Text(
                          user.name.isNotEmpty
                              ? user.name
                              : user.phoneNumber,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          isContact ? 'In your contacts' : user.status,
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey),
                        ),
                        trailing: isContact
                            ? IconButton(
                                icon: Icon(Icons.chat,
                                    color: isDark
                                        ? const Color(0xFF00A884)
                                        : const Color(0xFF075E54)),
                                onPressed: () {
                                  chatProvider.setSelectedUser(user);
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ChatScreen(user: user),
                                    ),
                                  );
                                },
                              )
                            : FutureBuilder<String?>(
                                future: chatProvider
                                    .getFriendRequestStatus(user.uid),
                                builder: (ctx, snap) {
                                  final status = snap.data;
                                  if (status == 'pending') {
                                    return Icon(
                                        Icons.hourglass_empty,
                                        color: isDark
                                            ? Colors.white38
                                            : Colors.black38);
                                  }
                                  if (status == 'accepted') {
                                    return Icon(Icons.check,
                                        color:
            const Color(0xFF25D366));
                                  }
                                  return IconButton(
                                    icon: Icon(Icons.person_add,
                                        color: isDark
                                            ? Colors.white54
                                            : Colors.black54),
                                    onPressed: () async {
                                      await chatProvider
                                          .sendFriendRequest(user.uid);
                                      if (mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                                'Request sent to ${user.name}'),
                                            duration:
                                                const Duration(seconds: 2),
                                          ),
                                        );
                                      }
                                    },
                                  );
                                },
                              ),
                        onTap: isContact
                            ? () {
                                chatProvider.setSelectedUser(user);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        ChatScreen(user: user),
                                  ),
                                );
                              }
                            : () {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                        'Send friend request to ${user.name} first'),
                                    duration: const Duration(seconds: 2),
                                  ),
                                );
                              },
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSettings(bool isDark, ThemeProvider themeProvider) {
    final size = MediaQuery.of(context).size;

    return SingleChildScrollView(
      padding: EdgeInsets.all(size.width * 0.04),
      child: Column(
        children: [
          SizedBox(height: size.height * 0.015),
          _glassContainer(
            isDark: isDark,
            child: Column(
              children: [
                _settingTile(
                  isDark: isDark,
                  icon: isDark ? Icons.light_mode : Icons.dark_mode,
                  title: 'Dark Mode',
                  trailing: Switch.adaptive(
                    value: isDark,
                    onChanged: (_) => themeProvider.toggleTheme(),
                    activeTrackColor: _primaryColor,
                  ),
                ),
                Divider(
                    height: 1,
                    color: isDark ? Colors.white10 : Colors.black12),
                _settingTile(
                  isDark: isDark,
                  icon: Icons.lock_outline,
                  title: 'App Lock',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const PinSetupScreen()),
                  ),
                ),
                Divider(
                    height: 1,
                    color: isDark ? Colors.white10 : Colors.black12),
                _settingTile(
                  isDark: isDark,
                  icon: Icons.info,
                  title: 'About',
                  onTap: () => _showAboutDialog(context, isDark),
                ),
              ],
            ),
          ),
          SizedBox(height: size.height * 0.03),
          _glassContainer(
            isDark: isDark,
            padding: EdgeInsets.zero,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () async {
                await context.read<AuthProviderModel>().signOut();
                if (context.mounted) {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(
                        builder: (_) => const LoginScreen()),
                    (route) => false,
                  );
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Icon(Icons.logout, color: Colors.red[400]),
                    const SizedBox(width: 16),
                    Text(
                      'Sign Out',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.red[400],
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    Icon(Icons.chevron_right, color: Colors.red[400]),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(height: size.height * 0.02),
          Text(
            'Nexo v1.0.0',
            style: TextStyle(
              color: isDark ? Colors.white38 : Colors.black38,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _glassContainer({
    required bool isDark,
    required Widget child,
    EdgeInsetsGeometry? padding,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: double.infinity,
          padding: padding ?? const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: isDark
                ? Colors.white.withValues(alpha: 0.05)
                : Colors.white.withValues(alpha: 0.3),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.white.withValues(alpha: 0.5),
            ),
          ),
          child: child,
        ),
      ),
    );
  }

  Widget _settingTile({
    required bool isDark,
    required IconData icon,
    required String title,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: _primaryColor, size: 24),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
            if (trailing != null)
              trailing
            else
              Icon(
                Icons.chevron_right,
                color: isDark ? Colors.white38 : Colors.black38,
              ),
          ],
        ),
      ),
    );
  }

  void _showAboutDialog(BuildContext context, bool isDark) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('About Nexo'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.chat_bubble_rounded,
              size: 48,
              color: _primaryColor,
            ),
            const SizedBox(height: 12),
            const Text('Nexo v1.0.0',
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text(
                'A modern messaging app built with Flutter & Firebase'),
            const SizedBox(height: 12),
            Text(
              '© 2026 Nexo',
              style: TextStyle(
                  color: isDark ? Colors.white38 : Colors.black38),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _ChatListItem {
  final bool isGroup;
  final GroupChat? group;
  final Map<String, dynamic>? chat;
  final DateTime time;
  _ChatListItem({
    required this.isGroup,
    this.group,
    this.chat,
    required this.time,
  });
}
