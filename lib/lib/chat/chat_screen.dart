import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../common.dart';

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

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}

String _clock(dynamic value) {
  if (value == null) return '';
  final date = DateTime.tryParse(value.toString())?.toLocal();
  if (date == null) return '';
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final period = date.hour >= 12 ? 'PM' : 'AM';
  return '$hour:$minute $period';
}

class ChatScreen extends StatefulWidget {
  final String conversationId;
  final String title;
  final String? subtitle;

  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.title,
    this.subtitle,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final ctrl = TextEditingController();
  final focusNode = FocusNode();
  final scrollCtrl = ScrollController();

  List<Map<String, dynamic>> msgs = [];
  bool loading = true;
  bool sending = false;
  String? error;
  RealtimeChannel? channel;

  late String headerTitle;
  String? headerSubtitle;

  @override
  void initState() {
    super.initState();
    headerTitle = widget.title;
    headerSubtitle = widget.subtitle;
    load();
    _listenForMessages();
    if (widget.subtitle == null) _loadHeader();
  }

  Future<void> _loadHeader() async {
    try {
      final me = supabase.auth.currentUser?.id;
      if (me == null) return;

      final row = await supabase
          .from('conversations')
          .select('buyer_id, seller_id, listings(title)')
          .eq('id', widget.conversationId)
          .maybeSingle();

      if (row == null) return;

      final peerId = row['buyer_id'] == me
          ? row['seller_id']
          : row['buyer_id'];

      final profile = await supabase
          .from('profiles')
          .select('full_name')
          .eq('id', peerId)
          .maybeSingle();

      final listing = row['listings'] as Map<String, dynamic>?;

      if (!mounted) return;

      setState(() {
        headerTitle =
            (profile?['full_name'] as String?)?.trim().isNotEmpty == true
                ? (profile!['full_name'] as String).trim()
                : 'Marketplace user';
        headerSubtitle = listing?['title'] as String? ?? widget.title;
      });
    } catch (_) {}
  }

  void _listenForMessages() {
    channel = supabase.channel('chat-${widget.conversationId}')
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'messages',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'conversation_id',
          value: widget.conversationId,
        ),
        callback: (_) => load(markRead: false),
      )
      ..subscribe();
  }

  @override
  void dispose() {
    if (channel != null) supabase.removeChannel(channel!);
    ctrl.dispose();
    focusNode.dispose();
    scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> load({bool markRead = true}) async {
    try {
      final rows = await supabase
          .from('messages')
          .select('id, sender_id, body, created_at')
          .eq('conversation_id', widget.conversationId)
          .order('created_at', ascending: false)
          .limit(100);

      if (mounted) {
        setState(() {
          msgs = List<Map<String, dynamic>>.from(rows);
          error = null;
        });
      }

      if (markRead) {
        try {
          await supabase.rpc(
            'mark_conversation_read',
            params: {'p_conversation': widget.conversationId},
          );
        } catch (_) {}
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          error = 'Could not load messages. Pull down to try again.';
        });
      }
    } finally {
      if (mounted && loading) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> send() async {
    final text = ctrl.text.trim();
    final userId = supabase.auth.currentUser?.id;

    if (text.isEmpty || sending || userId == null) return;

    setState(() => sending = true);

    try {
      await supabase.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': userId,
        'body': text,
      });

      ctrl.clear();
      await load(markRead: false);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyError(e))),
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Widget _messageBubble(Map<String, dynamic> message, String myId) {
    final mine = message['sender_id'] == myId;
    final cs = Theme.of(context).colorScheme;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * .78,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          padding: const EdgeInsets.fromLTRB(13, 9, 11, 7),
          decoration: BoxDecoration(
            color: mine ? cs.primaryContainer : cs.surfaceContainerHighest,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(17),
              topRight: const Radius.circular(17),
              bottomLeft: Radius.circular(mine ? 17 : 5),
              bottomRight: Radius.circular(mine ? 5 : 17),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  (message['body'] as String?) ?? '',
                  style: TextStyle(
                    color: mine ? cs.onPrimaryContainer : cs.onSurface,
                    fontSize: 15,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                _clock(message['created_at']),
                style: TextStyle(
                  fontSize: 10,
                  color: mine
                      ? cs.onPrimaryContainer.withValues(alpha: .7)
                      : cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = supabase.auth.currentUser?.id ?? '';
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              radius: 19,
              backgroundColor: cs.primaryContainer,
              child: Text(
                _initials(headerTitle),
                style: TextStyle(
                  color: cs.onPrimaryContainer,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    headerTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (headerSubtitle != null && headerSubtitle!.isNotEmpty)
                    Text(
                      headerSubtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(error!, textAlign: TextAlign.center),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: () => load(),
                              icon: const Icon(LucideIcons.refreshCw),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => load(),
                        child: msgs.isEmpty
                            ? ListView(
                                children: const [
                                  SizedBox(height: 150),
                                  Center(child: Text('Start the conversation')),
                                ],
                              )
                            : ListView.builder(
                                controller: scrollCtrl,
                                reverse: true,
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(12, 14, 12, 18),
                                itemCount: msgs.length,
                                itemBuilder: (context, i) {
                                  return _messageBubble(msgs[i], me);
                                },
                              ),
                      ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              decoration: BoxDecoration(
                color: cs.surface,
                border: Border(
                  top: BorderSide(
                    color: cs.outlineVariant.withValues(alpha: .5),
                  ),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      focusNode: focusNode,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      onSubmitted: (_) => send(),
                      decoration: InputDecoration(
                        hintText: 'Type a message',
                        filled: true,
                        fillColor:
                            cs.surfaceContainerHighest.withValues(alpha: .55),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(25),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(25),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 17,
                          vertical: 11,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 46,
                    width: 46,
                    child: FilledButton(
                      onPressed: sending ? null : send,
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.zero,
                        shape: const CircleBorder(),
                      ),
                      child: sending
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(LucideIcons.send, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
