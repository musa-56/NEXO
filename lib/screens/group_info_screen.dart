import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import '../models/chat_user.dart';
import '../models/group_model.dart';
import '../providers/chat_provider.dart';
import '../services/chat_service.dart';
import '../widgets/glass_card.dart';

class GroupInfoScreen extends StatefulWidget {
  final String groupId;
  final String groupName;

  const GroupInfoScreen({
    super.key,
    required this.groupId,
    required this.groupName,
  });

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  final ChatService _chatService = ChatService();
  final _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  List<ChatUser> _participants = [];
  bool _loading = true;
  GroupChat? _group;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final groupDoc = await _chatService.getGroup(widget.groupId);
    if (groupDoc != null) {
      _group = groupDoc;
      final users = <ChatUser>[];
      for (final uid in groupDoc.participants) {
        final user = await _chatService.getUser(uid);
        if (user != null) users.add(user);
      }
      if (mounted) setState(() {
        _participants = users;
        _loading = false;
      });
    }
  }

  Future<void> _changeGroupPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final photoURL = await _chatService.uploadGroupPhoto(File(picked.path));
    if (photoURL != null) {
      await _chatService.updateGroupPhoto(widget.groupId, photoURL);
      _loadData();
    }
  }

  Future<void> _editGroupName() async {
    final controller = TextEditingController(text: widget.groupName);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Group Name'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'Enter group name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty) {
      await _chatService.updateGroupName(widget.groupId, newName);
      if (mounted) Navigator.pop(context, newName);
    }
  }

  Future<void> _editDescription() async {
    final controller = TextEditingController(text: _group?.description ?? '');
    final newDesc = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Group Description'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'Describe this group...', border: OutlineInputBorder()),
          maxLines: 3,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (newDesc != null) {
      await _chatService.updateGroupDescription(widget.groupId, newDesc);
      _loadData();
    }
  }

  Future<void> _removeParticipant(String uid) async {
    if (uid == _currentUserId) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Member'),
        content: const Text('Remove this member from the group?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _chatService.removeParticipant(widget.groupId, uid);
      _loadData();
    }
  }

  Future<void> _addParticipants() async {
    final chatProvider = context.read<ChatProvider>();
    final currentIds = _participants.map((p) => p.uid).toSet();
    final available = chatProvider.users.where((u) => !currentIds.contains(u.uid)).toList();

    final selected = await showDialog<List<ChatUser>>(
      context: context,
      builder: (ctx) {
        final selectedHere = <ChatUser>{};
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Add Members'),
            content: SizedBox(
              width: double.maxFinite,
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: available.length,
                itemBuilder: (context, index) {
                  final user = available[index];
                  final isSelected = selectedHere.contains(user);
                  return CheckboxListTile(
                    value: isSelected,
                    title: Text(user.name),
                    onChanged: (v) {
                      setDialogState(() {
                        if (v == true) selectedHere.add(user);
                        else selectedHere.remove(user);
                      });
                    },
                  );
                },
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              TextButton(
                onPressed: () => Navigator.pop(ctx, selectedHere.toList()),
                child: const Text('Add'),
              ),
            ],
          ),
        );
      },
    );
    if (selected != null && selected.isNotEmpty) {
      for (final user in selected) {
        await _chatService.addParticipant(widget.groupId, user.uid);
      }
      _loadData();
    }
  }

  Future<void> _exitGroup() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Exit Group'),
        content: const Text('Are you sure you want to exit this group?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Exit', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _chatService.removeParticipant(widget.groupId, _currentUserId);
      if (mounted) Navigator.of(context).pop('exited');
    }
  }

  Future<void> _makeAdmin(String uid) async {
    await _chatService.makeAdmin(widget.groupId, uid);
    _loadData();
  }

  Future<void> _removeAdmin(String uid) async {
    await _chatService.removeAdmin(widget.groupId, uid);
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Group Info')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                GlassCard(
                  width: double.infinity,
                  child: Column(
                    children: [
                      const SizedBox(height: 20),
                      GestureDetector(
                        onTap: _changeGroupPhoto,
                        child: Stack(
                          children: [
                            CircleAvatar(
                              radius: 48,
                              backgroundColor: isDark
                                  ? const Color(0xFF00A884).withValues(alpha: 0.2)
                                  : const Color(0xFF075E54).withValues(alpha: 0.1),
                              backgroundImage: _group?.photoURL.isNotEmpty == true
                                  ? ChatService.imageProvider(_group!.photoURL)
                                  : null,
                              child: _group?.photoURL.isEmpty ?? true
                                  ? const Icon(Icons.group, size: 48, color: Color(0xFF00A884))
                                  : null,
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00A884),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.groupName,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${_participants.length} members',
                        style: TextStyle(color: isDark ? Colors.white54 : Colors.black54),
                      ),
                      const SizedBox(height: 16),
                      ListTile(
                        leading: const Icon(Icons.edit),
                        title: const Text('Edit Group Name'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _editGroupName,
                      ),
                      ListTile(
                        leading: const Icon(Icons.description),
                        title: const Text('Group Description'),
                        subtitle: _group?.description.isNotEmpty == true
                            ? Text(_group!.description, maxLines: 2, overflow: TextOverflow.ellipsis)
                            : null,
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _editDescription,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                GlassCard(
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(
                          '${_participants.length} members',
                          style: TextStyle(
                            color: isDark ? const Color(0xFF00A884) : const Color(0xFF075E54),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.person_add, color: Colors.white),
                        ),
                        title: const Text('Add Members'),
                        onTap: _addParticipants,
                      ),
                      ..._participants.map((user) {
                        final isAdmin = _group?.admins.contains(user.uid) ?? false;
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundImage: user.photoURL.isNotEmpty
                                ? ChatService.imageProvider(user.photoURL)
                                : null,
                            child: user.photoURL.isEmpty
                                ? const Icon(Icons.person, color: Colors.white)
                                : null,
                          ),
                          title: Row(
                            children: [
                              Flexible(child: Text(user.name, overflow: TextOverflow.ellipsis)),
                              if (isAdmin) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF00A884).withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text('Admin', style: TextStyle(fontSize: 10, color: Color(0xFF00A884), fontWeight: FontWeight.w600)),
                                ),
                              ],
                            ],
                          ),
                          subtitle: user.uid == _currentUserId
                              ? Text('You', style: TextStyle(color: isDark ? const Color(0xFF00A884) : const Color(0xFF075E54)))
                              : null,
                          trailing: user.uid != _currentUserId
                              ? PopupMenuButton<String>(
                                  icon: const Icon(Icons.more_vert, size: 20),
                                  onSelected: (v) {
                                    if (v == 'remove') _removeParticipant(user.uid);
                                    else if (v == 'make_admin') _makeAdmin(user.uid);
                                    else if (v == 'remove_admin') _removeAdmin(user.uid);
                                  },
                                  itemBuilder: (_) => [
                                    if (!isAdmin)
                                      const PopupMenuItem(value: 'make_admin', child: Text('Make admin')),
                                    if (isAdmin)
                                      const PopupMenuItem(value: 'remove_admin', child: Text('Remove admin')),
                                    const PopupMenuItem(value: 'remove', child: Text('Remove from group', style: TextStyle(color: Colors.red))),
                                  ],
                                )
                              : null,
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                GlassCard(
                  width: double.infinity,
                  child: ListTile(
                    leading: Icon(Icons.exit_to_app, color: Colors.red[400]),
                    title: Text('Exit Group', style: TextStyle(color: Colors.red[400])),
                    onTap: _exitGroup,
                  ),
                ),
              ],
            ),
    );
  }
}
