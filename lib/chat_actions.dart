import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'common.dart';
import 'design.dart';
import 'chat.dart';

Future<void> deleteMessage(String id) async {
  await supabase.rpc('delete_message', params: {'p_message': id});
}

String previewOf(Map m) {
  if (m['deleted_at'] != null) return 'Deleted message';
  final t = m['media_type'];
  final n = m['media_name'];
  if (n == 'voice.m4a') return '🎤 Voice note';
  if (t == 'image') return '📷 Photo';
  if (t == 'file') return '📎 ${n ?? 'File'}';
  return (m['body'] as String?) ?? '';
}

class QuoteBox extends StatelessWidget {
  final String who;
  final String text;
  const QuoteBox({super.key, required this.who, required this.text});

  @override
  Widget build(BuildContext context) {
    final accent =
        who == 'You' ? const Color(0xFF1DAB61) : const Color(0xFF5E47DE);
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Container(
          color: Colors.black.withOpacity(0.05),
          child: IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 4, color: accent),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 5, 10, 5),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(who,
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: accent)),
                        Text(text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ReplyBar extends StatelessWidget {
  final String who;
  final String text;
  final VoidCallback onClose;
  const ReplyBar(
      {super.key,
      required this.who,
      required this.text,
      required this.onClose});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(6, 6, 6, 0),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: context.sv.brandPrimary),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(who,
                          style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: context.sv.brandPrimary)),
                      Text(text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13)),
                    ],
                  ),
                ),
              ),
              IconButton(
                  tooltip: 'Cancel reply',
                  icon: const Icon(LucideIcons.x),
                  onPressed: onClose),
            ],
          ),
        ),
      ),
    );
  }
}

Future<String?> pickConversation(BuildContext context, String current) async {
  List<Map<String, dynamic>> rows = [];
  dynamic names = <String, String>{};
  try {
    final r = await supabase
        .from('conversations')
        .select('id, buyer_id, seller_id, listings(title)');
    rows = List<Map<String, dynamic>>.from(r);
    rows.removeWhere((c) => '${c['id']}' == current);
    final ids = <String>[];
    for (final c in rows) {
      final o = otherId(c);
      if (o != null) ids.add(o.toString());
    }
    names = await loadNames(ids);
  } catch (_) {}
  if (!context.mounted) return null;
  return showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: rows.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No other chats to forward to.'))
          : ListView(
              shrinkWrap: true,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
                  child: Text('Forward to',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700)),
                ),
                for (final c in rows)
                  ListTile(
                    leading: avatar('${names[otherId(c)] ?? 'User'}', otherId(c)),
                    title: Text('${names[otherId(c)] ?? 'User'}'),
                    subtitle: Text(
                        '${(c['listings'] as Map?)?['title'] ?? 'Listing removed'}'),
                    onTap: () => Navigator.pop(ctx, '${c['id']}'),
                  ),
              ],
            ),
    ),
  );
}

Future<void> forwardMessage(Map m, String toConv) async {
  final me = supabase.auth.currentUser!.id;
  final old = m['media_path'] as String?;
  String? newPath;
  if (old != null) {
    final base = old.split('/').last;
    newPath = '$toConv/${DateTime.now().millisecondsSinceEpoch}_f_$base';
    await supabase.storage.from('chat-media').copy(old, newPath);
  }
  await supabase.from('messages').insert({
    'conversation_id': toConv,
    'sender_id': me,
    'body': m['body'],
    if (newPath != null) ...{
      'media_path': newPath,
      'media_type': m['media_type'],
      'media_name': m['media_name'],
      'media_size': m['media_size'],
    },
  });
}

void copyText(BuildContext context, String t) {
  Clipboard.setData(ClipboardData(text: t));
  ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('Copied')));
}
