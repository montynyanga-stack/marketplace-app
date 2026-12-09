import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'common.dart';

final Map<String, String> _urlCache = {};

Future<String?> mediaUrl(String path) async {
  final hit = _urlCache[path];
  if (hit != null) return hit;
  try {
    final u = await supabase.storage
        .from('chat-media')
        .createSignedUrl(path, 86400);
    _urlCache[path] = u;
    return u;
  } catch (_) {
    return null;
  }
}

Future<XFile?> chooseImage(BuildContext context) async {
  final src = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Camera'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Photo gallery'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (src == null) return null;
  try {
    return await ImagePicker()
        .pickImage(source: src, maxWidth: 1600, imageQuality: 75);
  } catch (_) {
    return null;
  }
}

Future<Map<String, dynamic>> sendImage(
    String conversationId, XFile f, String cols) async {
  final bytes = await f.readAsBytes();
  final me = supabase.auth.currentUser!.id;
  final name = f.name.toLowerCase();
  final png = name.endsWith('.png');
  final path = '$conversationId/'
      '${DateTime.now().millisecondsSinceEpoch}.${png ? 'png' : 'jpg'}';
  await supabase.storage.from('chat-media').uploadBinary(
        path,
        bytes,
        fileOptions:
            FileOptions(contentType: png ? 'image/png' : 'image/jpeg'),
      );
  final row = await supabase
      .from('messages')
      .insert({
        'conversation_id': conversationId,
        'sender_id': me,
        'body': '📷 photo',
        'media_path': path,
        'media_type': 'image',
        'media_name': f.name,
        'media_size': bytes.length,
      })
      .select(cols)
      .single();
  return row;
}

class ChatImage extends StatelessWidget {
  final String path;
  const ChatImage({super.key, required this.path});

  Widget box(Widget child) => SizedBox(
        width: 220,
        height: 220,
        child: Center(child: child),
      );

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: mediaUrl(path),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return box(const CircularProgressIndicator(strokeWidth: 2));
        }
        final url = snap.data;
        if (url == null) {
          return box(const Icon(Icons.broken_image_outlined, size: 40));
        }
        return GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => FullImage(url: url)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 220,
              height: 220,
              child: Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    box(const Icon(Icons.broken_image_outlined, size: 40)),
              ),
            ),
          ),
        );
      },
    );
  }
}

class FullImage extends StatelessWidget {
  final String url;
  const FullImage({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: InteractiveViewer(
        child: Center(child: Image.network(url)),
      ),
    );
  }
}
