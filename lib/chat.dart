import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'chat_bg.dart';
import 'emoji_panel.dart';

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

Future<Map<String, String>> loadNames(Iterable<String> ids) async {
  if (ids.isEmpty) return {};
  final rows = await supabase
      .from('profiles')
      .select('id, full_name')
      .inFilter('id', ids.toSet().toList());
  return {
    for (final r in rows) r['id'] as String: (r['full_name'] as String?) ?? 'User'
  };
}

Widget avatar(String name) =>
    CircleAvatar(child: Text(name.isEmpty ? '?' : name[0].toUpperCase()));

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

const msgCols = 'id, sender_id, body, created_at, read_at';
const tickBlue = Color(0xFF53BDEB);

class ChatScreen extends StatefulWidget {
  final String conversationId;
  final String title;
  const ChatScreen(
      {super.key, required this.conversationId, required this.title});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ctrl = TextEditingController();
  final scroll = ScrollController();
  final Map<String, Map<String, dynamic>> byId = {};
  RealtimeChannel? channel;
  String name = 'Chat';
  late String listing = widget.title;
  bool loading = true, more = true, fetching = false;
  String? error;
  int temp = 0;
  final focus = FocusNode();
  bool showEmoji = false;
  bool hasText = false;

  @override
  void initState() {
    super.initState();
    loadChatBg();
    focus.addListener(() {
      if (focus.hasFocus && showEmoji && mounted) {
        setState(() => showEmoji = false);
      }
    });
    ctrl.addListener(() {
      final h = ctrl.text.trim().isNotEmpty;
      if (h != hasText && mounted) setState(() => hasText = h);
    });
    loadHeader();
    scroll.addListener(() {
      if (scroll.position.extentAfter < 200 && more) load(older: true);
    });
    channel = supabase
        .channel('chat-${widget.conversationId}')
        .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'messages',
            filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'conversation_id',
                value: widget.conversationId),
            callback: (p) {
              if (!mounted) return;
              setState(() => byId['${p.newRecord['id']}'] = p.newRecord);
              if (p.newRecord['sender_id'] != supabase.auth.currentUser!.id) {
                markRead();
              }
            })
        .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'messages',
            filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'conversation_id',
                value: widget.conversationId),
            callback: (p) {
              if (mounted) {
                setState(() => byId['${p.newRecord['id']}'] = p.newRecord);
              }
            })
        .subscribe((status, _) {
      // Also catches anything missed while reconnecting.
      if (status == RealtimeSubscribeStatus.subscribed) load();
    });
    load();
  }

  @override
  void dispose() {
    if (channel != null) supabase.removeChannel(channel!);
    ctrl.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> loadHeader() async {
    try {
      final c = await supabase
          .from('conversations')
          .select('buyer_id, seller_id, listings(title)')
          .eq('id', widget.conversationId)
          .single();
      final id = otherId(c);
      final names = await loadNames([if (id != null) id]);
      if (mounted) {
        setState(() {
          name = names[id] ?? 'User';
          listing = (c['listings'] as Map?)?['title'] ?? 'Listing removed';
        });
      }
    } catch (_) {}
  }

  Future<void> markRead() async {
    try {
      await supabase.rpc('mark_conversation_read',
          params: {'p_conversation': widget.conversationId});
    } catch (_) {}
  }

  Future<void> load({bool older = false}) async {
    if (fetching) return;
    fetching = true;
    try {
      var q = supabase
          .from('messages')
          .select(msgCols)
          .eq('conversation_id', widget.conversationId);
      final saved = byId.values.where((m) => m['state'] == null).toList();
      if (older && saved.isNotEmpty) {
        final first = saved
            .map((m) => DateTime.parse(m['created_at']))
            .reduce((a, b) => a.isBefore(b) ? a : b);
        q = q.lt('created_at', first.toUtc().toIso8601String());
      }
      final rows = await q.order('created_at', ascending: false).limit(50);
      if (!mounted) return;
      setState(() {
        for (final r in rows) {
          byId['${r['id']}'] = r;
        }
        if (older || saved.isEmpty) more = rows.length == 50;
        error = null;
      });
      if (!older) markRead();
    } catch (_) {
      if (mounted && byId.isEmpty) {
        setState(() => error = 'Could not load messages. Tap to retry.');
      }
    } finally {
      fetching = false;
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> send([String? retryKey, String? sticker]) async {
    final text = sticker ??
        (retryKey == null
            ? ctrl.text.trim()
            : byId[retryKey]!['body'] as String);
    if (text.isEmpty) return;
    final key = retryKey ?? 'tmp${temp++}';
    final me = supabase.auth.currentUser!.id;
    if (retryKey == null && sticker == null) ctrl.clear();
    setState(() => byId[key] = {
          'sender_id': me,
          'body': text,
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'state': 'sending'
        });
    if (scroll.hasClients) scroll.jumpTo(0);
    try {
      final row = await supabase
          .from('messages')
          .insert({
            'conversation_id': widget.conversationId,
            'sender_id': me,
            'body': text
          })
          .select(msgCols)
          .single();
      if (mounted) {
        setState(() {
          byId.remove(key);
          byId['${row['id']}'] = row;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => byId[key]!['state'] = 'failed');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  void insertEmoji(String e) {
    final t = ctrl.text;
    final sel = ctrl.selection;
    final start = sel.isValid ? sel.start : t.length;
    final end = sel.isValid ? sel.end : t.length;
    ctrl.value = TextEditingValue(
      text: t.replaceRange(start, end, e),
      selection: TextSelection.collapsed(offset: start + e.length),
    );
  }

  void toggleEmoji() {
    if (showEmoji) {
      focus.requestFocus();
      setState(() => showEmoji = false);
    } else {
      focus.unfocus();
      setState(() => showEmoji = true);
    }
  }

  Widget bubble(String key, Map m, bool tail, bool dark) {
    final mine = m['sender_id'] == supabase.auth.currentUser!.id;
    final state = m['state'];
    final body = m['body'] as String;
    final sticker = emojiOnly(body);
    final color = mine
        ? (dark ? const Color(0xFF005C4B) : const Color(0xFFD9FDD3))
        : (dark ? const Color(0xFF202C33) : Colors.white);
    final meta = dark ? const Color(0xFF8696A0) : const Color(0xFF667781);
    final read = state == null && m['read_at'] != null;
    final status = Row(mainAxisSize: MainAxisSize.min, children: [
      Text(state == 'failed' ? 'Tap to retry' : clock(at(m)),
          style: TextStyle(
              fontSize: 11, color: state == 'failed' ? Colors.red : meta)),
      if (mine) ...[
        const SizedBox(width: 3),
        Icon(
            state == null
                ? (read ? Icons.done_all : Icons.check)
                : state == 'sending'
                    ? Icons.schedule
                    : Icons.error_outline,
            color: state == 'failed' ? Colors.red : (read ? tickBlue : meta),
            size: 16),
      ],
    ]);
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onTap: state == 'failed' ? () => send(key) : null,
        onLongPress: () {
          Clipboard.setData(ClipboardData(text: body));
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Copied')));
        },
        child: sticker
            ? Padding(
                padding: EdgeInsets.fromLTRB(12, tail ? 8 : 2, 12, 0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment:
                      mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    Text(body, style: const TextStyle(fontSize: 54)),
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                          color: color.withOpacity(0.85),
                          borderRadius: BorderRadius.circular(10)),
                      child: status,
                    ),
                  ],
                ),
              )
            : Container(
                margin: EdgeInsets.fromLTRB(10, tail ? 8 : 2, 10, 0),
                padding: const EdgeInsets.fromLTRB(10, 6, 8, 4),
                constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * .8),
                decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(10).copyWith(
                        topLeft: !mine && tail ? Radius.zero : null,
                        topRight: mine && tail ? Radius.zero : null)),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 8,
                  children: [
                    Text(body, style: const TextStyle(fontSize: 16)),
                    status,
                  ],
                ),
              ),
      ),
    );
  }

  Widget dayPill(String text, bool dark) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
              color: dark ? const Color(0xFF182229) : Colors.white,
              borderRadius: BorderRadius.circular(8)),
          child: Text(text,
              style: TextStyle(
                  fontSize: 12,
                  color: dark
                      ? const Color(0xFF8696A0)
                      : const Color(0xFF54656F))),
        ),
      );

  Widget inputBar(bool dark) {
    final fill = dark ? const Color(0xFF202C33) : Colors.white;
    return SafeArea(
      top: false,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.all(6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                    color: fill, borderRadius: BorderRadius.circular(26)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  IconButton(
                    tooltip: 'Emoji and stickers',
                    icon: Icon(showEmoji
                        ? Icons.keyboard_outlined
                        : Icons.emoji_emotions_outlined),
                    onPressed: toggleEmoji,
                  ),
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      focusNode: focus,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                          hintText: 'Message',
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 14)),
                    ),
                  ),
                  const SizedBox(width: 12),
                ]),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
                style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF00A884),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        dark ? const Color(0xFF2A3942) : const Color(0xFFB0BEC5),
                    minimumSize: const Size(52, 52)),
                tooltip: 'Send',
                onPressed: hasText ? () => send() : null,
                icon: const Icon(Icons.send)),
          ]),
        ),
        if (showEmoji)
          EmojiPanel(
            onEmoji: insertEmoji,
            onSticker: (s) => send(null, s),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final list = byId.entries.toList()
      ..sort((a, b) => at(b.value).compareTo(at(a.value)));
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0B141A) : const Color(0xFFEFE7DE),
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(children: [
          avatar(name),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(name,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w600)),
                Text(listing,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12)),
              ])),
        ]),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'bg') showBgPicker(context);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'bg', child: Text('Chat background')),
            ],
          ),
        ],
      ),
      body: ChatBackground(
        child: Column(children: [
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null && list.isEmpty
                    ? Center(
                        child: TextButton(onPressed: load, child: Text(error!)))
                    : ListView.builder(
                        controller: scroll,
                        reverse: true,
                        padding: const EdgeInsets.only(bottom: 8),
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final m = list[i].value;
                          final prev =
                              i + 1 < list.length ? list[i + 1].value : null;
                          final newDay =
                              prev == null || day(at(prev)) != day(at(m));
                          return Column(children: [
                            if (newDay) dayPill(day(at(m)), dark),
                            bubble(
                                list[i].key,
                                m,
                                newDay || prev?['sender_id'] != m['sender_id'],
                                dark),
                          ]);
                        }),
          ),
          inputBar(dark),
        ]),
      ),
    );
  }
}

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
              'messages(body, created_at, sender_id, read_at)')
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
      return matches &&
          text.toLowerCase().contains(query.toLowerCase());
    }).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      body: Column(children: [
                Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TextField(
                onChanged: (v) => setState(() => query = v),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search name or product'))),
        Wrap(spacing: 8, children: [
          for (final f in ['All', 'Unread', 'Buying', 'Selling'])
            ChoiceChip(
                label: Text(f),
                selected: filter == f,
                onSelected: (_) => setState(() => filter = f)),
        ]),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        if (error != null || shown.isEmpty)
                          Padding(
                              padding: const EdgeInsets.all(32),
                              child: Center(
                                  child: Text(error ?? 'No conversations.'))),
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
    return ListTile(
      leading: avatar(name),
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        Row(children: [
          if (mine) ...[
            Icon(last?['read_at'] != null ? Icons.done_all : Icons.check,
                size: 16, color: last?['read_at'] != null ? tickBlue : null),
            const SizedBox(width: 4),
          ],
          Expanded(
              child: Text(last?['body'] ?? 'No messages yet',
                  maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
      ]),
      trailing: last == null
          ? null
          : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(day(at(last)) == 'Today' ? clock(at(last)) : day(at(last))),
              if (count > 0)
                Badge(
                    label: Text('$count'),
                    backgroundColor: const Color(0xFF00A884)),
            ]),
      onTap: () async {
        await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    ChatScreen(conversationId: c['id'], title: title)));
        load();
      },
    );
  }
}
