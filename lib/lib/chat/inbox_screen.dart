
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../common.dart';
import 'chat_screen.dart';

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  List<Map<String, dynamic>> items = [];
  Map<String, String> names = {};
  Map<String, int> unread = {};

  String query = '';
  String filter = 'All';

  bool loading = true;
  String? error;

  RealtimeChannel? channel;

  String get myId => supabase.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();

    channel = supabase
        .channel('inbox-${identityHashCode(this)}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          callback: (_) {
            load();
          },
        )
        .subscribe();

    load();
  }

  @override
  void dispose() {
    if (channel != null) {
      supabase.removeChannel(channel!);
    }

    super.dispose();
  }

  String? _otherId(Map c) {
    return c['buyer_id'] == myId
        ? c['seller_id']?.toString()
        : c['buyer_id']?.toString();
  }

  String _date(DateTime date) {
    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);
    final messageDay =
        DateTime(date.year, date.month, date.day);

    final difference = today.difference(messageDay).inDays;

    if (difference == 0) return 'Today';
    if (difference == 1) return 'Yesterday';

    return '${date.day}/${date.month}/${date.year}';
  }

  String _time(DateTime date) {
    return '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  Widget _avatar(String name) {
    return CircleAvatar(
      child: Text(
        name.isEmpty ? '?' : name[0].toUpperCase(),
      ),
    );
  }

  Future<void> load() async {
    if (myId.isEmpty) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Please sign in to view messages.';
        });
      }
      return;
    }

    try {
      final rows = await supabase
          .from('conversations')
          .select(
            'id, buyer_id, seller_id, last_message_at, '
            'listings(title), '
            'messages(body, created_at, sender_id, read_at)',
          )
          .order(
            'last_message_at',
            ascending: false,
          )
          .order(
            'created_at',
            referencedTable: 'messages',
            ascending: false,
          )
          .limit(
            1,
            referencedTable: 'messages',
          );

      final ids = rows
          .map(_otherId)
          .whereType<String>()
          .toSet()
          .toList();

      Map<String, String> loadedNames = {};

      if (ids.isNotEmpty) {
        final profiles = await supabase
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', ids);

        loadedNames = {
          for (final p in profiles)
            p['id'].toString():
                (p['full_name'] ?? 'User').toString(),
        };
      }

      final waiting = await supabase
          .from('messages')
          .select('conversation_id')
          .isFilter('read_at', null)
          .neq('sender_id', myId);

      final counts = <String, int>{};

      for (final message in waiting) {
        final id = message['conversation_id'].toString();

        counts[id] = (counts[id] ?? 0) + 1;
      }

      if (!mounted) return;

      setState(() {
        items = List<Map<String, dynamic>>.from(rows);
        names = loadedNames;
        unread = counts;
        error = null;
        loading = false;
      });
    } catch (e) {
      debugPrint('Inbox loading error: $e');

      if (!mounted) return;

      setState(() {
        error = 'Could not load messages. Pull down to retry.';
        loading = false;
      });
    }
  }

  List<Map<String, dynamic>> get shown {
    return items.where((c) {
      final buying = c['buyer_id'] == myId;
      final id = c['id'].toString();

      final name = names[_otherId(c)] ?? 'User';

      final listing =
          (c['listings'] as Map?)?['title'] ?? 'Listing removed';

      final searchText = '$name $listing'.toLowerCase();

      final matchesSearch =
          searchText.contains(query.toLowerCase());

      final matchesFilter = filter == 'All' ||
          (filter == 'Unread' ? (unread[id] ?? 0) > 0 :
          filter == 'Buying' ? buying :
          !buying);

      return matchesSearch && matchesFilter;
    }).toList();
  }

  Widget _filters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 10,
      ),
      child: Row(
        children: [
          for (final f in [
            'All',
            'Unread',
            'Buying',
            'Selling',
          ])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(f),
                selected: filter == f,
                onSelected: (_) {
                  setState(() {
                    filter = f;
                  });
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _search() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: TextField(
        onChanged: (value) {
          setState(() {
            query = value;
          });
        },
        decoration: InputDecoration(
          hintText: 'Search name or product',
          prefixIcon: const Icon(Icons.search),
          filled: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _emptyState(
    IconData icon,
    String title,
    String subtitle,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 55, color: Colors.grey),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(Map<String, dynamic> c) {
    final id = c['id'].toString();

    final name = names[_otherId(c)] ?? 'User';

    final listing =
        (c['listings'] as Map?)?['title'] ?? 'Listing removed';

    final messages = c['messages'] as List? ?? [];

    final last = messages.isEmpty ? null : messages.first as Map;

    final count = unread[id] ?? 0;

    final mine = last != null && last['sender_id'] == myId;

    final lastDate = last == null
        ? null
        : DateTime.parse(last['created_at'].toString()).toLocal();

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 5,
      ),
      leading: _avatar(name),
      title: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            listing.toString(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              if (mine) ...[
                Icon(
                  last['read_at'] != null
                      ? Icons.done_all
                      : Icons.check,
                  size: 16,
                  color: last['read_at'] != null
                      ? const Color(0xFF53BDEB)
                      : Colors.grey,
                ),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Text(
                  last?['body']?.toString() ?? 'No messages yet',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (lastDate != null)
            Text(
              _date(lastDate) == 'Today'
                  ? _time(lastDate)
                  : _date(lastDate),
              style: const TextStyle(fontSize: 11),
            ),
          const SizedBox(height: 5),
          if (count > 0)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 7,
                vertical: 3,
              ),
              decoration: const BoxDecoration(
                color: Color(0xFF00A884),
                shape: BoxShape.circle,
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                ),
              ),
            ),
        ],
      ),
      onTap: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatScreen(
              conversationId: id,
              title: listing.toString(),
            ),
          ),
        );

        load();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final conversations = shown;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Messages',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Column(
        children: [
          _search(),
          _filters(),
          Expanded(
            child: loading
                ? const Center(
                    child: CircularProgressIndicator(),
                  )
                : RefreshIndicator(
                    onRefresh: load,
                    child: conversations.isEmpty
                        ? ListView(
                            physics:
                                const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height: MediaQuery.of(context).size.height * .5,
                                child: error != null
                                    ? _emptyState(
                                        Icons.wifi_off,
                                        'Unable to load messages',
                                        error!,
                                      )
                                    : _emptyState(
                                        Icons.chat_bubble_outline,
                                        'No conversations',
                                        'Your conversations will appear here.',
                                      ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics:
                                const AlwaysScrollableScrollPhysics(),
                            itemCount: conversations.length,
                            itemBuilder: (context, index) {
                              return _tile(conversations[index]);
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
