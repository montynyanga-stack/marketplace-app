import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:image_picker/image_picker.dart';
import 'common.dart';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:open_filex/open_filex.dart';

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
            leading: const Icon(LucideIcons.camera),
            title: const Text('Camera'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(LucideIcons.image),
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
          return box(const Icon(LucideIcons.imageOff, size: 40));
        }
        return GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => FullImage(url: url)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: SizedBox(
              width: 220,
              height: 220,
              child: Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    box(const Icon(LucideIcons.imageOff, size: 40)),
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

Future<PlatformFile?> chooseDocument() async {
  try {
    final r = await FilePicker.platform.pickFiles(withData: true);
    if (r == null || r.files.isEmpty) return null;
    return r.files.first;
  } catch (_) {
    return null;
  }
}

String _mimeFor(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.pdf')) return 'application/pdf';
  if (n.endsWith('.doc')) return 'application/msword';
  if (n.endsWith('.docx')) {
    return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
  }
  if (n.endsWith('.xls')) return 'application/vnd.ms-excel';
  if (n.endsWith('.xlsx')) {
    return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  }
  if (n.endsWith('.txt')) return 'text/plain';
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  return 'application/octet-stream';
}

Future<Map<String, dynamic>> sendDocument(
    String conversationId, PlatformFile f, String cols) async {
  final bytes = f.bytes;
  if (bytes == null) throw 'Could not read the file.';
  if (bytes.length > 10 * 1024 * 1024) {
    throw 'File is too large. The limit is 10 MB.';
  }
  final me = supabase.auth.currentUser!.id;
  final safe = f.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  final path =
      '$conversationId/${DateTime.now().millisecondsSinceEpoch}_$safe';
  await supabase.storage.from('chat-media').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: _mimeFor(f.name)),
      ).catchError((e) => throw 'UPLOAD failed: $e');
  final row = await supabase
      .from('messages')
      .insert({
        'conversation_id': conversationId,
        'sender_id': me,
        'body': '📎 ${f.name}',
        'media_path': path,
        'media_type': 'file',
        'media_name': f.name,
        'media_size': bytes.length,
      })
      .select(cols)
      .single();
  return row;
}

Future<List<int>> _fetch(String url) async {
  Object? last;
  for (var i = 0; i < 3; i++) {
    final c = HttpClient();
    try {
      final req = await c.getUrl(Uri.parse(url));
      final res = await req.close();
      if (res.statusCode != 200) throw 'Server said ${res.statusCode}';
      final out = <int>[];
      await for (final chunk in res) {
        out.addAll(chunk);
      }
      return out;
    } catch (e) {
      last = e;
    } finally {
      c.close(force: true);
    }
  }
  throw last ?? 'Download failed';
}

class DocTile extends StatelessWidget {
  final String name;
  final int? size;
  final String? path;
  const DocTile({super.key, required this.name, this.size, this.path});

  String get sizeText {
    final s = size;
    if (s == null) return '';
    if (s < 1024) return '$s B';
    if (s < 1024 * 1024) return '${(s / 1024).round()} KB';
    return '${(s / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: path == null
          ? null
          : () async {
              final url = await mediaUrl(path!);
              if (url == null) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Could not open the file.')));
                }
                return;
              }
              if (kIsWeb) {
                await launchUrl(Uri.parse(url),
                    mode: LaunchMode.externalApplication);
                return;
              }
              try {
                final bytes = await _fetch(url);
                final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
                final f = File('${Directory.systemTemp.path}/$safe');
                await f.writeAsBytes(bytes);
                final r = await OpenFilex.open(f.path);
                if (r.type != ResultType.done && context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(r.message)));
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Could not open the file: $e')));
                }
              }
            },
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.insert_drive_file_outlined, size: 36),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15)),
                if (sizeText.isNotEmpty)
                  Text(sizeText, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}
