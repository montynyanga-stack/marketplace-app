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
