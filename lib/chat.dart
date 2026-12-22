import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'design.dart';
import 'chat_view.dart';
import 'profile.dart';

export 'chat_view.dart';

String friendlyError(Object e) {
  final s = e.toString();
  if (s.contains('42501') || s.contains('row-level security')) {
    return "Message not sent. You can't message this person.";
  }
  if (s.contains('SocketException') || s.contains('Failed host lookup')) {
    return 'No internet connection. Try again.';
  }
  return 'Message not sent. Try again.';
}

String clock(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
DateTime at(Map m) => DateTime.parse(m['created_at'] as String).toLocal();
String day(DateTime d) {
  final n = DateTime.now();
  final diff = DateTime.utc(n.year, n.month, n.day)
      .difference(DateTime.utc(d.year, d.month, d.day))
      .inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return '${d.day}/${d.month}/${d.year}';
}

/// The other participant is the seller if I am the buyer, otherwise the buyer.
String? otherId(Map c) => c['buyer_id'] == supabase.auth.currentUser!.id
    ? c['seller_id'] as String?
    : c['buyer_id'] as String?;

final Map<String, String> avatarPaths = {};

String noteProfile(Map r) {
  final p = r['avatar_path'] as String?;
  if (p != null && p.isNotEmpty) {
    avatarPaths['${r['id']}'] = p;
  } else {
    avatarPaths.remove('${r['id']}');
  }
  return (r['full_name'] as String?) ?? 'User';
}

String? photoOf(String? id) {
  final p = id == null ? null : avatarPaths[id];
  if (p == null || p.isEmpty) return null;
  return supabase.storage.from('avatars').getPublicUrl(p);
}

Future<Map<String, String>> loadNames(Iterable<String> ids) async {
  if (ids.isEmpty) return {};
  final rows = await supabase
      .from('profiles')
      .select('id, full_name, avatar_path')
      .inFilter('id', ids.toSet().toList());
  return {
    for (final r in rows) r['id'] as String: noteProfile(r)
  };
}

Widget avatar(String name, [String? id, double? radius]) => Builder(
    builder: (context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openProfile(context, id),
        child: CircleAvatar(
                radius: radius,
            backgroundImage:
                photoOf(id) == null ? null : NetworkImage(photoOf(id)!),
            child: photoOf(id) != null
                ? null
                : Text(name.isEmpty ? '?' : name[0].toUpperCase()))));

bool emojiOnly(String s) {
  final t = s.trim();
  if (t.isEmpty) return false;
  final runes = t.runes.toList();
  if (runes.length > 8) return false;
  return runes.every((r) =>
      (r >= 0x203C && r < 0x3000) ||
      r >= 0x1F000 ||
      r == 0x200D ||
      r == 0xFE0F);
}

const msgCols = 'id, sender_id, body, created_at, read_at, media_path';
const tickBlue = Color(0xFF53BDEB);

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  List<Map<String, dynamic>> items = [];
  Map<String, String> names = {};
  String query = '', filter = 'All';
  bool loading = true;
  String? error;
  Map<String, int> unread = {};
  RealtimeChannel? channel;

  @override
  void initState() {
    super.initState();
    channel = supabase
        .channel('inbox-${identityHashCode(this)}')
        .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'messages',
            callback: (_) => load())
        .subscribe();
    load();
  }

  @override
  void dispose() {
    if (channel != null) supabase.removeChannel(channel!);
    super.dispose();
  }

  Future<void> load() async {
    try {
      final rows = await supabase
          .from('conversations')
          .select('id, buyer_id, seller_id, last_message_at, listings(title), '
              'messages(body, created_at, sender_id, read_at, media_path)')
          .order('last_message_at', ascending: false)
          .order('created_at', referencedTable: 'messages', ascending: false)
          .limit(1, referencedTable: 'messages');
      final n = await loadNames(rows.map(otherId).whereType<String>());
      final waiting = await supabase
          .from('messages')
          .select('conversation_id')
          .isFilter('read_at', null)
          .neq('sender_id', supabase.auth.currentUser!.id);
      final counts = <String, int>{};
      for (final m in waiting) {
        final id = m['conversation_id'] as String;
        counts[id] = (counts[id] ?? 0) + 1;
      }
      if (mounted) {
        setState(() {
          unread = counts;
          items = rows;
          names = n;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load chats. Pull to retry.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = supabase.auth.currentUser!.id;
    final shown = items.where((c) {
      final buying = c['buyer_id'] == me;
      final text = '${names[otherId(c)]} ${(c['listings'] as Map?)?['title']}';
      final matches = filter == 'All' ||
          (filter == 'Unread'
              ? (unread[c['id']] ?? 0) > 0
              : (filter == 'Buying') == buying);
      return matches && text.toLowerCase().contains(query.toLowerCase());
    }).toList();
    final c = context.sv;
    return Scaffold(
      appBar: AppBar(
          title: Text('Messages',
              style: SvText.screenTitle.copyWith(color: c.textPrimary))),
      body: Column(children: [
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: Sp.page),
            child: TextField(
                onChanged: (v) => setState(() => query = v),
                decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(LucideIcons.search, size: 18),
                    hintText: 'Search name or product'))),
        SizedBox(
          height: 56,
          child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                  horizontal: Sp.page, vertical: Sp.x8),
              children: [
                for (final f in ['All', 'Unread', 'Buying', 'Selling'])
                  Padding(
                      padding: const EdgeInsets.only(right: Sp.x8),
                      child: SvChip(
                          label: f,
                          selected: filter == f,
                          onTap: () => setState(() => filter = f))),
              ]),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        if (error != null)
                          SvEmptyState(
                              icon: LucideIcons.messageCircle,
                              title: error!,
                              actionLabel: 'Retry',
                              onAction: load)
                        else if (shown.isEmpty)
                          SvEmptyState(
                              icon: LucideIcons.messageCircle,
                              title: items.isEmpty
                                  ? 'No conversations yet'
                                  : 'No conversations match'),
                        for (final c in shown) tile(c),
                      ])),
        ),
      ]),
    );
  }

  Widget tile(Map<String, dynamic> c) {
    final name = names[otherId(c)] ?? 'User';
    final title = (c['listings'] as Map?)?['title'] ?? 'Listing removed';
    final msgs = c['messages'] as List;
    final last = msgs.isEmpty ? null : msgs.first as Map;
    final count = unread[c['id']] ?? 0;
    final mine =
        last != null && last['sender_id'] == supabase.auth.currentUser!.id;
    final lastBody = last == null ? '' : (last['body'] as String? ?? '');
    final preview = last == null
        ? 'No messages yet'
        : lastBody.isEmpty
            ? '📷 Photo'
            : lastBody;
    final c0 = context.sv;
    final bold = count > 0 ? FontWeight.w700 : FontWeight.w400;
    final time = last == null
        ? ''
        : day(at(last)) == 'Today'
            ? clock(at(last))
            : day(at(last));
    return InkWell(
      onTap: () async {
        await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    ChatScreen(conversationId: c['id'], title: title)));
        load();
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 76),
        padding: const EdgeInsets.symmetric(horizontal: Sp.page, vertical: 11),
        decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c0.divider))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          avatar(name, otherId(c), 24),
          const SizedBox(width: Sp.x12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SvText.cardTitle.copyWith(
                            color: c0.textPrimary,
                            fontWeight: count > 0 ? FontWeight.w700 : null))),
                const SizedBox(width: Sp.x8),
                Text(time,
                    style: TextStyle(fontSize: 11.5, color: c0.textMuted)),
              ]),
              const SizedBox(height: 2),
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: c0.textMuted)),
              const SizedBox(height: 3),
              Row(children: [
                if (mine) ...[
                  Icon(
                      last?['read_at'] != null
                          ? LucideIcons.checkCheck
                          : LucideIcons.check,
                      size: 15,
                      color:
                          last?['read_at'] != null ? tickBlue : c0.textMuted),
                  const SizedBox(width: 4),
                ],
                Expanded(
                    child: Text(preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: bold,
                            color:
                                count > 0 ? c0.textPrimary : c0.textSecondary))),
                if (count > 0) ...[
                  const SizedBox(width: Sp.x8),
                  Badge(
                      label: Text('$count'),
                      backgroundColor: c0.brandPrimary,
                      textColor: c0.surface),
                ],
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
