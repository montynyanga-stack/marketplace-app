import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'chat_view.dart';
import 'common.dart';
import 'edit_profile.dart';
import 'feed_actions.dart';
import 'feed_post.dart';
import 'listing_detail.dart';
import 'reviews.dart';
import 'verification.dart';

/// Opens a person's profile. Call this from any round photo.
void openProfile(BuildContext context, String? userId) {
  if (userId == null || userId.isEmpty) return;
  Navigator.push(context,
      MaterialPageRoute(builder: (_) => ProfileScreen(userId: userId)));
}

/// Facebook-style profile: banner, round photo, details and all the
/// person's posts (their listings).
class ProfileScreen extends StatefulWidget {
  final String userId;
  const ProfileScreen({super.key, required this.userId});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with FeedStats<ProfileScreen> {
  static const pageSize = 10;
  Map<String, dynamic>? prof;
  String? area;
  List<Map<String, dynamic>> posts = [];
  int total = 0;
  int page = 0;
  bool loading = true, loadingMore = false, hasMore = true, hidden404 = false;
  String? error;
  String tab = 'all';

  @override
  List<Map<String, dynamic>> get feedPosts => posts;

  bool get isMe => widget.userId == supabase.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final row = await supabase
          .from('profiles')
          .select('*')
          .eq('id', widget.userId)
          .maybeSingle();
      if (row == null) {
        if (mounted) setState(() => hidden404 = true);
        return;
      }
      String? loc;
      try {
        final lid = row['location_id'];
        if (lid != null) {
          final l = await supabase
              .from('locations')
              .select('name')
              .eq('id', lid)
              .maybeSingle();
          loc = l?['name'] as String?;
        }
      } catch (_) {}
      var n = 0;
      try {
        final ids = await supabase
            .from('listings')
            .select('id')
            .eq('seller_id', widget.userId)
            .eq('status', 'active');
        n = (ids as List).length;
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        prof = Map<String, dynamic>.from(row);
        area = loc;
        total = n;
        posts = [];
        page = 0;
        hasMore = true;
      });
      await loadPosts();
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load this profile.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> loadPosts() async {
    if (loadingMore || !hasMore) return;
    setState(() => loadingMore = true);
    try {
      final from = page * pageSize;
      final rows = await supabase
          .from('listings')
          .select('$listingCols, seller_id, description, published_at, '
              'locations(name), '
              'profiles!listings_seller_id_fkey(full_name, avatar_path, business_name)')
          .eq('seller_id', widget.userId)
          .eq('status', 'active')
          .order('published_at', ascending: false)
          .range(from, from + pageSize - 1);
      final list = List<Map<String, dynamic>>.from(rows as List);
      if (!mounted) return;
      setState(() {
        posts.addAll(list);
        hasMore = list.length == pageSize;
        page++;
      });
      loadCounts(list);
    } catch (_) {
      if (mounted) say('Could not load posts.');
    } finally {
      if (mounted) setState(() => loadingMore = false);
    }
  }

  Future<void> message() async {
    if (posts.isEmpty) return;
    final p = posts.first;
    try {
      final id = await supabase
          .rpc('start_conversation', params: {'p_listing_id': p['id']});
      if (!mounted) return;
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ChatScreen(
                  conversationId: id as String,
                  title: '${p['title']}')));
    } catch (e) {
      final s = e.toString();
      if (s.contains('cannot message this seller')) {
        say("You can't message this seller.");
      } else if (s.contains('cannot message yourself')) {
        say('This is you.');
      } else {
        say('Could not start chat. Try again.');
      }
    }
  }

  String get name {
    final b = ((prof?['business_name'] as String?) ?? '').trim();
    final n = ((prof?['full_name'] as String?) ?? '').trim();
    return n.isNotEmpty ? n : (b.isNotEmpty ? b : 'User');
  }

  Widget header(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ap = (prof?['avatar_path'] as String?) ?? '';
    final biz = ((prof?['business_name'] as String?) ?? '').trim();
    final bio = ((prof?['bio'] as String?) ?? '').trim();
    final ratingCount = ((prof?['rating_count'] ?? 0) as num).toInt();
    final joined = (prof?['created_at'] as String?);
    final year = (joined != null && joined.length >= 4) ? joined.substring(0, 4) : null;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    Widget stat(String v, String l) => Column(children: [
          Text(v,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(l, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        ]);
    return Column(children: [
      SizedBox(
        height: 190,
        child: Stack(alignment: Alignment.topCenter, children: [
          Container(
            height: 130,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [cs.primary.withOpacity(0.9), cs.primaryContainer],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          Positioned(
            top: 74,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              child: CircleAvatar(
                radius: 52,
                backgroundColor: cs.primaryContainer,
                backgroundImage: ap.isEmpty
                    ? null
                    : NetworkImage(
                        supabase.storage.from('avatars').getPublicUrl(ap)),
                child: ap.isEmpty
                    ? Icon(LucideIcons.userRound, size: 54, color: cs.primary)
                    : null,
              ),
            ),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Column(children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: Text(name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 25, fontWeight: FontWeight.w800)),
            ),
            if (isVerified(prof)) ...[
              const SizedBox(width: 6),
              const Icon(LucideIcons.badgeCheck, size: 20, color: Color(0xFF1877F2)),
            ],
          ]),
          if (biz.isNotEmpty && biz != name)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(biz,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            stat('$total', total == 1 ? 'listing' : 'listings'),
            const SizedBox(width: 28),
            stat(ratingCount == 0 ? '-' : '${prof?['rating_avg']}',
                ratingCount == 0 ? 'no reviews' : '$ratingCount reviews'),
            if (year != null) ...[
              const SizedBox(width: 28),
              stat(year, 'joined'),
            ],
          ]),
          if (bio.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(bio,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15.5, height: 1.3)),
            ),
          if (area != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(LucideIcons.mapPin,
                    size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 4),
                Text(area!, style: TextStyle(color: cs.onSurfaceVariant)),
              ]),
            ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: isMe
                  ? FilledButton.icon(
                      onPressed: () async {
                        await Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const EditProfileScreen()));
                        load();
                      },
                      icon: const Icon(Icons.edit_outlined),
                      label: const Text('Edit profile'))
                  : FilledButton.icon(
                      onPressed: posts.isEmpty ? null : message,
                      icon: const Icon(LucideIcons.messageCircle),
                      label: const Text('Message')),
            ),
            if (ratingCount > 0 && posts.isNotEmpty) ...[
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => SellerReviewsScreen(
                              sellerId: widget.userId,
                              sellerName: name,
                              listingId: posts.first['id'] as String))),
                  icon: const Icon(Icons.star_outline),
                  label: const Text('Reviews'),
                ),
              ),
            ],
          ]),
          if (isMe && !isVerified(prof))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const VerifyScreen())),
                  icon: const Icon(LucideIcons.badgeCheck),
                  label: const Text('Get verified'),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      Row(children: [
        _tab('all', 'All'),
        _tab('photos', 'Photos'),
      ]),
      Divider(height: 1, color: cs.outlineVariant),
    ]);
  }

  Widget _tab(String key, String label) {
    final cs = Theme.of(context).colorScheme;
    final on = tab == key;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => tab = key),
        child: Container(
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(
                    color: on ? cs.primary : Colors.transparent, width: 3)),
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: on ? cs.primary : cs.onSurfaceVariant)),
        ),
      ),
    );
  }

  Widget postCard(Map<String, dynamic> p) => FeedPost(
        key: ValueKey(p['id']),
        post: p,
        stats: seeing(p['id'] as String),
        onLike: () => toggleLike(p['id'] as String),
        onReact: (r) => react(p['id'] as String, r),
        onComment: () => openComments(p),
        onShare: () => recordShare(p['id'] as String),
        onHide: () => setState(() => posts.remove(p)),
      );

  Widget photosGrid() {
    final shots = <Map<String, dynamic>>[];
    for (final p in posts) {
      final urls = photoUrls(p);
      if (urls.isNotEmpty) shots.add({'id': p['id'], 'url': urls.first});
    }
    if (shots.isEmpty) return const SizedBox.shrink();
    return GridView.count(
      crossAxisCount: 3,
      mainAxisSpacing: 2,
      crossAxisSpacing: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        for (final s in shots)
          GestureDetector(
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        ListingDetailScreen(listingId: s['id'] as String))),
            child: Photo(url: s['url'] as String),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(prof == null ? 'Profile' : name)),
      body: loading && prof == null
          ? const Center(child: CircularProgressIndicator())
          : hidden404
              ? const Center(child: Text('This profile is not available.'))
              : error != null
                  ? Center(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(error!),
                      TextButton(
                          onPressed: load, child: const Text('Try again')),
                    ]))
                  : RefreshIndicator(
                      onRefresh: load,
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 24),
                        children: [
                          header(context),
                          if (posts.isEmpty && !loadingMore)
                            Padding(
                              padding: const EdgeInsets.all(40),
                              child: Center(
                                  child: Text(
                                      isMe
                                          ? 'You have no posts yet.'
                                          : 'No posts yet.')),
                            )
                          else if (tab == 'all') ...[
                            const SizedBox(height: 6),
                            for (final p in posts) postCard(p),
                          ] else
                            photosGrid(),
                          if (loadingMore)
                            const Padding(
                                padding: EdgeInsets.all(20),
                                child: Center(
                                    child: CircularProgressIndicator()))
                          else if (hasMore && posts.isNotEmpty)
                            Center(
                              child: TextButton(
                                  onPressed: loadPosts,
                                  child: const Text('Show more posts')),
                            ),
                        ],
                      ),
                    ),
    );
  }
}
