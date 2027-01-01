import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'design.dart';
import 'chat.dart';
import 'chat_bg.dart';
import 'emoji_panel.dart';
import 'chat_media.dart';
import 'chat_voice.dart';
import 'chat_actions.dart';
import 'notifications.dart';
import 'chat_style.dart';
import 'online.dart';
import 'profile.dart';
import 'package:url_launcher/url_launcher.dart';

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
  String? listingId;
  bool isBuyer = false;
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
          .select('buyer_id, seller_id, listing_id, listings(title)')
          .eq('id', widget.conversationId)
          .single();
      final id = otherId(c);
      final names = await loadNames(
          [if (id != null) id, supabase.auth.currentUser!.id]);
      if (mounted) {
        setState(() {
          name = names[id] ?? 'User';
          otherUserId = id;
          listingId = c['listing_id']?.toString();
          isBuyer = c['buyer_id'] == supabase.auth.currentUser!.id;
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

  Widget shell(Widget child, bool mine, bool tail,
      {EdgeInsets padding = const EdgeInsets.fromLTRB(11, 6, 10, 5)}) {
    return Container(
      margin: EdgeInsets.fromLTRB(15, tail ? 7 : 2, 15, 0),
      padding: padding,
      constraints:
          BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .8),
      decoration: ShapeDecoration(
          color: mine ? chatSent : Colors.white,
          shape: BubbleShape(mine: mine, tail: tail)),
      child: child,
    );
  }

  Widget docBubble(Map m, bool mine, Widget status, bool tail) {
    return shell(
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            DocTile(
                name: (m['media_name'] as String?) ?? 'File',
                size: m['media_size'] as int?,
                path: m['media_path'] as String?),
            status,
          ],
        ),
        mine,
        tail,
        padding: const EdgeInsets.all(5));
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

  Widget photoBubble(
      Map m, bool mine, Widget status, Widget? quote, bool tail) {
    final path = m['media_path'] as String?;
    return shell(
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (quote != null) quote,
            Stack(children: [
              if (path != null)
                ChatImage(path: path)
              else
                SizedBox(
                  width: 240,
                  height: 240,
                  child: Center(
                    child: m['state'] == 'failed'
                        ? Icon(LucideIcons.circleAlert,
                            size: 40, color: chatColors.error)
                        : const CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                      color: Colors.black45,
                      borderRadius: BorderRadius.circular(10)),
                  child: status,
                ),
              ),
            ]),
          ],
        ),
        mine,
        tail,
        padding: const EdgeInsets.all(3));
  }

  Widget voiceBubble(Map m, bool mine, Widget status, bool tail) {
    final path = m['media_path'] as String?;
    return shell(
        VoicePlayer(
            key: ValueKey(path),
            path: path,
            seconds: (m['media_size'] as num?)?.toInt() ?? 0,
            uid: m['sender_id'] as String?,
            who: mine ? 'Me' : name,
            trailing: status),
        mine,
        tail,
        padding: const EdgeInsets.fromLTRB(6, 6, 10, 5));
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

  Widget bubble(String key, Map m, bool tail) {
    final mine = m['sender_id'] == supabase.auth.currentUser!.id;
    final state = m['state'];
    final body = (m['body'] as String?) ?? '';
    const meta = chatGrey;
    final align = mine ? Alignment.centerRight : Alignment.centerLeft;

    if (m['deleted_at'] != null) {
      return Align(
        alignment: align,
        child: shell(
            Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(LucideIcons.ban, size: 16, color: meta),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                    mine
                        ? 'You deleted this message'
                        : 'This message was deleted',
                    style: const TextStyle(
                        fontSize: 14.5,
                        fontStyle: FontStyle.italic,
                        color: meta)),
              ),
              const SizedBox(width: 8),
              Text(clock(at(m)),
                  style: const TextStyle(fontSize: 11, color: meta)),
            ]),
            mine,
            tail),
      );
    }

    final photo = m['photo'] == true || m['media_path'] != null;
    final sticker = !photo && emojiOnly(body);
    final read = state == null && m['read_at'] != null;
    final quote = quoteFor(m);
    Widget statusRow(Color c) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text(
              state == 'failed'
                  ? (photo ? 'Tap to remove' : 'Tap to retry')
                  : clock(at(m)),
              style: TextStyle(
                  fontSize: 11,
                  color: state == 'failed' ? chatColors.error : c)),
          if (mine) ...[
            const SizedBox(width: 3),
            Icon(
                state == null
                    ? (read ? LucideIcons.checkCheck : LucideIcons.check)
                    : state == 'sending'
                        ? LucideIcons.clock
                        : LucideIcons.circleAlert,
                color: state == 'failed'
                    ? chatColors.error
                    : (read ? tickBlue : c),
                size: 15),
          ],
        ]);
    final status = statusRow(meta);
    Widget content;
    if (photo) {
      content = m['media_name'] == 'voice.m4a'
          ? voiceBubble(m, mine, status, tail)
          : m['media_type'] == 'file'
              ? docBubble(m, mine, status, tail)
              : photoBubble(m, mine, statusRow(Colors.white), quote, tail);
    } else if (sticker) {
      content = Padding(
        padding: EdgeInsets.fromLTRB(15, tail ? 7 : 2, 15, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            if (quote != null) shell(quote, mine, false, padding: const EdgeInsets.all(4)),
            Text(body, style: const TextStyle(fontSize: 54)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: mine ? chatSent : Colors.white,
                  borderRadius: BorderRadius.circular(12)),
              child: status,
            ),
          ],
        ),
      );
    } else {
      content = shell(
          Column(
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
                      style: const TextStyle(
                          fontSize: 14.5, height: 1.35, color: chatInk)),
                  status,
                ],
              ),
            ],
          ),
          mine,
          tail);
    }
    final isSel = selected == key;
    return Container(
      width: double.infinity,
      color: isSel
          ? chatGreen.withOpacity(0.28)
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

  Widget barIcon(IconData icon, String tip, VoidCallback onPressed) =>
      IconButton(
        tooltip: tip,
        constraints: const BoxConstraints(minWidth: 42, minHeight: 43),
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        icon: Icon(icon, size: 22, color: chatGrey),
        onPressed: onPressed,
      );

  Widget inputBar() {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (replyTo != null && !recording)
        ReplyBar(
            who: '${replyTo!['who']}',
            text: '${replyTo!['text']}',
            onClose: () => setState(() => replyTo = null)),
      if (recording)
        Container(
          margin: const EdgeInsets.fromLTRB(7, 4, 7, 4),
          decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(28)),
          child: VoiceRecorderBar(
              onCancel: () => setState(() => recording = false),
              onDone: (file, secs) {
                setState(() => recording = false);
                sendVoiceNote(file, secs);
              }),
        )
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(7, 4, 8, 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 43),
                padding: const EdgeInsets.only(left: 6, right: 4),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24)),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      barIcon(
                          showEmoji ? LucideIcons.keyboard : LucideIcons.smile,
                          'Emoji and stickers',
                          toggleEmoji),
                      Expanded(
                        child: TextField(
                          controller: ctrl,
                          focusNode: focus,
                          minLines: 1,
                          maxLines: 5,
                          textCapitalization: TextCapitalization.sentences,
                          style:
                              const TextStyle(fontSize: 15.5, color: chatInk),
                          decoration: const InputDecoration(
                              hintText: 'Message',
                              hintStyle:
                                  TextStyle(fontSize: 15.5, color: chatGrey),
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 11)),
                        ),
                      ),
                      barIcon(LucideIcons.paperclip, 'Document', sendDoc),
                      barIcon(LucideIcons.camera, 'Photo', sendPhoto),
                    ]),
              ),
            ),
            const SizedBox(width: 7),
            Semantics(
              button: true,
              label: hasText ? 'Send' : 'Voice note',
              child: Material(
                color: chatGreen,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: hasText
                      ? () => send()
                      : () => setState(() => recording = true),
                  child: SizedBox(
                      width: 43,
                      height: 43,
                      child: Icon(
                          hasText ? LucideIcons.send : LucideIcons.mic,
                          size: 22,
                          color: Colors.white)),
                ),
              ),
            ),
          ]),
        ),
      if (showEmoji)
        Material(
          color: Colors.white,
          child: EmojiPanel(
            onEmoji: insertEmoji,
            onSticker: (s) => send(null, s),
          ),
        ),
      // White strip behind the Android navigation area.
      Container(
          height: MediaQuery.paddingOf(context).bottom, color: Colors.white),
    ]);
  }

  Widget messageList() {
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
      return Center(
          child: chip('No messages yet. Say hi!'));
    }
    return ListView.builder(
      controller: scroll,
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: keys.length,
      // Keeps each voice player with its own message when new ones arrive.
      findChildIndexCallback: (k) {
        final i = keys.indexOf((k as ValueKey<String>).value);
        return i < 0 ? null : i;
      },
      itemBuilder: (_, i) {
        final m = byId[keys[i]]!;
        final older = i + 1 < keys.length ? byId[keys[i + 1]] : null;
        final newDay = older == null || day(at(older)) != day(at(m));
        final tail = older == null ||
            newDay ||
            older['sender_id'] != m['sender_id'];
        return Column(key: ValueKey<String>(keys[i]), children: [
          if (newDay) chip(chatDay(at(m))),
          bubble(keys[i], m, tail),
        ]);
      },
    );
  }

  Widget chip(String text) => Container(
        margin: const EdgeInsets.only(top: 8, bottom: 2),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
            color: const Color(0xF0E9ECEF),
            borderRadius: BorderRadius.circular(7)),
        child: Text(text,
            style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Color(0xFF54656F))),
      );

  Future<void> callSeller() async {
    try {
      final rows = await supabase
          .rpc('get_listing_contact', params: {'p_listing_id': listingId});
      final list = List<Map<String, dynamic>>.from(rows as List);
      final phone = list.isEmpty ? null : list.first['phone'] as String?;
      if (phone == null || phone.isEmpty) {
        snack('This seller has no phone number.');
        return;
      }
      final ok = await launchUrl(Uri(scheme: 'tel', path: phone),
          mode: LaunchMode.externalApplication);
      if (!ok) snack('Could not open the phone app.');
    } catch (e) {
      snack(e.toString().contains('Too many')
          ? 'Too many requests. Try again later.'
          : 'Could not get contact. Try again.');
    }
  }

  AppBar whiteBar(
      {Widget? leading,
      required Widget title,
      required List<Widget> actions}) {
    return AppBar(
      toolbarHeight: 50,
      backgroundColor: Colors.white,
      foregroundColor: chatIcon,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      iconTheme: const IconThemeData(color: chatIcon, size: 23),
      actionsIconTheme: const IconThemeData(color: chatIcon, size: 23),
      systemOverlayStyle: const SystemUiOverlayStyle(
          statusBarColor: Colors.white,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
          systemNavigationBarColor: Colors.white,
          systemNavigationBarIconBrightness: Brightness.dark),
      leadingWidth: 44,
      leading: leading ??
          IconButton(
              tooltip: 'Back',
              icon: const Icon(LucideIcons.arrowLeft),
              onPressed: () => Navigator.maybePop(context)),
      titleSpacing: 0,
      title: title,
      actions: actions,
    );
  }

  PreferredSizeWidget normalBar() {
    return whiteBar(
      title: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openProfile(context, otherUserId),
        child: Row(children: [
          avatar(name, otherUserId, 17),
          const SizedBox(width: 10),
          Expanded(
            child: ValueListenableBuilder<Set<String>>(
              valueListenable: onlineTracker.ids,
              builder: (_, online, __) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: chatInk)),
                  Text(online.contains(otherUserId) ? 'online' : listing,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: chatGrey)),
                ],
              ),
            ),
          ),
        ]),
      ),
      actions: [
        if (isBuyer && listingId != null)
          IconButton(
              tooltip: 'Call seller',
              icon: const Icon(LucideIcons.phone),
              onPressed: callSeller),
        PopupMenuButton<String>(
          icon: const Icon(LucideIcons.ellipsisVertical),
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
    return whiteBar(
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
              icon: Icon(LucideIcons.trash2, color: chatColors.error),
              onPressed: () => deleteSel(key)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final sel = selected == null ? null : byId[selected!];
    return PopScope(
      canPop: selected == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && selected != null) setState(() => selected = null);
      },
      child: Theme(
        data: chatTheme(),
        child: Scaffold(
          appBar: sel != null ? selectBar(selected!, sel) : normalBar(),
          body: ChatBackground(
            child: Column(children: [
              Expanded(
                child: Stack(children: [
                  Positioned.fill(child: messageList()),
                  Positioned(
                    right: 14,
                    bottom: 8,
                    child: AnimatedBuilder(
                      animation: scroll,
                      builder: (_, __) =>
                          !scroll.hasClients || scroll.offset < 300
                              ? const SizedBox.shrink()
                              : Material(
                                  color: const Color(0xF2FFFFFF),
                                  shape: const CircleBorder(),
                                  child: IconButton(
                                      tooltip: 'Latest messages',
                                      icon: const Icon(LucideIcons.chevronsDown,
                                          size: 20, color: chatGrey),
                                      onPressed: () => scroll.jumpTo(0)),
                                ),
                    ),
                  ),
                ]),
              ),
              inputBar(),
            ]),
          ),
        ),
      ),
    );
  }
}
