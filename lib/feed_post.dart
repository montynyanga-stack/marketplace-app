import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'common.dart';
import 'blocked.dart';
import 'contact.dart';
import 'report.dart';
import 'reviews.dart';
import 'listing_detail.dart';

String timeAgo(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final s = DateTime.now().difference(d);
  if (s.inMinutes < 1) return 'Just now';
  if (s.inMinutes < 60) return '${s.inMinutes}m ago';
  if (s.inHours < 24) return '${s.inHours}h ago';
  if (s.inDays < 7) return '${s.inDays}d ago';
  return '${d.day}/${d.month}/${d.year}';
}

class FeedPost extends StatelessWidget {
  final Map<String, dynamic> post;
  final VoidCallback onHide;
  const FeedPost({super.key, required this.post, required this.onHide});

  String get id => post['id'] as String;

  void open(BuildContext c) => Navigator.push(
      c,
      MaterialPageRoute(
          builder: (_) => ListingDetailScreen(listingId: id)));

  void say(BuildContext c, String t) {
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> save(BuildContext c) async {
    final err = await favs.toggle(id);
    if (c.mounted) {
      say(c, err ?? (favs.ids.contains(id) ? 'Saved' : 'Removed from saved'));
    }
  }

  void copy(BuildContext c) {
    Clipboard.setData(
        ClipboardData(text: '${post['title']} - ${priceText(post)}'));
    say(c, 'Copied');
  }

  Future<void> block(BuildContext c) async {
    final sid = post['seller_id'] as String?;
    if (sid == null) return;
    final err = await blockUser(sid);
    if (c.mounted) say(c, err ?? 'Seller blocked.');
    if (err == null) onHide();
  }

  void menu(BuildContext c) {
    final mine = supabase.auth.currentUser?.id == post['seller_id'];
    Widget item(BuildContext ctx, IconData i, String t, VoidCallback f) =>
        ListTile(
            leading: Icon(i),
            title: Text(t),
            onTap: () {
              Navigator.pop(ctx);
              f();
            });
    showModalBottomSheet(
      context: c,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          item(ctx, Icons.info_outline, 'View details', () => open(c)),
          item(ctx, Icons.bookmark_border, 'Save post', () => save(c)),
          item(ctx, Icons.copy, 'Copy post text', () => copy(c)),
          item(ctx, Icons.visibility_off_outlined, 'Hide post', onHide),
          if (!mine)
            item(
                ctx,
                Icons.flag_outlined,
                'Report post',
                () => Navigator.push(
                    c,
                    MaterialPageRoute(
                        builder: (_) => ReportScreen(listingId: id)))),
          if (!mine)
            item(ctx, Icons.block, 'Block seller', () => block(c)),
        ]),
      ),
    );
  }

  Widget collage(BuildContext c, List<String> urls) {
    if (urls.isEmpty) return const SizedBox.shrink();
    Widget cell(int i, {Widget? over}) => GestureDetector(
          onTap: () => open(c),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(fit: StackFit.expand, children: [
              Photo(url: urls[i]),
              if (over != null) over,
            ]),
          ),
        );
    const gap = SizedBox(width: 4, height: 4);
    final extra = urls.length - 4;
    final Widget body;
    if (urls.length == 1) {
      body = cell(0);
    } else if (urls.length == 2) {
      body = Row(children: [
        Expanded(child: cell(0)),
        gap,
        Expanded(child: cell(1)),
      ]);
    } else if (urls.length == 3) {
      body = Row(children: [
        Expanded(child: cell(0)),
        gap,
        Expanded(
            child: Column(children: [
          Expanded(child: cell(1)),
          gap,
          Expanded(child: cell(2)),
        ])),
      ]);
    } else {
      final plus = extra > 0
          ? Align(
              alignment: Alignment.bottomRight,
              child: Container(
                margin: const EdgeInsets.all(8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(12)),
                child: Text('+$extra',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
              ))
          : null;
      body = Column(children: [
        Expanded(
            child: Row(children: [
          Expanded(child: cell(0)),
          gap,
          Expanded(child: cell(1)),
        ])),
        gap,
        Expanded(
            child: Row(children: [
          Expanded(child: cell(2)),
          gap,
          Expanded(child: cell(3, over: plus)),
        ])),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: SizedBox(height: urls.length == 1 ? 320 : 300, child: body),
    );
  }

  Widget stat(IconData i, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(i, size: 20, color: Colors.grey.shade700),
        const SizedBox(width: 5),
        Text(t, style: TextStyle(color: Colors.grey.shade700)),
      ]);

  Widget pill(BuildContext c, IconData icon, String label, VoidCallback f) {
    final cs = Theme.of(c).colorScheme;
    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: f,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
          child: FittedBox(
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 18),
              const SizedBox(width: 4),
              Text(label,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final prof = post['profiles'] as Map<String, dynamic>?;
    final biz = (prof?['business_name'] as String?) ?? '';
    final name =
        biz.isNotEmpty ? biz : ((prof?['full_name'] as String?) ?? 'Seller');
    final ap = (prof?['avatar_path'] as String?) ?? '';
    final area = (post['locations'] as Map?)?['name'] as String?;
    final desc = (post['description'] as String?) ?? '';
    final when = timeAgo(post['published_at'] as String?);
    final sub = [when, if (area != null) area].where((e) => e.isNotEmpty).join(' \u2022 ');
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 6),
            child: Row(children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: cs.primaryContainer,
                backgroundImage: ap.isEmpty
                    ? null
                    : NetworkImage(
                        supabase.storage.from('avatars').getPublicUrl(ap)),
                child: ap.isEmpty
                    ? Icon(Icons.person, color: cs.primary)
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    Row(children: [
                      Flexible(
                          child: Text(sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey.shade700))),
                      const SizedBox(width: 4),
                      Icon(Icons.public,
                          size: 14, color: Colors.grey.shade700),
                    ]),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.more_horiz, size: 28),
                onPressed: () => menu(context),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(post['title'] as String,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700)),
                if (desc.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(desc,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15)),
                  ),
                const SizedBox(height: 4),
                Text(priceText(post),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: cs.primary)),
              ],
            ),
          ),
          collage(context, photoUrls(post)),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(children: [
              stat(Icons.thumb_up_outlined, '0'),
              const SizedBox(width: 16),
              stat(Icons.chat_bubble_outline, '0'),
              const SizedBox(width: 16),
              stat(Icons.visibility_outlined, '0 views'),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9),
            child: Row(children: [
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: pill(context, Icons.thumb_up_outlined, 'Like',
                          () => say(context, 'Likes are coming next.')))),
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: pill(
                          context,
                          Icons.chat_bubble_outline,
                          'Comment',
                          () => say(context, 'Comments are coming next.')))),
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: ListenableBuilder(
                        listenable: favs,
                        builder: (context, _) {
                          final on = favs.ids.contains(id);
                          return pill(
                              context,
                              on ? Icons.bookmark : Icons.bookmark_border,
                              on ? 'Saved' : 'Save',
                              () => save(context));
                        },
                      ))),
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: pill(context, Icons.share_outlined, 'Share',
                          () => copy(context)))),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Material(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => open(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.info, size: 20, color: cs.onPrimaryContainer),
                      const SizedBox(width: 8),
                      Text('View Details',
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: cs.onPrimaryContainer)),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right,
                          color: cs.onPrimaryContainer),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
