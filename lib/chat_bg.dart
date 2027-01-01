import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ChatBg {
  final Color? color;
  final Uint8List? image;
  const ChatBg({this.color, this.image});
}

final chatBg = ValueNotifier<ChatBg>(const ChatBg());
bool _loaded = false;

const bgColors = <Color>[
  Color(0xFFEFE7DE),
  Color(0xFFFFF8F1),
  Color(0xFFF6DDBF),
  Color(0xFFDCEFE3),
  Color(0xFFDDE8F3),
  Color(0xFFFFFFFF),
  Color(0xFF0B141A),
  Color(0xFF2B1B10),
];

Future<void> loadChatBg() async {
  if (_loaded) return;
  _loaded = true;
  try {
    final p = await SharedPreferences.getInstance();
    final v = p.getString('chat_bg');
    if (v == null) return;
    if (v.startsWith('c:')) {
      final i = int.parse(v.substring(2));
      if (i >= 0 && i < bgColors.length) {
        chatBg.value = ChatBg(color: bgColors[i]);
      }
    } else if (v.startsWith('i:')) {
      chatBg.value = ChatBg(image: base64Decode(v.substring(2)));
    }
  } catch (_) {}
}

Future<void> _save(String? v) async {
  try {
    final p = await SharedPreferences.getInstance();
    if (v == null) {
      await p.remove('chat_bg');
    } else {
      await p.setString('chat_bg', v);
    }
  } catch (_) {}
}

Future<void> setBgColor(int i) async {
  chatBg.value = ChatBg(color: bgColors[i]);
  await _save('c:$i');
}

Future<void> resetBg() async {
  chatBg.value = const ChatBg();
  await _save(null);
}

Future<bool> pickBgImage() async {
  try {
    final f = await ImagePicker().pickImage(
        source: ImageSource.gallery, maxWidth: 1080, imageQuality: 55);
    if (f == null) return false;
    final bytes = await f.readAsBytes();
    chatBg.value = ChatBg(image: bytes);
    await _save('i:${base64Encode(bytes)}');
    return true;
  } catch (_) {
    return false;
  }
}

class ChatBackground extends StatelessWidget {
  final Widget child;
  const ChatBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    const fallback = Color(0xFF0B141A);
    return ValueListenableBuilder<ChatBg>(
      valueListenable: chatBg,
      builder: (context, bg, _) => Container(
        decoration: BoxDecoration(
          color: bg.color ?? fallback,
          image: bg.image == null
              ? null
              : DecorationImage(
                  image: MemoryImage(bg.image!),
                  fit: BoxFit.cover,
                  colorFilter: const ColorFilter.mode(
                      Color(0x26000000), BlendMode.darken)),
        ),
        child: child,
      ),
    );
  }
}

void showBgPicker(BuildContext context) {
  showModalBottomSheet(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Chat background',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (var i = 0; i < bgColors.length; i++)
                  InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () {
                      setBgColor(i);
                      Navigator.pop(ctx);
                    },
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: bgColors[i],
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.grey),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.image),
              title: const Text('Choose from gallery'),
              onTap: () async {
                Navigator.pop(ctx);
                await pickBgImage();
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.rotateCcw),
              title: const Text('Default'),
              onTap: () {
                resetBg();
                Navigator.pop(ctx);
              },
            ),
          ],
        ),
      ),
    ),
  );
}
