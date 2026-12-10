import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'chat.dart';
import 'chat_bg.dart';
import 'emoji_panel.dart';
import 'chat_media.dart';
import 'chat_voice.dart';
import 'chat_actions.dart';

const _cols =
    'id, sender_id, body, created_at, read_at, media_path, media_type, media_name, media_size, reply_to, deleted_at';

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
  bool recording = false;
  String? selected;
  Map<String, dynamic>? replyTo;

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
          .select(_cols)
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
    final rid = retryKey == null ? replyTo?['id'] : byId[retryKey]!['reply_to'];
    if (retryKey == null && sticker == null) ctrl.clear();
    setState(() {
      byId[key] = {
        'sender_id': me,
        'body': text,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'reply_to': rid,
        'state': 'sending'
      };
      if (retryKey == null) replyTo = null;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
    try {
      final row = await supabase
          .from('messages')
          .insert({
            'conversation_id': widget.conversationId,
            'sender_id': me,
            'body': text,
            if (rid != null) 'reply_to': rid,
          })
          .select(_cols)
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

  Future<void> sendPhoto() async {
    final f = await chooseImage(context);
    if (f == null || !mounted) return;
    final key = 'tmp${temp++}';
    setState(() => byId[key] = {
          'sender_id': supabase.auth.currentUser!.id,
          'body': '',
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'state': 'sending',
          'photo': true
        });
    if (scroll.hasClients) scroll.jumpTo(0);
    try {
      final row = await sendImage(widget.conversationId, f, _cols);
      if (mounted) {
        setState(() {
          byId.remove(key);
          byId['${row['id']}'] = row;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => byId[key]!['state'] = 'failed');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 15),
          content: Text(e.toString())));
    }
  }

  Future<void> sendDoc() async {
    final f = await chooseDocument();
    if (f == null || !mounted) return;
    final key = 'tmp${temp++}';
    setState(() => byId[key] = {
          'sender_id': supabase.auth.currentUser!.id,
          'body': '📎 ${f.name}',
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'state': 'sending',
          'photo': true,
          'media_type': 'file',
          'media_name': f.name,
          'media_size': f.size
        });
    if (scroll.hasClients) scroll.jumpTo(0);
    try {
      final row = await sendDocument(widget.conversationId, f, _cols);
      if (mounted) {
        setState(() {
          byId.remove(key);
          byId['${row['id']}'] = row;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => byId[key]!['state'] = 'failed');
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e is String ? e : friendlyError(e))));
    }
  }

  Future<void> sendVoiceNote(String file, int secs) async {
    final key = 'tmp${temp++}';
    setState(() => byId[key] = {
          'sender_id': supabase.auth.currentUser!.id,
          'body': '🎤 Voice note',
          'created_at': DateTime.now().toUtc().toIso8601String(),
          'state': 'sending',
          'photo': true,
          'media_type': 'file',
          'media_name': 'voice.m4a',
          'media_size': secs
        });
    if (scroll.hasClients) scroll.jumpTo(0);
    try {
      final row = await sendVoice(widget.conversationId, file, secs, _cols);
      if (mounted) {
        setState(() {
          byId.remove(key);
          byId['${row['id']}'] = row;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => byId[key]!['state'] = 'failed');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 15),
          content: Text('VOICE failed: $e')));
    }
  }

  Widget docBubble(Map m, Color color, Widget status, bool tail) {
    return Container(
      margin: EdgeInsets.fromLTRB(10, tail ? 8 : 2, 10, 0),
      padding: const EdgeInsets.all(6),
      constraints:
          BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
      decoration: BoxDecoration(
          color: color, borderRadius: BorderRadius.circular(18)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          DocTile(
              name: (m['media_name'] as String?) ?? 'File',
              size: m['media_size'] as int?,
              path: m['media_path'] as String?),
          Padding(
              padding: const EdgeInsets.fromLTRB(6, 3, 4, 1), child: status),
        ],
      ),
    );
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

  Widget photoBubble(Map m, Color color, Widget status, bool tail) {
    final path = m['media_path'] as String?;
    return Container(
      margin: EdgeInsets.fromLTRB(10, tail ? 8 : 2, 10, 0),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
          color: color, borderRadius: BorderRadius.circular(18)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (path != null)
            ChatImage(path: path)
          else
            SizedBox(
              width: 220,
              height: 220,
              child: Center(
                child: m['state'] == 'failed'
                    ? const Icon(Icons.error_outline,
                        size: 40, color: Colors.red)
                    : const CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          Padding(
              padding: const EdgeInsets.fromLTRB(6, 3, 4, 1), child: status),
        ],
      ),
    );
  }

  Widget voiceBubble(Map m, Color color, Widget status, bool tail) {
    return Container(
      margin: EdgeInsets.fromLTRB(10, tail ? 8 : 2, 10, 0),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
          color: color, borderRadius: BorderRadius.circular(18)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          VoicePlayer(
              path: m['media_path'] as String?,
              seconds: (m['media_size'] as num?)?.toInt() ?? 0,
              who: m['sender_id'] == supabase.auth.currentUser!.id
                  ? 'Me'
                  : name),
          Padding(
              padding: const EdgeInsets.fromLTRB(6, 3, 4, 1), child: status),
        ],
      ),
    );
  }

  Widget? quoteFor(Map m) {
    final rid = m['reply_to'];
    if (rid == null) return null;
    final o = byId['$rid'];
    if (o == null) {
      return const QuoteBox(who: 'Message', text: 'Original message');
    }
    final me = supabase.auth.currentUser!.id;
    return QuoteBox(
        who: o['sender_id'] == me ? 'You' : name, text: previewOf(o));
  }

  Widget bubble(String key, Map m, bool tail, bool dark) {
    final mine = m['sender_id'] == supabase.auth.currentUser!.id;
    final state = m['state'];
    final body = (m['body'] as String?) ?? '';
    final color = mine
        ? (dark ? const Color(0xFF005C4B) : const Color(0xFFD9FDD3))
        : (dark ? const Color(0xFF202C33) : Colors.white);
    final meta = dark ? const Color(0xFF8696A0) : const Color(0xFF667781);
    final align = mine ? Alignment.centerRight : Alignment.centerLeft;

    if (m['deleted_at'] != null) {
      return Align(
        alignment: align,
        child: Container(
          margin: EdgeInsets.fromLTRB(10, tail ? 8 : 2, 10, 0),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          decoration: BoxDecoration(
              color: color, borderRadius: BorderRadius.circular(18)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.block, size: 16, color: meta),
            const SizedBox(width: 6),
            Text(
                mine ? 'You deleted this message' : 'This message was deleted',
                style: TextStyle(
                    fontSize: 15,
                    fontStyle: FontStyle.italic,
                    color: meta)),
            const SizedBox(width: 8),
            Text(clock(at(m)), style: TextStyle(fontSize: 11, color: meta)),
          ]),
        ),
      );
    }

    final photo = m['photo'] == true || m['media_path'] != null;
    final sticker = !photo && emojiOnly(body);
    final read = state == null && m['read_at'] != null;
    final quote = quoteFor(m);
    final status = Row(mainAxisSize: MainAxisSize.min, children: [
      Text(
          state == 'failed'
              ? (photo ? 'Tap to remove' : 'Tap to retry')
              : clock(at(m)),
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
    Widget content;
    if (photo) {
      content = m['media_name'] == 'voice.m4a'
          ? voiceBubble(m, color, status, tail)
          : m['media_type'] == 'file'
              ? docBubble(m, color, status, tail)
              : photoBubble(m, color, status, tail);
    } else if (sticker) {
      content = Padding(
        padding: EdgeInsets.fromLTRB(12, tail ? 8 : 2, 12, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (quote != null) quote,
            Text(body, style: const TextStyle(fontSize: 54)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                  color: color.withOpacity(0.85),
                  borderRadius: BorderRadius.circular(10)),
              child: status,
            ),
          ],
        ),
      );
    } else {
      content = Container(
        margin: EdgeInsets.fromLTRB(10, tail ? 8 : 2, 10, 0),
        padding: const EdgeInsets.fromLTRB(14, 8, 10, 5),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
        decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(18).copyWith(
                topLeft: !mine && tail ? Radius.zero : null,
                topRight: mine && tail ? Radius.zero : null)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (quote != null) quote,
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 8,
              children: [
                Text(body, style: const TextStyle(fontSize: 16)),
                status,
              ],
            ),
          ],
        ),
      );
    }
    final isSel = selected == key;
    return Container(
      width: double.infinity,
      color: isSel ? const Color(0x4434B7F1) : Colors.transparent,
      child: Align(
        alignment: align,
        child: GestureDetector(
          onTap: () {
            if (selected != null) {
              if (state == null) {
                setState(() => selected = isSel ? null : key);
              }
              return;
            }
            if (state == 'failed') {
              if (photo) {
                setState(() => byId.remove(key));
              } else {
                send(key);
              }
            }
          },
          onLongPress: () {
            if (state != null) return;
            HapticFeedback.selectionClick();
            setState(() => selected = key);
          },
          child: content,
        ),
      ),
    );
  }
