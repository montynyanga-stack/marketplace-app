import 'package:flutter/material.dart';
import 'common.dart';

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
  List<Map<String, dynamic>> msgs = [];
  bool loading = true;
  bool sending = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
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
      try {
        await supabase.rpc('mark_conversation_read',
            params: {'p_conversation': widget.conversationId});
      } catch (_) {}
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load messages.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> send() async {
    final text = ctrl.text.trim();
    if (text.isEmpty) return;
    setState(() => sending = true);
    try {
      await supabase.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': supabase.auth.currentUser!.id,
        'body': text,
      });
      ctrl.clear();
      await load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = supabase.auth.currentUser!.id;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, overflow: TextOverflow.ellipsis)),
      body: Column(
        children: [
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                    ? Center(
                        child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(error!)))
                    : RefreshIndicator(
                        onRefresh: load,
                        child: ListView.builder(
                          reverse: true,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(12),
                          itemCount: msgs.length,
                          itemBuilder: (context, i) {
                            final m = msgs[i];
                            final mine = m['sender_id'] == me;
                            return Align(
                              alignment: mine
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 3),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 8),
                                constraints: BoxConstraints(
                                    maxWidth:
                                        MediaQuery.of(context).size.width * 0.75),
                                decoration: BoxDecoration(
                                  color: mine
                                      ? Theme.of(context)
                                          .colorScheme
                                          .primaryContainer
                                      : Theme.of(context)
                                          .colorScheme
                                          .surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(m['body'] as String),
                              ),
                            );
                          },
                        ),
                      ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      minLines: 1,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: 'Type a message',
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24)),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: sending ? null : send,
                    icon: const Icon(Icons.send),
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

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  List<Map<String, dynamic>> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final rows = await supabase
          .from('conversations')
          .select('id, buyer_id, last_message_at, listings(title)')
          .order('last_message_at', ascending: false);
      if (mounted) {
        setState(() {
          items = List<Map<String, dynamic>>.from(rows);
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load chats.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = supabase.auth.currentUser!.id;
    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24), child: Text(error!)))
              : items.isEmpty
                  ? const Center(child: Text('No conversations yet.'))
                  : RefreshIndicator(
                      onRefresh: load,
                      child: ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final c = items[i];
                          final listing = c['listings'] as Map<String, dynamic>?;
                          final title =
                              (listing?['title'] as String?) ?? 'Listing removed';
                          final asBuyer = c['buyer_id'] == me;
                          return ListTile(
                            leading: const CircleAvatar(
                                child: Icon(Icons.chat_bubble_outline)),
                            title: Text(title,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                                asBuyer ? 'You are the buyer' : 'You are the seller'),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => ChatScreen(
                                      conversationId: c['id'] as String,
                                      title: title)),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
