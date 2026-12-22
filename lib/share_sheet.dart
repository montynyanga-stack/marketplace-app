import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';
import 'app_icons.dart';
import 'chat.dart';
import 'common.dart';

/// Share sheet: other apps on the phone, copy link, and the people the user
/// has chatted with (the link is sent to them as a chat message).
Future<void> showShareSheet(
  BuildContext context, {
  required String text,
  VoidCallback? onShared,
}) async {
  var people = <Map<String, dynamic>>[];
  var names = <String, String>{};
  try {
    final r = await supabase
        .from('conversations')
        .select('id, buyer_id, seller_id, listings(title)');
    final seen = <String>{};
    people = [
      for (final c in List<Map<String, dynamic>>.from(r))
        if (otherId(c) != null && seen.add(otherId(c)!)) c
    ];
    names = await loadNames(people.map((c) => otherId(c)!));
  } catch (_) {}
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _ShareSheet(
        text: text, people: people, names: names, onShared: onShared),
  );
}

class _ShareSheet extends StatefulWidget {
  final String text;
  final List<Map<String, dynamic>> people;
  final Map<String, String> names;
  final VoidCallback? onShared;
  const _ShareSheet({
    required this.text,
    required this.people,
    required this.names,
    required this.onShared,
  });

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final sent = <String>{};
  final busy = <String>{};
  bool counted = false;

  void count() {
    if (counted) return;
    counted = true;
    widget.onShared?.call();
  }

  void say(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(t)));

  Future<void> toApps() async {
    try {
      await Share.share(widget.text);
      count();
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: widget.text));
      say('Link copied. Paste it to share.');
      count();
    }
  }

  Future<void> copyLink() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    say('Link copied. Paste it to share.');
    count();
  }

  Future<void> sendTo(Map<String, dynamic> c) async {
    final id = '${c['id']}';
    if (sent.contains(id) || busy.contains(id)) return;
    setState(() => busy.add(id));
    try {
      await supabase.from('messages').insert({
        'conversation_id': id,
        'sender_id': supabase.auth.currentUser!.id,
        'body': widget.text,
      });
      if (mounted) setState(() => sent.add(id));
      count();
    } catch (_) {
      say('Could not send. Try again.');
    } finally {
      if (mounted) setState(() => busy.remove(id));
    }
  }

  Widget action(IconData icon, String label, VoidCallback f) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 26, color: kIconActive),
              const SizedBox(height: 6),
              Text(label, style: const TextStyle(fontSize: 13.5)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.7),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Share',
                  style:
                      TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              action(LucideIcons.forward, 'Other apps', toApps),
              action(LucideIcons.copy, 'Copy link', copyLink),
            ]),
          ),
          const Divider(height: 20),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Send to people you chat with',
                  style: TextStyle(fontSize: 14, color: kIconGrey)),
            ),
          ),
          Flexible(
            child: widget.people.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('You have no chats yet.',
                        style: TextStyle(color: kIconGrey)),
                  )
                : ListView(shrinkWrap: true, children: [
                    for (final c in widget.people)
                      ListTile(
                        leading: avatar(
                            widget.names[otherId(c)] ?? 'User', otherId(c)),
                        title: Text(widget.names[otherId(c)] ?? 'User'),
                        trailing: sent.contains('${c['id']}')
                            ? const Icon(LucideIcons.check,
                                color: kIconActive)
                            : busy.contains('${c['id']}')
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const Icon(LucideIcons.sendHorizontal,
                                    color: kIconGrey),
                        onTap: () => sendTo(c),
                      ),
                  ]),
          ),
        ]),
      ),
    );
  }
}
