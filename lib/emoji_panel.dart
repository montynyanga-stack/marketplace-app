import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const stickerList = [
  '👍', '❤️', '😂', '😮', '😢', '🙏', '🔥', '🎉',
  '👌', '😍', '🤝', '💯', '😎', '🤔', '👏', '🥳',
  '😭', '🙌', '💪', '😅', '🤣', '😘', '😡', '👋',
];

class EmojiPanel extends StatelessWidget {
  final void Function(String) onEmoji;
  final void Function(String) onSticker;
  const EmojiPanel({super.key, required this.onEmoji, required this.onSticker});

  Widget stickers() {
    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4, mainAxisSpacing: 4, crossAxisSpacing: 4),
      itemCount: stickerList.length,
      itemBuilder: (_, i) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onSticker(stickerList[i]),
        child: Center(
            child: Text(stickerList[i], style: const TextStyle(fontSize: 44))),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 300,
      child: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            const TabBar(tabs: [
              Tab(icon: Icon(LucideIcons.smile), text: 'Emoji'),
              Tab(icon: Icon(LucideIcons.sticker), text: 'Stickers'),
            ]),
            Expanded(
              child: TabBarView(
                children: [
                  EmojiPicker(
                    onEmojiSelected: (category, emoji) => onEmoji(emoji.emoji),
                    config: const Config(height: 240),
                  ),
                  stickers(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
