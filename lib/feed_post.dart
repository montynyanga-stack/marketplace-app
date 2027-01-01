import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'common.dart';
import 'design.dart';
import 'blocked.dart';
import 'contact.dart';
import 'report.dart';
import 'reviews.dart';
import 'listing_detail.dart';
import 'online.dart';
import 'reactions.dart';
import 'profile.dart';
import 'social.dart';
import 'app_icons.dart';
import 'bounce.dart';
import 'share_sheet.dart';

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

// Short Facebook-style time: 5m, 4h, 2d
String shortAgo(String? iso) {
  final d = iso == null ? null : DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final s = DateTime.now().difference(d);
  if (s.inMinutes < 1) return 'Now';
  if (s.inMinutes < 60) return '${s.inMinutes}m';
  if (s.inHours < 24) return '${s.inHours}h';
  if (s.inDays < 7) return '${s.inDays}d';
  return '${d.day}/${d.month}/${d.year}';
}

String compact(num n) {
  final v = n.toInt();
  if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(1)}M';
  if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}K';
  return '$v';
}

/// Post text that cuts off after 2 lines with an inline "...see more".
class SeeMoreText extends StatefulWidget {
  final String text;
  final int maxLines;
  const SeeMoreText(this.text, {super.key, this.maxLines = 3});

  @override
  State<SeeMoreText> createState() => _SeeMoreTextState();
}

class _SeeMoreTextState extends State<SeeMoreText> {
  bool open = false;
  static const style = TextStyle(fontSize: 14.5, height: 1.4);
  late final TapGestureRecognizer tap = TapGestureRecognizer()
    ..onTap = () => setState(() => open = true);

  @override
  void dispose() {
    tap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dir = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(builder: (context, box) {
      final full = Text(widget.text, style: style);
      if (open) return full;
      final tp = TextPainter(
        text: TextSpan(text: widget.text, style: style),
        maxLines: widget.maxLines,
        textDirection: dir,
        textScaler: scaler,
      )..layout(maxWidth: box.maxWidth);
      if (!tp.didExceedMaxLines) return full;
      final more = TextPainter(
        text: const TextSpan(text: '\u2026 see more', style: style),
        textDirection: dir,
        textScaler: scaler,
      )..layout();
      final x = math.max(0.0, box.maxWidth - more.width - 6);
      final y = tp.height - tp.preferredLineHeight / 2;
      var cut = tp.getPositionForOffset(Offset(x, y)).offset;
      cut = cut.clamp(0, widget.text.length);
      final head = widget.text.substring(0, cut).trimRight();
      return Text.rich(TextSpan(style: style, children: [
        TextSpan(text: head),
        const TextSpan(text: '\u2026 '),
        TextSpan(
            text: 'see more',
            recognizer: tap,
            style: TextStyle(
                color: Colors.grey.shade700, fontWeight: FontWeight.w600)),
      ]));
    });
  }
}

/// Shows the blue badge only when the seller profile carries a verified flag.
/// (The feed query does not select one yet, so it stays hidden until the
/// verification column is added to the query.)
bool isVerified(Map<String, dynamic>? prof) =>
    prof?['is_verified'] == true || prof?['verified'] == true;

class FeedPost extends StatelessWidget {
  final Map<String, dynamic> post;
  final Map<String, dynamic>? stats;
  final VoidCallback onHide;
  final VoidCallback onLike;
  final void Function(String reaction)? onReact;
  final VoidCallback onComment;
  final VoidCallback? onShare;
  const FeedPost({
    super.key,
    required this.post,
    required this.onHide,
    required this.onLike,
    this.onReact,
    required this.onComment,
    this.onShare,
    this.stats,
  });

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

  void share(BuildContext c) =>
      showShareSheet(c, text: shareTextFor(post), onShared: onShare);

  void copy(BuildContext c) {
    Clipboard.setData(ClipboardData(text: shareTextFor(post)));
    say(c, 'Link copied. Paste it to share.');
    onShare?.call();
  }

  Future<void> block(BuildContext c) async {
    final sid = post['seller_id'] as String?;
    if (sid == null) return;
    final err = await blockUser(sid);
    if (c.mounted) say(c, err ?? 'Seller blocked.');
    if (err == null) onHide();
  }

  Future<void> delete(BuildContext c) async {
    final messenger = ScaffoldMessenger.of(c);
    final ok = await showDialog<bool>(
      context: c,
      builder: (d) => AlertDialog(
        title: const Text('Delete post?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final gone =
          await supabase.from('listings').delete().eq('id', id).select('id');
      if (gone.isEmpty) throw Exception('not deleted');
      onHide();
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(const SnackBar(content: Text('Post deleted.')));
    } catch (_) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Could not delete. Try again.')));
    }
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
          item(ctx, LucideIcons.info, 'View details', () => open(c)),
          item(ctx, LucideIcons.bookmark, 'Save post', () => save(c)),
          item(ctx, LucideIcons.copy, 'Copy post text', () => copy(c)),
          item(ctx, LucideIcons.eyeOff, 'Hide post', onHide),
          if (mine)
            item(ctx, LucideIcons.trash2, 'Delete post', () => delete(c)),
          if (!mine)
            item(
                ctx,
                LucideIcons.flag,
                'Report seller',
                () => Navigator.push(
                    c,
                    MaterialPageRoute(
                        builder: (_) => ReportScreen(listingId: id)))),
          if (!mine)
            item(ctx, LucideIcons.ban, 'Block seller', () => block(c)),
        ]),
      ),
    );
  }

  Widget collage(BuildContext c, List<String> urls) {
    if (urls.isEmpty) return const SizedBox.shrink();
    Widget cell(int i, {Widget? over}) => GestureDetector(
          onTap: () => open(c),
          child: ClipRRect(
            borderRadius: BorderRadius.zero,
            child: Stack(fit: StackFit.expand, children: [
              Photo(url: urls[i]),
              if (over != null) over,
            ]),
          ),
        );
    const gap = SizedBox(width: 2, height: 2);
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
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Stack(fit: StackFit.expand, children: [
        body,
        if (urls.length > 1)
          Positioned(
            top: 8,
            right: 8,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(10)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(LucideIcons.image, size: 13, color: Colors.white),
                  const SizedBox(width: 4),
                  Text('${urls.length}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }

  // Avatar with green "online" dot (shows when the seller is online)
  Widget avatar(BuildContext c, String ap, String? sellerId) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openProfile(c, sellerId),
        child: _avatarBase(c, ap, sellerId),
      );

  Widget _avatarBase(BuildContext c, String ap, String? sellerId) {
    final cs = Theme.of(c).colorScheme;
    return OnlineBadge(
      userId: sellerId,
      size: 12,
      child: CircleAvatar(
        radius: 20,
        backgroundColor: cs.primaryContainer,
        backgroundImage: ap.isEmpty
            ? null
            : NetworkImage(
                supabase.storage.from('avatars').getPublicUrl(ap)),
        child: ap.isEmpty ? Icon(LucideIcons.userRound, color: cs.primary) : null,
      ),
    );
  }

  // Blue circle with a white thumb, like Facebook's reaction badge
  Widget reactionBadge(Color c) => Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        child: const Icon(LucideIcons.thumbsUp, size: 11, color: Colors.white),
      );

  // Flat action: icon + label (counts live in the summary row above)
  Widget actionBtn(BuildContext c, Widget icon, String label, VoidCallback f,
      {Color? color, VoidCallback? onLongPress}) {
    final col = color ?? c.sv.textSecondary;
    return InkWell(
      borderRadius: BorderRadius.circular(Rd.chip),
      onTap: f,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 42),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              IconTheme(data: IconThemeData(size: 19, color: col), child: icon),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600, color: col)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget slot(Widget child) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = context.sv;
    final prof = post['profiles'] as Map<String, dynamic>?;
    final biz = (prof?['business_name'] as String?) ?? '';
    final name =
        biz.isNotEmpty ? biz : ((prof?['full_name'] as String?) ?? 'Seller');
    final ap = (prof?['avatar_path'] as String?) ?? '';
    final area = (post['locations'] as Map?)?['name'] as String?;
    final desc = (post['description'] as String?) ?? '';
    final title = (post['title'] as String?) ?? '';
    final body = desc.isEmpty ? title : '$title\n$desc';
    final when = shortAgo(post['published_at'] as String?);
    final sub = [when, if (area != null) area]
        .where((e) => e.isNotEmpty)
        .join(' \u2022 ');
    final liked = stats?['liked'] == true;
    final mine =
        stats?['my_reaction'] as String? ?? (liked ? 'like' : null);
    var kinds = topReactions(stats?['reactions']);
    if (kinds.isEmpty) kinds = ['like'];
    final likes = ((stats?['likes'] ?? 0) as num).toInt();
    final comments = ((stats?['comments'] ?? 0) as num).toInt();
    final shares = ((stats?['shares'] ?? 0) as num).toInt();
    final grey = c.textMuted;
    final content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: avatar, name, time and place, overflow menu
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 4, 4),
            child: Row(children: [
              avatar(context, ap, post['seller_id'] as String?),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Flexible(
                        child: Text(name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary)),
                      ),
                      if (isVerified(prof)) ...[
                        const SizedBox(width: 4),
                        const VerifiedBadge(size: 16),
                      ],
                    ]),
                    const SizedBox(height: 1),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: grey)),
                  ],
                ),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                tooltip: 'More',
                icon: Icon(LucideIcons.ellipsis, size: 22, color: grey),
                onPressed: () => menu(context),
              ),
            ]),
          ),
          // Post text with "...see more"
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
            child: SeeMoreText(body),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Row(children: [
              Expanded(
                child: Text(priceText(post),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: c.brandPrimary)),
              ),
              Material(
                color: c.brandPrimary.withOpacity(0.10),
                borderRadius: BorderRadius.circular(Rd.chip),
                child: InkWell(
                  borderRadius: BorderRadius.circular(Rd.chip),
                  onTap: () => open(context),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 36),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 14, right: 8),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('View details',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: c.brandPrimary)),
                        const SizedBox(width: 2),
                        Icon(LucideIcons.chevronRight,
                            size: 16, color: c.brandPrimary),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: collage(context, photoUrls(post)),
            ),
          ),
          // Reactions summary: [badge] 65        38 comments . 1 share
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(children: [
              if (likes > 0 || liked)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ReactionsScreen(listingId: id))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    reactionStack(kinds, size: 20),
                    const SizedBox(width: 6),
                    Text(
                        liked
                            ? (likes <= 1
                                ? 'You'
                                : 'You and ${likes - 1} others')
                            : '$likes',
                        style: TextStyle(fontSize: 13, color: grey)),
                  ]),
                ),
              const Spacer(),
              if (comments > 0)
                GestureDetector(
                  onTap: onComment,
                  child: Text('$comments comment${comments == 1 ? '' : 's'}',
                      style: TextStyle(fontSize: 13, color: grey)),
                ),
              if (comments > 0 && shares > 0)
                Text('  \u2022  ', style: TextStyle(color: grey)),
              if (shares > 0)
                Text('$shares share${shares == 1 ? '' : 's'}',
                    style: TextStyle(fontSize: 13, color: grey)),
            ]),
          ),
          // Action row: Like | Comment | Share
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Divider(height: 1, color: c.divider),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
            child: Row(children: [
              slot(Builder(
                  builder: (bctx) => actionBtn(
                        context,
                        (mine != null && mine != 'like')
                            ? Text(reactionEmoji[mine]!,
                                style: const TextStyle(fontSize: 16, height: 1))
                            : Bounce(
                                play: liked,
                                child: const Icon(LucideIcons.thumbsUp)),
                        (mine != null && mine != 'like')
                            ? '${mine[0].toUpperCase()}${mine.substring(1)}'
                            : 'Like',
                        onLike,
                        color: liked ? c.brandPrimary : null,
                        onLongPress: () async {
                          final r =
                              await showReactionPicker(bctx, current: mine);
                          if (r != null) onReact?.call(r);
                        },
                      ))),
              slot(actionBtn(context, const Icon(LucideIcons.messageSquare),
                  'Comment', onComment)),
              slot(actionBtn(context, const Icon(LucideIcons.share2), 'Share',
                  () => share(context))),
            ]),
          ),
        ],
      );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(Rd.card),
        border: Border.all(color: c.borderSubtle),
      ),
      child: content,
    );
  }
}
