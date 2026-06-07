import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import '../models/status_model.dart';
import '../services/chat_service.dart';
import 'status_viewer_screen.dart';

class StatusScreen extends StatefulWidget {
  const StatusScreen({super.key});
  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {
  final _currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
  List<StatusItem> _cachedStatuses = [];
  bool _loadedFromCache = false;

  @override
  void initState() {
    super.initState();
    _loadCache();
  }

  Future<void> _loadCache() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('statuses_cache');
    if (cached != null) {
      final list = jsonDecode(cached) as List;
      _cachedStatuses = list
          .map((e) => StatusItem.fromMap(e as Map<String, dynamic>, ''))
          .where((s) => !s.isExpired)
          .toList();
      if (mounted) setState(() => _loadedFromCache = true);
    }
  }

  Future<void> _saveCache(List<StatusItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final data = items.map((s) => s.toMap()).toList();
    await prefs.setString('statuses_cache', jsonEncode(data));
  }

  void _showAddStatusSheet() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.text_fields, color: Color(0xFF00A884)),
              title: const Text('Text status'),
              onTap: () { Navigator.pop(ctx); _addTextStatus(); },
            ),
            ListTile(
              leading: const Icon(Icons.image, color: Color(0xFF00A884)),
              title: const Text('Photo status'),
              onTap: () { Navigator.pop(ctx); _addImageStatus(); },
            ),
          ],
        ),
      ),
    );
  }

  void _addTextStatus() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('My Status'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(hintText: 'What\'s on your mind?', border: OutlineInputBorder()),
          maxLines: 3,
          maxLength: 200,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () async {
            if (controller.text.trim().isEmpty) return;
            final userDoc = await FirebaseFirestore.instance.collection('users').doc(_currentUid).get();
            final userData = userDoc.data() ?? {};
            await FirebaseFirestore.instance.collection('statuses').add({
              'uid': _currentUid,
              'name': userData['name'] ?? '',
              'photoURL': userData['photoURL'] ?? '',
              'type': 'text',
              'content': controller.text.trim(),
              'timestamp': FieldValue.serverTimestamp(),
            });
            if (context.mounted) Navigator.pop(ctx);
          }, child: const Text('Share')),
        ],
      ),
    );
  }

  void _addImageStatus() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 50);
    if (picked == null) return;
    final file = File(picked.path);
    String content;
    try {
      final ref = FirebaseStorage.instance
          .ref()
          .child('status_images/${DateTime.now().millisecondsSinceEpoch}.jpg');
      final uploadTask = await ref.putFile(file);
      content = await uploadTask.ref.getDownloadURL();
    } catch (e) {
      final bytes = await file.readAsBytes();
      final base64Str = base64Encode(bytes);
      content = 'data:image/jpeg;base64,$base64Str';
    }
    final userDoc = await FirebaseFirestore.instance.collection('users').doc(_currentUid).get();
    final userData = userDoc.data() ?? {};
    await FirebaseFirestore.instance.collection('statuses').add({
      'uid': _currentUid,
      'name': userData['name'] ?? '',
      'photoURL': userData['photoURL'] ?? '',
      'type': 'image',
      'content': content,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _cleanExpired() async {
    final cutoff = DateTime.now().subtract(const Duration(hours: 24));
    final expired = await FirebaseFirestore.instance
        .collection('statuses')
        .where('timestamp', isLessThan: cutoff)
        .get();
    final batch = FirebaseFirestore.instance.batch();
    for (var doc in expired.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.of(context).size;

    _cleanExpired();

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('statuses')
          .orderBy('timestamp', descending: false)
          .snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) {
          if (_loadedFromCache && _cachedStatuses.isNotEmpty) {
            return _buildStatusList(isDark, size, _cachedStatuses);
          }
          return const Center(child: CircularProgressIndicator());
        }

        final statusesByUser = <String, List<StatusItem>>{};
        for (var doc in snap.data!.docs) {
          final data = doc.data() as Map<String, dynamic>;
          final item = StatusItem.fromMap(data, doc.id);
          if (!item.isExpired) {
            statusesByUser.putIfAbsent(item.uid, () => []).add(item);
          }
        }

        final allItems = statusesByUser.values.expand((l) => l).toList();
        _saveCache(allItems);

        return _buildStatusList(isDark, size, allItems);
      },
    );
  }

  Widget _buildStatusList(bool isDark, Size size, List<StatusItem> allItems) {
    final statusesByUser = <String, List<StatusItem>>{};
    for (final item in allItems) {
      statusesByUser.putIfAbsent(item.uid, () => []).add(item);
    }
    final myStatuses = statusesByUser.remove(_currentUid) ?? [];

    return ListView(
      padding: EdgeInsets.all(size.width * 0.04),
      children: [
        Card(
          child: ListTile(
            leading: Stack(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundImage: myStatuses.isNotEmpty && myStatuses.first.type == 'image'
                      ? _imageProvider(myStatuses.first.content)
                      : null,
                  child: myStatuses.isEmpty ? const Icon(Icons.person, color: Colors.white, size: 28) : null,
                ),
                if (myStatuses.isNotEmpty)
                  Positioned(
                    bottom: 0, right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                        color: Color(0xFF00A884),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.add, size: 14, color: Colors.white),
                    ),
                  ),
              ],
            ),
            title: Text('My Status', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
              myStatuses.isNotEmpty
                  ? '${myStatuses.length} ${myStatuses.length == 1 ? 'status' : 'statuses'}'
                  : 'Tap to add status update',
              style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.add, color: Color(0xFF00A884)),
              onPressed: _showAddStatusSheet,
            ),
            onTap: myStatuses.isNotEmpty
                ? () => Navigator.push(context, MaterialPageRoute(
                    builder: (_) => StatusViewerScreen(userStatuses: myStatuses)))
                : _showAddStatusSheet,
          ),
        ),
        SizedBox(height: size.height * 0.02),
        Text('Recent updates',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                color: isDark ? Colors.white54 : Colors.black54)),
        const SizedBox(height: 8),
        if (statusesByUser.isEmpty && myStatuses.isEmpty)
          Center(
            child: Padding(
              padding: EdgeInsets.only(top: size.height * 0.1),
              child: Column(
                children: [
                  Icon(Icons.info_outline, size: 48, color: isDark ? Colors.white24 : Colors.black12),
                  const SizedBox(height: 12),
                  Text('No recent statuses',
                      style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)),
                  const SizedBox(height: 4),
                  Text('Tap + to add your first status',
                      style: TextStyle(fontSize: 12, color: isDark ? Colors.white24 : Colors.black26)),
                ],
              ),
            ),
          )
        else
          ...statusesByUser.entries.map((entry) {
            final statuses = entry.value;
            final first = statuses.first;
            return ListTile(
              leading: CircleAvatar(
                radius: 24,
                backgroundImage: first.photoURL.isNotEmpty
                    ? ChatService.imageProvider(first.photoURL)
                    : null,
                child: first.photoURL.isEmpty ? const Icon(Icons.person, color: Colors.white) : null,
              ),
              title: Text(first.name, style: const TextStyle(fontWeight: FontWeight.w500)),
              subtitle: Text(
                '${statuses.length} ${statuses.length == 1 ? 'status' : 'statuses'} · ${_timeAgo(first.timestamp)}',
                style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54),
              ),
              onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => StatusViewerScreen(userStatuses: statuses))),
            );
          }),
      ],
    );
  }

  ImageProvider _imageProvider(String url) {
    if (url.startsWith('data:')) {
      return MemoryImage(base64Decode(url.split(',')[1]));
    }
    return NetworkImage(url);
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
