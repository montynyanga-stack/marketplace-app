import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'chat_view.dart';
import 'common.dart';
import 'design.dart';
import 'feed_post.dart' show shortAgo;
import 'listing_detail.dart';
import 'orders.dart';
import 'profile.dart';
import 'requests.dart';
import 'social.dart';

/// Number of unread notifications (shown on the bell).
final notifUnread = ValueNotifier<int>(0);

Future<void> refreshNotifUnread() async {
  try {
    final me = supabase.auth.currentUser?.id;
    if (me == null) {
      notifUnread.value = 0;
      return;
    }
    final rows = await supabase
        .from('notifications')
        .select('id')
        .eq('user_id', me)
        .isFilter('read_at', null)
        .limit(100);
    notifUnread.value = (rows as List).length;
  } catch (_) {}
}

/// Called when a chat is opened, so its message notification stops counting.
Future<void> markConversationNotifsRead(String conversationId) async {
  try {
    final me = supabase.auth.currentUser?.id;
    if (me == null) return;
    await supabase
        .from('notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('user_id', me)
        .eq('conversation_id', conversationId)
        .isFilter('read_at', null);
    refreshNotifUnread();
  } catch (_) {}
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> items = [];
  Map<String, Map<String, dynamic>> people = {};
  Map<String, String> titles = {};
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final me = supabase.auth.currentUser!.id;
      final rows = await supabase
          .from('notifications')
          .select('*')
          .eq('user_id', me)
          .order('created_at', ascending: false)
          .limit(60);
      final list = List<Map<String, dynamic>>.from(
          (rows as List).map((e) => Map<String, dynamic>.from(e as Map)));
      final actorIds =
          list.map((n) => n['actor_id']).whereType<String>().toSet().toList();
      final listingIds =
          list.map((n) => n['listing_id']).whereType<String>().toSet().toList();
      final p = <String, Map<String, dynamic>>{};
      final t = <String, String>{};
      if (actorIds.isNotEmpty) {
        try {
          final pr = await supabase
              .from('profiles')
              .select('id, full_name, avatar_path')
              .inFilter('id', actorIds);
          for (final x in (pr as List)) {
            final m = Map<String, dynamic>.from(x as Map);
            p['${m['id']}'] = m;
          }
        } catch (_) {}
      }
      if (listingIds.isNotEmpty) {
        try {
          final lr = await supabase
              .from('listings')
              .select('id, title')
              .inFilter('id', listingIds);
          for (final x in (lr as List)) {
            t['${x['id']}'] = '${x['title']}';
          }
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        items = list;
        people = p;
        titles = t;
        error = null;
      });
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load notifications.');
    } finally {
      if (mounted) setState(() => loading = false);
      refreshNotifUnread();
    }
  }

  String nameOf(Map<String, dynamic> n) {
    final name = (people['${n['actor_id']}']?['full_name'] as String?)?.trim();
    return (name == null || name.isEmpty) ? 'Someone' : name;
  }

  String textOf(Map<String, dynamic> n) {
    final who = nameOf(n);
    final title = titles['${n['listing_id']}'];
    final body = (n['body'] as String?) ?? '';
    switch (n['kind']) {
      case 'reaction':
        final e = reactionEmoji[body] ?? reactionEmoji['like']!;
        return '$who reacted $e to ${title == null ? 'your listing' : '"$title"'}';
      case 'comment':
        return '$who commented on ${title == null ? 'your listing' : '"$title"'}: $body';
      case 'message':
        return '$who sent you a message: $body';
      case 'request':
        return '$who is looking for: $body';
      case 'offer':
        return '$who sent you an offer for "$body"';
      case 'order':
        return body.isEmpty ? '$who updated an order' : body;
      default:
        return '$who did something';
    }
  }

  IconData iconOf(String? kind) {
    switch (kind) {
      case 'comment':
        return LucideIcons.messageSquare;
      case 'message':
        return LucideIcons.mail;
      case 'request':
        return LucideIcons.megaphone;
      case 'offer':
        return LucideIcons.tag;
      case 'order':
        return LucideIcons.package;
      default:
        return LucideIcons.thumbsUp;
    }
  }

  Future<void> markRead(Map<String, dynamic> n) async {
    if (n['read_at'] != null) return;
    setState(() => n['read_at'] = DateTime.now().toUtc().toIso8601String());
    try {
      await supabase
          .from('notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', n['id']);
    } catch (_) {}
    refreshNotifUnread();
  }

  Future<void> markAllRead() async {
    try {
      final me = supabase.auth.currentUser!.id;
      await supabase
          .from('notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('user_id', me)
          .isFilter('read_at', null);
    } catch (_) {}
    await load();
  }

  void open(Map<String, dynamic> n) {
    markRead(n);
    if (n['order_id'] != null) {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => OrderDetailScreen(orderId: '${n['order_id']}')));
    } else if (n['request_id'] != null) {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  BuyerRequestScreen(requestId: '${n['request_id']}')));
    } else if (n['kind'] == 'message' && n['conversation_id'] != null) {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ChatScreen(
                  conversationId: '${n['conversation_id']}',
                  title: nameOf(n))));
    } else if (n['listing_id'] != null) {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  ListingDetailScreen(listingId: '${n['listing_id']}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (items.any((n) => n['read_at'] == null))
            TextButton(onPressed: markAllRead, child: const Text('Mark all read')),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? SvEmptyState(
                  icon: LucideIcons.circleAlert,
                  title: error!,
                  actionLabel: 'Try again',
                  onAction: load)
              : items.isEmpty
                  ? const SvEmptyState(
                      icon: LucideIcons.bell,
                      title: 'No notifications yet.',
                      message:
                          'You will see reactions, comments and messages here.')
                  : RefreshIndicator(
                      onRefresh: load,
                      child: ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (ctx, i) {
                          final n = items[i];
                          final unread = n['read_at'] == null;
                          final ap = (people['${n['actor_id']}']?['avatar_path']
                                  as String?) ??
                              '';
                          return Material(
                            color: unread
                                ? cs.primaryContainer.withOpacity(0.35)
                                : Colors.transparent,
                            child: ListTile(
                              onTap: () => open(n),
                              leading: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  GestureDetector(
                                    onTap: () => openProfile(
                                        context, n['actor_id'] as String?),
                                    child: CircleAvatar(
                                    radius: 24,
                                    backgroundColor: cs.primaryContainer,
                                    backgroundImage: ap.isEmpty
                                        ? null
                                        : NetworkImage(supabase.storage
                                            .from('avatars')
                                            .getPublicUrl(ap)),
                                    child: ap.isEmpty
                                        ? Icon(LucideIcons.userRound, color: cs.primary)
                                        : null,
                                  )),
                                  Positioned(
                                    right: -4,
                                    bottom: -4,
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                          color: cs.primary,
                                          shape: BoxShape.circle),
                                      child: Icon(iconOf(n['kind'] as String?),
                                          size: 11, color: cs.onPrimary),
                                    ),
                                  ),
                                ],
                              ),
                              title: Text(textOf(n),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontWeight: unread
                                          ? FontWeight.w700
                                          : FontWeight.w500)),
                              subtitle:
                                  Text(shortAgo(n['created_at'] as String?)),
                              trailing: unread
                                  ? Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                          color: cs.primary,
                                          shape: BoxShape.circle))
                                  : null,
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
