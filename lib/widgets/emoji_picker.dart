import 'package:flutter/material.dart';

const List<String> _frequentEmojis = [
  '😀', '😂', '❤️', '😍', '🤣', '😊', '👍', '🔥',
  '😁', '💕', '✨', '🎉', '😎', '🙌', '💯', '👏',
  '😢', '😡', '🥺', '😅', '😘', '🤔', '😏', '🙄',
  '😴', '🤗', '😭', '😤', '😈', '🤩', '🥳', '😇',
  '👀', '💀', '🎂', '🍕', '☕', '⚽', '🏆', '🚀',
  '🍀', '💪', '🫶', '🤝', '✅', '❌', '⭐', '💡',
];

class EmojiPicker extends StatelessWidget {
  final void Function(String emoji) onEmojiSelected;

  const EmojiPicker({super.key, required this.onEmojiSelected});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 240,
      color: isDark ? const Color(0xFF1F2C33) : Colors.white,
      child: GridView.builder(
        padding: const EdgeInsets.all(8),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 8,
          childAspectRatio: 1,
        ),
        itemCount: _frequentEmojis.length,
        itemBuilder: (context, index) {
          return GestureDetector(
            onTap: () => onEmojiSelected(_frequentEmojis[index]),
            child: Center(
              child: Text(
                _frequentEmojis[index],
                style: const TextStyle(fontSize: 24),
              ),
            ),
          );
        },
      ),
    );
  }
}
