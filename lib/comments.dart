import 'package:flutter/material.dart';
import 'common.dart';
import 'feed_post.dart' show timeAgo;

class CommentsScreen extends StatefulWidget {
  final String listingId;
  const CommentsScreen({super.key, required this.listingId});

  @override
  State<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends State<CommentsScreen> {
  final ctrl = TextEditingController();
  List<Map<String, dynamic>> items = [];
  bool loading = true, sending = false;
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
          .from('listing_comments')
          .select(
              'id, body, created_at, user_id, profiles(full_name, avatar_path)')
          .eq('listing_id', widget.listingId)
          .order('created_at', ascending: true);
      if (mounted) {
        setState(() {
          items = List<Map<String, dynamic>>.from(rows);
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load comments.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void say(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> send() async {
    final t = ctrl.text.trim();
    if (t.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await supabase.from('listing_comments').insert({
        'listing_id': widget.listingId,
        'user_id': supabase.auth.currentUser!.id,
        'body': t,
      });
      ctrl.clear();
      await load();
    } catch (e) {
      say('Comment not sent. Try again.');
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> remove(String id) async {
    try {
      await supabase.from('listing_comments').delete().eq('id', id);
      await load();
    } catch (e) {
      say('Could not delete.');
    }
  }

  Widget tile(Map<String, dynamic> c) {
    final p = c['profiles'] as Map<String, dynamic>?;
    final ap = (p?['avatar_path'] as String?) ?? '';
    final mine = c['user_id'] == supabase.auth.currentUser?.id;
    return ListTile(
      leading: CircleAvatar(
        backgroundImage: ap.isEmpty
            ? null
            : NetworkImage(supabase.storage.from('avatars').getPublicUrl(ap)),
        child: ap.isEmpty ? const Icon(Icons.person) : null,
      ),
      title: Text((p?['full_name'] as String?) ?? 'User',
          style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(c['body'] as String),
          Text(timeAgo(c['created_at'] as String?),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        ],
      ),
      trailing: mine
          ? IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => remove(c['id'] as String))
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Comments')),
      body: Column(children: [
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : error != null
                  ? Center(child: Text(error!))
                  : items.isEmpty
                      ? const Center(child: Text('No comments yet. Be first!'))
                      : ListView(children: [for (final c in items) tile(c)]),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: ctrl,
                  maxLength: 500,
                  minLines: 1,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Write a comment...',
                    counterText: '',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24)),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                onPressed: sending ? null : send,
                icon: const Icon(Icons.send),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
