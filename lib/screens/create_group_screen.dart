import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import '../models/chat_user.dart';
import '../providers/chat_provider.dart';
import '../services/chat_service.dart';
import 'group_chat_screen.dart';

class CreateGroupScreen extends StatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  final _nameController = TextEditingController();
  final _searchController = TextEditingController();
  final ChatService _chatService = ChatService();
  final List<ChatUser> _selected = [];
  String _searchQuery = '';
  File? _groupPhoto;

  @override
  void initState() {
    super.initState();
    context.read<ChatProvider>().loadUsers();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickGroupPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked != null) {
      setState(() => _groupPhoto = File(picked.path));
    }
  }

  Future<void> _createGroup() async {
    if (_nameController.text.trim().isEmpty || _selected.length < 2) return;

    String? photoURL;
    if (_groupPhoto != null) {
      photoURL = await _chatService.uploadGroupPhoto(_groupPhoto!);
    }

    final groupId = await _chatService.createGroup(
      name: _nameController.text.trim(),
      participants: _selected.map((u) => u.uid).toList(),
      photoURL: photoURL,
    );

    if (groupId != null && mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => GroupChatScreen(
            groupId: groupId,
            groupName: _nameController.text.trim(),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final chatProvider = context.watch<ChatProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allUsers = chatProvider.users.where((u) {
      if (_searchQuery.isEmpty) return true;
      return u.name.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('New Group'),
        actions: [
          if (_selected.length >= 2)
            TextButton(
              onPressed: _createGroup,
              child: const Text('Create', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _pickGroupPhoto,
            child: CircleAvatar(
              radius: 40,
              backgroundColor: isDark ? const Color(0xFF2A3942) : Colors.grey[200],
              backgroundImage: _groupPhoto != null ? FileImage(_groupPhoto!) : null,
              child: _groupPhoto == null
                  ? const Icon(Icons.camera_alt, size: 32, color: Color(0xFF00A884))
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
              controller: _nameController,
              decoration: InputDecoration(
                hintText: 'Group name',
                prefixIcon: const Icon(Icons.group),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
            ),
          ),
          if (_selected.isNotEmpty)
            Container(
              height: 80,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _selected.length,
                itemBuilder: (context, index) {
                  final user = _selected[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Chip(
                      avatar: CircleAvatar(
                        radius: 16,
                        backgroundImage: user.photoURL.isNotEmpty
                            ? ChatService.imageProvider(user.photoURL)
                            : null,
                        child: user.photoURL.isEmpty
                            ? const Icon(Icons.person, size: 16, color: Colors.white)
                            : null,
                      ),
                      label: Text(user.name, style: const TextStyle(fontSize: 12)),
                      onDeleted: () => setState(() => _selected.remove(user)),
                    ),
                  );
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search users...',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: isDark
                    ? const Color(0xFF2A3942).withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.5),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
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
                          : 'No other users available',
                      style: TextStyle(color: isDark ? Colors.white38 : Colors.black38),
                    ),
                  )
                : ListView.builder(
                    itemCount: allUsers.length,
                    itemBuilder: (context, index) {
                      final user = allUsers[index];
                      final isSelected = _selected.contains(user);
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundImage: user.photoURL.isNotEmpty
                              ? ChatService.imageProvider(user.photoURL)
                              : null,
                          child: user.photoURL.isEmpty
                              ? const Icon(Icons.person, color: Colors.white)
                              : null,
                        ),
                        title: Text(user.name, overflow: TextOverflow.ellipsis),
                        trailing: isSelected
                            ? const Icon(Icons.check_circle, color: Color(0xFF00A884))
                            : const Icon(Icons.circle_outlined),
                        onTap: () {
                          setState(() {
                            if (isSelected) {
                              _selected.remove(user);
                            } else {
                              _selected.add(user);
                            }
                          });
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
