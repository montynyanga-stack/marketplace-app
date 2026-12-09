import 'package:flutter/material.dart';

const emojiList = [
  '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣', '😊', '😇', '🙂', '😉',
  '😍', '🥰', '😘', '😋', '😜', '🤪', '😎', '🤩', '🥳', '😏', '😒', '😞',
  '😔', '😟', '😕', '🙁', '😣', '😖', '😫', '😩', '😢', '😭', '😤', '😠',
  '😡', '🤯', '😳', '😱', '😨', '😰', '🤗', '🤔', '🤭', '🤫', '😶', '😐',
  '😬', '🙄', '😯', '😴', '🤤', '😷', '🤒', '🤕', '🤢', '🤮', '🥵', '🥶',
  '👍', '👎', '👌', '✌️', '🤞', '🤝', '👏', '🙌', '🙏', '💪', '👋', '🤙',
  '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '💔', '💯', '🔥', '✨', '🎉',
  '✅', '❌', '⭐', '💰', '📱', '🛍️', '🚚', '📦', '🏠', '🍗', '🍔', '☕',
];

const stickerList = [
  '👍', '❤️', '😂', '😮', '😢', '🙏', '🔥', '🎉',
  '👌', '😍', '🤝', '💯', '😎', '🤔', '👏', '🥳',
  '😭', '🙌', '💪', '😅', '🤣', '😘', '😡', '👋',
];

class EmojiPanel extends StatelessWidget {
  final void Function(String) onEmoji;
  final void Function(String) onSticker;
  const EmojiPanel({super.key, required this.onEmoji, required this.onSticker});

  Widget grid(List<String> items, int cols, double size,
      void Function(String) onTap) {
    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols, mainAxisSpacing: 4, crossAxisSpacing: 4),
      itemCount: items.length,
      itemBuilder: (_, i) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onTap(items[i]),
        child: Center(child: Text(items[i], style: TextStyle(fontSize: size))),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 280,
      child: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            const TabBar(tabs: [
              Tab(icon: Icon(Icons.emoji_emotions_outlined), text: 'Emoji'),
              Tab(icon: Icon(Icons.sticky_note_2_outlined), text: 'Stickers'),
            ]),
            Expanded(
              child: TabBarView(
                children: [
                  grid(emojiList, 8, 26, onEmoji),
                  grid(stickerList, 4, 44, onSticker),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
