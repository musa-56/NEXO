import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../models/status_model.dart';

class StatusViewerScreen extends StatefulWidget {
  final List<StatusItem> userStatuses;
  const StatusViewerScreen({super.key, required this.userStatuses});

  @override
  State<StatusViewerScreen> createState() => _StatusViewerScreenState();
}

class _StatusViewerScreenState extends State<StatusViewerScreen> {
  Timer? _timer;
  double _progress = 0.0;
  int _currentIndex = 0;
  static const _duration = 5.0;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _progress = 0.0;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 50), (t) {
      _progress += 0.05 / _duration;
      if (_progress >= 1.0) {
        t.cancel();
        _nextStatus();
      }
      if (mounted) setState(() {});
    });
  }

  void _nextStatus() {
    if (_currentIndex < widget.userStatuses.length - 1) {
      setState(() { _currentIndex++; });
      _startTimer();
    } else {
      if (mounted) Navigator.pop(context);
    }
  }

  void _prevStatus() {
    if (_currentIndex > 0) {
      setState(() { _currentIndex--; });
      _startTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.userStatuses[_currentIndex];

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 8),
            Row(
              children: widget.userStatuses.asMap().entries.map((entry) {
                final idx = entry.key;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: idx < _currentIndex ? 1.0 : (idx == _currentIndex ? _progress : 0.0),
                        backgroundColor: Colors.white24,
                        color: Colors.white,
                        minHeight: 3,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundImage: status.photoURL.isNotEmpty
                        ? (status.photoURL.startsWith('data:')
                            ? MemoryImage(base64Decode(status.photoURL.split(',')[1]))
                            : NetworkImage(status.photoURL) as ImageProvider)
                        : null,
                    child: status.photoURL.isEmpty ? const Icon(Icons.person, color: Colors.white) : null,
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(status.name,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
                      Text(_timeAgo(status.timestamp),
                          style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.7))),
                    ],
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white),
                    onPressed: () { _timer?.cancel(); Navigator.pop(context); },
                  ),
                ],
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  status.type == 'image'
                      ? _buildImageContent(status)
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.all(40),
                            child: Text(status.content,
                                style: TextStyle(fontSize: 22, color: Colors.white.withValues(alpha: 0.9)),
                                textAlign: TextAlign.center),
                          ),
                        ),
                  Positioned.fill(
                    child: GestureDetector(
                      onTapUp: (details) {
                        _timer?.cancel();
                        final width = context.size!.width;
                        final x = details.localPosition.dx;
                        if (x < width * 0.4) {
                          _prevStatus();
                        } else if (x > width * 0.6) {
                          _nextStatus();
                        } else {
                          if (mounted) Navigator.pop(context);
                        }
                      },
                      onLongPress: () => _timer?.cancel(),
                      onLongPressUp: () => _startTimer(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildImageContent(StatusItem status) {
    if (status.content.startsWith('data:')) {
      return InteractiveViewer(
        child: Center(
          child: Image.memory(
            base64Decode(status.content.split(',')[1]),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.white54, size: 64),
          ),
        ),
      );
    }
    return InteractiveViewer(
      child: Center(
        child: Image.network(status.content, fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image, color: Colors.white54, size: 64)),
      ),
    );
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
