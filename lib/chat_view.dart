import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'design.dart';
import 'main.dart' show buildTheme;
import 'chat.dart';
import 'chat_bg.dart';
import 'emoji_panel.dart';
import 'chat_media.dart';
import 'chat_voice.dart';
import 'chat_actions.dart';
import 'notifications.dart';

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
  String? otherUserId;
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
      final names = await loadNames(
          [if (id != null) id, supabase.auth.currentUser!.id]);
      if (mounted) {
        setState(() {
          name = names[id] ?? 'User';
          otherUserId = id;
          listing = (c['listings'] as Map?)?['title'] ?? 'Listing removed';
        });
      }
    } catch (_) {}
  }

  Future<void> markRead() async {
    try {
      await supabase.rpc('mark_conversation_read',
          params: {'p_conversation': widget.conversationId});
      markConversationNotifsRead(widget.conversationId);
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
    final rid = retryKey == null
        ? (replyTo == null ? null : replyTo!['id'])
        : byId[retryKey]!['reply_to'];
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
          BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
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
                    ? Icon(LucideIcons.circleAlert,
                        size: 40, color: context.sv.error)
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
              uid: m['sender_id'] as String?,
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
    const sv = SvColors.light;
    final color = mine ? const Color(0xFFD9FDD3) : Colors.white;
    const meta = Color(0xFF667781);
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
            Icon(LucideIcons.ban, size: 16, color: meta),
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
              fontSize: 10.5, color: state == 'failed' ? sv.error : meta)),
      if (mine) ...[
        const SizedBox(width: 3),
        Icon(
            state == null
                ? (read ? LucideIcons.checkCheck : LucideIcons.check)
                : state == 'sending'
                    ? LucideIcons.clock
                    : LucideIcons.circleAlert,
            color: state == 'failed' ? sv.error : (read ? tickBlue : meta),
            size: 15),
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
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
        decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(16).copyWith(
                topLeft: !mine && tail ? const Radius.circular(4) : null,
                topRight: mine && tail ? const Radius.circular(4) : null)),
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
                Text(body,
                    style: SvText.body.copyWith(fontSize: 16, color: Colors.black)),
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
      color: isSel
          ? sv.brandAccent.withOpacity(0.25)
          : Colors.transparent,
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

  void snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  void replySel(Map<String, dynamic> m, String key) {
    final mine = m['sender_id'] == supabase.auth.currentUser!.id;
    setState(() {
      replyTo = {
        'id': key,
        'who': mine ? 'You' : name,
        'text': previewOf(m),
      };
      selected = null;
    });
    focus.requestFocus();
  }

  Future<void> forwardSel(Map<String, dynamic> m) async {
    setState(() => selected = null);
    final to = await pickConversation(context, widget.conversationId);
    if (to == null || !mounted) return;
    try {
      await forwardMessage(m, to);
      snack('Forwarded');
    } catch (e) {
      snack('Could not forward: $e');
    }
  }

  Future<void> deleteSel(String key) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this message?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              style: TextButton.styleFrom(foregroundColor: ctx.sv.error),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => selected = null);
    try {
      await deleteMessage(key);
      if (mounted) {
        setState(() {
          final old = byId[key];
          if (old != null) {
            byId[key] = {
              ...old,
              'body': 'This message was deleted',
              'deleted_at': DateTime.now().toUtc().toIso8601String(),
              'media_path': null,
              'media_type': null,
            };
          }
        });
      }
    } catch (e) {
      snack('Could not delete: ${friendlyError(e)}');
    }
  }

  Widget inputBar(bool dark) {
    const sv = SvColors.light;
    return SafeArea(
      top: false,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (replyTo != null && !recording)
          ReplyBar(
              who: '${replyTo!['who']}',
              text: '${replyTo!['text']}',
              onClose: () => setState(() => replyTo = null)),
        if (recording)
          VoiceRecorderBar(
              onCancel: () => setState(() => recording = false),
              onDone: (file, secs) {
                setState(() => recording = false);
                sendVoiceNote(file, secs);
              })
        else
          Padding(
            padding: const EdgeInsets.all(6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(26)),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        IconButton(
                          tooltip: 'Emoji and stickers',
                          icon: Icon(showEmoji
                              ? LucideIcons.keyboard
                              : LucideIcons.smile),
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
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                contentPadding:
                                    EdgeInsets.symmetric(vertical: 14)),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Document',
                          icon: const Icon(LucideIcons.paperclip),
                          onPressed: sendDoc,
                        ),
                        IconButton(
                          tooltip: 'Photo',
                          icon: const Icon(LucideIcons.camera),
                          onPressed: sendPhoto,
                        ),
                        const SizedBox(width: 4),
                      ]),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                  style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFF1EAB61),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(50, 50)),
                  tooltip: hasText ? 'Send' : 'Voice note',
                  onPressed: hasText
                      ? () => send()
                      : () => setState(() => recording = true),
                  icon: Icon(hasText ? LucideIcons.send : LucideIcons.mic)),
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

  Widget messageList(bool dark) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) {
      return Center(
        child: TextButton(
          onPressed: () {
            setState(() => error = null);
            load();
          },
          child: Text(error!),
        ),
      );
    }
    final keys = byId.keys.toList()
      ..sort((a, b) => at(byId[b]!).compareTo(at(byId[a]!)));
    if (keys.isEmpty) {
      return const Center(
          child: Text('No messages yet. Say hi!',
              style: TextStyle(color: Colors.white)));
    }
    return ListView.builder(
      controller: scroll,
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: keys.length,
      itemBuilder: (_, i) {
        final m = byId[keys[i]]!;
        final older = i + 1 < keys.length ? byId[keys[i + 1]] : null;
        final newDay = older == null || day(at(older)) != day(at(m));
        final tail = older == null ||
            newDay ||
            older['sender_id'] != m['sender_id'];
        return Column(children: [
          if (newDay)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                  color: const Color(0xFFF0F2F5),
                  borderRadius: BorderRadius.circular(Rd.chip)),
              child: Text(day(at(m)),
                  style: TextStyle(
                      fontSize: 12, color: Color(0xFF54656F))),
            ),
          bubble(keys[i], m, tail, dark),
        ]);
      },
    );
  }

  PreferredSizeWidget normalBar() {
    return AppBar(
      backgroundColor: Colors.white,
      foregroundColor: Colors.black,
      titleSpacing: 0,
      title: Row(children: [
        avatar(name, otherUserId, 19),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Colors.black)),
              Text(listing,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12.5, color: Color(0xFF667781))),
            ],
          ),
        ),
      ]),
      actions: [
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          tooltip: 'More',
          onSelected: (v) {
            if (v == 'bg') showBgPicker(context);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'bg', child: Text('Chat background')),
          ],
        ),
      ],
    );
  }

  PreferredSizeWidget selectBar(String key, Map<String, dynamic> m) {
    final mine = m['sender_id'] == supabase.auth.currentUser!.id;
    final body = (m['body'] as String?) ?? '';
    final canCopy = m['media_path'] == null && body.isNotEmpty;
    return AppBar(
      leading: IconButton(
          tooltip: 'Cancel selection',
          icon: const Icon(LucideIcons.x),
          onPressed: () => setState(() => selected = null)),
      title: const Text('1 selected', style: TextStyle(fontSize: 18)),
      actions: [
        IconButton(
            tooltip: 'Reply',
            icon: const Icon(LucideIcons.reply),
            onPressed: () => replySel(m, key)),
        if (canCopy)
          IconButton(
              tooltip: 'Copy',
              icon: const Icon(LucideIcons.copy),
              onPressed: () {
                copyText(context, body);
                setState(() => selected = null);
              }),
        IconButton(
            tooltip: 'Forward',
            icon: const Icon(LucideIcons.forward),
            onPressed: () => forwardSel(m)),
        if (mine)
          IconButton(
              tooltip: 'Delete',
              icon: Icon(LucideIcons.trash2, color: context.sv.error),
              onPressed: () => deleteSel(key)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final sel = selected == null ? null : byId[selected!];
    return PopScope(
      canPop: selected == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && selected != null) setState(() => selected = null);
      },
      child: Theme(
        data: buildTheme(Brightness.light),
        child: Scaffold(
          appBar: sel != null ? selectBar(selected!, sel) : normalBar(),
          body: ChatBackground(
            child: Column(children: [
              Expanded(child: messageList(dark)),
              inputBar(dark),
            ]),
          ),
        ),
      ),
    );
  }
}
