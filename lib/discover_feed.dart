import 'dart:math' show min;
import 'package:flutter/material.dart';
import 'feed_rank.dart';
import 'design.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'common.dart';
import 'blocked.dart';
import 'feed_post.dart';
import 'sell.dart';
import 'requests.dart';
import 'comments.dart';
import 'launch_banner.dart';
import 'social.dart';
import 'notifications.dart';
import 'profile.dart';
import 'home_tab.dart' show categoryIcon;

class DiscoverFeed extends StatefulWidget {
  final VoidCallback? onOpenMarket;
  final VoidCallback? onOpenChats;
  final VoidCallback? onOpenAccount;
  final int unread;
  const DiscoverFeed({
    super.key,
    this.onOpenMarket,
    this.onOpenChats,
    this.onOpenAccount,
    this.unread = 0,
  });

  @override
  State<DiscoverFeed> createState() => _DiscoverFeedState();
}

class _DiscoverFeedState extends State<DiscoverFeed> {
  static const pageSize = 8;
  final searchCtrl = TextEditingController();
  final scrollCtrl = ScrollController();
  List<Map<String, dynamic>> categories = [];
  List<Map<String, dynamic>> posts = [];
  Set<String> blocked = {};
  final Set<String> hidden = {};
  Map<String, Map<String, dynamic>> counts = {};
  final Set<String> seen = {};
  String? catId;
  String catName = 'Categories';
  String? myAvatar;
  bool showSearch = false;
  int page = 0;
  bool hasMore = true, loading = true, loadingMore = false;
  String? error;

  @override
  void initState() {
    super.initState();
    scrollCtrl.addListener(() {
      if (scrollCtrl.hasClients &&
          scrollCtrl.position.pixels >
              scrollCtrl.position.maxScrollExtent - 400) {
        load(reset: false);
      }
    });
    init();
  }

  @override
  void dispose() {
    searchCtrl.dispose();
    scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> init() async {
    try {
      final cats = await supabase
          .from('categories')
          .select('id, name, parent_id')
          .eq('is_active', true)
          .order('display_order');
      categories = List<Map<String, dynamic>>.from(cats);
    } catch (_) {}
    try {
      final me = await supabase
          .from('profiles')
          .select('avatar_path')
          .eq('id', supabase.auth.currentUser!.id)
          .maybeSingle();
      myAvatar = me?['avatar_path'] as String?;
    } catch (_) {}
    await load();
  }

  Set<String> descendantsOf(String id) {
    final result = <String>{id};
    var added = true;
    while (added) {
      added = false;
      for (final c in categories) {
        final pid = c['parent_id'] as String?;
        final cid = c['id'] as String;
        if (pid != null && result.contains(pid) && !result.contains(cid)) {
          result.add(cid);
          added = true;
        }
      }
    }
    return result;
  }

  // ---------- "For you" ranking ----------
  // With no search and no category, the newest posts are ranked for this
  // person. With a search or category the feed stays newest-first.
  static const window = 60;
  bool get rankedMode => searchCtrl.text.trim().isEmpty && catId == null;
  List<Map<String, dynamic>> ranked = [];
  int rankedCursor = 0;
  int chronoPage = 0;
  bool windowFull = false;
  bool tasteLoaded = false;
  Map<String, double> catInterest = {};
  Map<String, double> sellerAffinity = {};
  Set<String> engagedIds = {};
  String? myLocationId;

  Future<dynamic> fetchPosts(int from, int to, String text) {
    Future<dynamic> run(bool v) {
      var q = supabase
          .from('listings')
          .select('$listingCols, seller_id, description, published_at, '
              'category_id, location_id, locations(name), '
              'profiles!listings_seller_id_fkey(full_name, avatar_path, business_name${v ? ', is_verified' : ''})')
          .eq('status', 'active');
      if (catId != null) {
        q = q.inFilter('category_id', descendantsOf(catId!).toList());
      }
      if (text.isNotEmpty) q = q.ilike('title', '%$text%');
      return q.order('published_at', ascending: false).range(from, to);
    }

    return run(true).catchError((_) => run(false));
  }

  // What this person engages with: their own likes and comments.
  Future<void> loadTaste() async {
    tasteLoaded = true;
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final me = await supabase
          .from('profiles')
          .select('location_id')
          .eq('id', uid)
          .maybeSingle();
      myLocationId = me?['location_id'] as String?;
    } catch (_) {}
    try {
      final likes = List<Map<String, dynamic>>.from(await supabase
          .from('listing_likes')
          .select('listing_id')
          .eq('user_id', uid)
          .limit(100));
      final coms = List<Map<String, dynamic>>.from(await supabase
          .from('listing_comments')
          .select('listing_id')
          .eq('user_id', uid)
          .limit(100));
      final weight = <String, double>{};
      for (final r in likes) {
        weight['${r['listing_id']}'] = (weight['${r['listing_id']}'] ?? 0) + 1;
      }
      for (final r in coms) {
        weight['${r['listing_id']}'] = (weight['${r['listing_id']}'] ?? 0) + 2;
      }
      engagedIds = weight.keys.toSet();
      if (engagedIds.isEmpty) return;
      final rows = List<Map<String, dynamic>>.from(await supabase
          .from('listings')
          .select('id, category_id, seller_id')
          .inFilter('id', engagedIds.toList()));
      final cat = <String, double>{};
      final sel = <String, double>{};
      for (final r in rows) {
        final w = weight['${r['id']}'] ?? 1;
        final c = r['category_id'] as String?;
        final sid = r['seller_id'] as String?;
        if (c != null) cat[c] = (cat[c] ?? 0) + w;
        if (sid != null) sel[sid] = (sel[sid] ?? 0) + w;
      }
      Map<String, double> norm(Map<String, double> m) {
        if (m.isEmpty) return m;
        final top = m.values.reduce((a, b) => a > b ? a : b);
        return {for (final e in m.entries) e.key: e.value / top};
      }

      catInterest = norm(cat);
      sellerAffinity = norm(sel);
    } catch (_) {}
  }

  Future<void> loadRankedWindow() async {
    final rows = await fetchPosts(0, window - 1, '');
    final raw = List<Map<String, dynamic>>.from(rows);
    windowFull = raw.length == window;
    final list = raw
        .where((l) =>
            !blocked.contains(l['seller_id']) && !hidden.contains(l['id']))
        .toList();
    await loadCounts(list);
    if (!tasteLoaded) await loadTaste();
    final now = DateTime.now();
    final items = <RankedPost>[];
    for (final l in list) {
      final id = l['id'] as String;
      final c = counts[id];
      final prof = l['profiles'] as Map<String, dynamic>?;
      items.add(RankedPost(
        id: id,
        categoryId: l['category_id'] as String?,
        locationId: l['location_id'] as String?,
        sellerId: l['seller_id'] as String?,
        publishedAt: DateTime.tryParse('${l['published_at']}') ?? now,
        likes: ((c?['likes'] ?? 0) as num).toInt(),
        comments: ((c?['comments'] ?? 0) as num).toInt(),
        shares: ((c?['shares'] ?? 0) as num).toInt(),
        sellerVerified: prof?['is_verified'] == true,
        engagedByMe: engagedIds.contains(id),
      ));
    }
    final order = FeedRanker.rank(
      posts: items,
      categoryInterest: catInterest,
      sellerAffinity: sellerAffinity,
      userLocationId: myLocationId,
      now: now,
    );
    final byId = {for (final l in list) l['id'] as String: l};
    ranked = [for (final id in order) byId[id]!];
    final first = ranked.take(pageSize).toList();
    if (mounted) {
      setState(() {
        posts = first;
        rankedCursor = first.length;
        hasMore = rankedCursor < ranked.length || windowFull;
      });
    }
  }

  Future<void> load({bool reset = true}) async {
    if (reset) {
      page = 0;
      chronoPage = 0;
      rankedCursor = 0;
      ranked = [];
      hasMore = true;
      setState(() {
        loading = true;
        error = null;
      });
      blocked = await loadBlockedIds();
    } else {
      if (loadingMore || !hasMore || loading) return;
      if (rankedMode && rankedCursor < ranked.length) {
        final end = min(rankedCursor + pageSize, ranked.length);
        setState(() {
          posts.addAll(ranked.sublist(rankedCursor, end));
          rankedCursor = end;
          hasMore = rankedCursor < ranked.length || windowFull;
        });
        return;
      }
      setState(() => loadingMore = true);
    }
    try {
      if (reset && rankedMode) {
        await loadRankedWindow();
        return;
      }
      final text = searchCtrl.text.trim();
      final from = rankedMode ? window + chronoPage * pageSize : page * pageSize;
      final rows = await fetchPosts(from, from + pageSize - 1, text);
      final raw = List<Map<String, dynamic>>.from(rows);
      final list =
          raw.where((l) => !blocked.contains(l['seller_id'])).toList();
      if (mounted) {
        setState(() {
          if (reset) {
            posts = list;
          } else {
            posts.addAll(list);
          }
          hasMore = raw.length == pageSize;
          if (rankedMode) {
            chronoPage++;
          } else {
            page++;
          }
        });
        loadCounts(list);
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load posts: $e');
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
          loadingMore = false;
        });
      }
    }
  }

  Future<void> loadCounts(List<Map<String, dynamic>> list) async {
    if (list.isEmpty) return;
    final ids = list.map((e) => e['id']).toList();
    dynamic rows;
    try {
      rows = await supabase.rpc('feed_counts_v2', params: {'p_ids': ids});
    } catch (_) {
      // Older database without the v2 function: fall back to plain counts.
      try {
        rows = await supabase.rpc('feed_counts', params: {'p_ids': ids});
      } catch (_) {
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      for (final r in (rows as List)) {
        counts['${r['listing_id']}'] = Map<String, dynamic>.from(r as Map);
      }
    });
  }

  Future<void> recordView(String id) async {
    try {
      await supabase.rpc('record_view', params: {'p_listing': id});
    } catch (_) {}
  }

  Map<String, dynamic>? seeing(String id) {
    if (seen.add(id)) recordView(id);
    return counts[id];
  }

  // Tapping Like: remove my reaction if I have one, otherwise Like.
  Future<void> toggleLike(String id) {
    final c = counts[id];
    final mine =
        c?['my_reaction'] as String? ?? (c?['liked'] == true ? 'like' : null);
    return react(id, mine ?? 'like');
  }

  // Sets a reaction. Choosing the one I already have removes it.
  Future<void> react(String id, String reaction) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    final c = counts[id] ??
        {'likes': 0, 'comments': 0, 'views': 0, 'shares': 0, 'liked': false};
    final prev =
        c['my_reaction'] as String? ?? (c['liked'] == true ? 'like' : null);
    final removing = prev == reaction;
    setState(() => counts[id] = applyReaction(c, reaction));
    try {
      if (removing) {
        await supabase
            .from('listing_likes')
            .delete()
            .eq('listing_id', id)
            .eq('user_id', uid);
      } else if (prev == null) {
        await supabase.from('listing_likes').insert(
            {'listing_id': id, 'user_id': uid, 'reaction': reaction});
      } else {
        await supabase
            .from('listing_likes')
            .update({'reaction': reaction})
            .eq('listing_id', id)
            .eq('user_id', uid);
      }
    } catch (_) {
      if (mounted) setState(() => counts[id] = c);
      say('Could not update reaction.');
    }
  }

  Future<void> recordShare(String id) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    final c = counts[id] ??
        {'likes': 0, 'comments': 0, 'views': 0, 'shares': 0, 'liked': false};
    setState(() => counts[id] = {
          ...c,
          'shares': ((c['shares'] ?? 0) as num).toInt() + 1,
        });
    try {
      await supabase
          .from('listing_shares')
          .insert({'listing_id': id, 'user_id': uid});
      // Re-read the real count only after the share is saved, so the number
      // never jumps back.
      await loadCounts([
        {'id': id}
      ]);
    } catch (_) {}
  }

  void openComments(Map<String, dynamic> p) {
    final id = p['id'] as String;
    showCommentsSheet(
      context,
      listingId: id,
      sellerId: p['seller_id'] as String?,
      shareText: shareTextFor(p),
      onShare: () => recordShare(id),
      stats: counts[id],
      onReact: (r) => react(id, r),
    ).then((_) => loadCounts(posts));
  }

  Future<void> openComposer({bool photos = false}) async {
    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => SellScreen(startWithPhotos: photos)),
    );
    if (posted == true && mounted) load();
  }

  void say(String t) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(t)));

  void setCat(String? id, String name) {
    catId = id;
    catName = name;
    load();
  }

  void pickCategory() {
    final tops = categories.where((c) => c['parent_id'] == null).toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          ListTile(
              leading: const Icon(LucideIcons.layoutGrid),
              title: const Text('All categories'),
              onTap: () {
                Navigator.pop(ctx);
                setCat(null, 'Categories');
              }),
          for (final c in tops)
            ListTile(
                leading: Icon(categoryIcon(c['name'] as String)),
                title: Text(c['name'] as String),
                onTap: () {
                  Navigator.pop(ctx);
                  setCat(c['id'] as String, c['name'] as String);
                }),
        ]),
      ),
    );
  }

  // ---------- Header: logo + name on the left, compact icon buttons ----------
  Widget roundBtn(ColorScheme cs, IconData icon, VoidCallback f,
      {int badge = 0, String? tip}) {
    final c = context.sv;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Tooltip(
        message: tip ?? '',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: f,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Badge(
                isLabelVisible: badge > 0,
                label: Text(badge > 9 ? '9+' : '$badge'),
                child: Icon(icon, size: 22, color: c.textPrimary),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget header(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 4),
      child: Row(children: [
        Image.asset(
          'savanna-icon-foreground.png',
          height: 34,
          width: 34,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) =>
              Icon(LucideIcons.shoppingBag, size: 30, color: cs.primary),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text('Savanna',
              style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: cs.primary)),
        ),
        roundBtn(cs, LucideIcons.search,
            () => setState(() => showSearch = !showSearch),
            tip: 'Search'),
        ValueListenableBuilder<int>(
          valueListenable: notifUnread,
          builder: (_, n, __) => roundBtn(
              cs,
              LucideIcons.bell,
              () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const NotificationsScreen())),
              badge: n,
              tip: 'Notifications'),
        ),
        roundBtn(cs, LucideIcons.messageCircle,
            () => widget.onOpenChats?.call(),
            badge: widget.unread,
            tip: 'Messages'),
      ]),
    );
  }

  // ---------- Composer ----------
  Widget composer(ColorScheme cs) {
    final c = context.sv;
    final av = myAvatar ?? '';
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        borderRadius: BorderRadius.circular(Rd.card),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Row(children: [
        GestureDetector(
          onTap: () => openProfile(context, supabase.auth.currentUser?.id),
          child: CircleAvatar(
            radius: 19,
            backgroundColor: cs.primaryContainer,
            backgroundImage: av.isEmpty
                ? null
                : NetworkImage(supabase.storage.from('avatars').getPublicUrl(av)),
            child: av.isEmpty
                ? Icon(LucideIcons.userRound, size: 20, color: cs.primary)
                : null,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => openComposer(),
            child: Container(
              height: 44,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: c.surfaceSubtle,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Text('What\'s on your mind?',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5, color: c.textMuted)),
            ),
          ),
        ),
        const SizedBox(width: 4),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => openComposer(photos: true),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LucideIcons.image, color: c.brandAccent, size: 22),
                  const SizedBox(height: 2),
                  Text('Photo',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: c.textSecondary)),
                ]),
          ),
        ),
      ]),
    );
  }

  Widget searchBox(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
      child: TextField(
        controller: searchCtrl,
        autofocus: true,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => load(),
        decoration: InputDecoration(
          hintText: 'Search for products...',
          prefixIcon: const Icon(LucideIcons.search, size: 20),
        ),
      ),
    );
  }

  // Thin band between sections (like Facebook's grey separators)
  Widget band(ColorScheme cs) =>
      Container(height: 6, color: Colors.transparent);

  // ---------- Future: Stories ----------
  // Stories need their own table, so nothing is shown yet. When that exists,
  // return the horizontal stories list here as slivers.
  List<Widget> storySlivers(ColorScheme cs) => const [];

  // ---------- Future: ordinary social posts ----------
  // The feed only holds marketplace listings today. When a posts table is
  // added, branch on the row type here and return a social post card.
  Widget buildPost(Map<String, dynamic> p) => FeedPost(
        key: ValueKey(p['id']),
        post: p,
        stats: seeing(p['id'] as String),
        onLike: () => toggleLike(p['id'] as String),
        onReact: (r) => react(p['id'] as String, r),
        onComment: () => openComments(p),
        onShare: () => recordShare(p['id'] as String),
        onHide: () => setState(() => hidden.add(p['id'] as String)),
      );

  Widget chip(ColorScheme cs, IconData icon, String label, bool on,
      VoidCallback f) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: SvChip(label: label, icon: icon, selected: on, onTap: f),
    );
  }

  Widget chips(ColorScheme cs) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        children: [
          chip(cs, LucideIcons.layoutList, 'All', catId == null, () {
            searchCtrl.clear();
            setCat(null, 'Categories');
          }),
          chip(cs, LucideIcons.layoutGrid, catName, catId != null, pickCategory),
        ],
      ),
    );
  }

  Widget notice(String t) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: Center(child: Text(t, textAlign: TextAlign.center)),
        ),
      );

  Widget feed() {
    if (loading) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (error != null) return notice(error!);
    final shown =
        posts.where((p) => !hidden.contains(p['id'] as String)).toList();
    if (shown.isEmpty) return notice('No posts found.\nPull down to refresh.');
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, i) => buildPost(shown[i]),
        childCount: shown.length,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => load(),
        child: CustomScrollView(
          controller: scrollCtrl,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: header(cs)),
            if (showSearch) SliverToBoxAdapter(child: searchBox(cs)),
            const SliverToBoxAdapter(child: LaunchBanner()),
            SliverToBoxAdapter(child: composer(cs)),
            SliverToBoxAdapter(child: band(cs)),
            const SliverToBoxAdapter(child: WantedStrip()),
            ...storySlivers(cs),
            SliverToBoxAdapter(child: chips(cs)),
            SliverToBoxAdapter(child: band(cs)),
            feed(),
            if (loadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(
                      child: SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 60)),
          ],
        ),
      ),
    );
  }
}
