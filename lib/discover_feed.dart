import 'package:flutter/material.dart';
import 'common.dart';
import 'blocked.dart';
import 'feed_post.dart';
import 'sell.dart';
import 'favourites.dart';
import 'my_listings.dart';
import 'comments.dart';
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

  Future<void> load({bool reset = true}) async {
    if (reset) {
      page = 0;
      hasMore = true;
      setState(() {
        loading = true;
        error = null;
      });
      blocked = await loadBlockedIds();
    } else {
      if (loadingMore || !hasMore || loading) return;
      setState(() => loadingMore = true);
    }
    try {
      var q = supabase
          .from('listings')
          .select('$listingCols, seller_id, description, published_at, '
              'locations(name), '
              'profiles!listings_seller_id_fkey(full_name, avatar_path, business_name)')
          .eq('status', 'active');
      if (catId != null) {
        q = q.inFilter('category_id', descendantsOf(catId!).toList());
      }
      final text = searchCtrl.text.trim();
      if (text.isNotEmpty) q = q.ilike('title', '%$text%');
      final from = page * pageSize;
      final rows = await q
          .order('published_at', ascending: false)
          .range(from, from + pageSize - 1);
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
          page++;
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
    try {
      final rows = await supabase.rpc('feed_counts',
          params: {'p_ids': list.map((e) => e['id']).toList()});
      if (!mounted) return;
      setState(() {
        for (final r in (rows as List)) {
          counts['${r['listing_id']}'] = Map<String, dynamic>.from(r as Map);
        }
      });
    } catch (_) {}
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

  Future<void> toggleLike(String id) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    final c = counts[id] ??
        {'likes': 0, 'comments': 0, 'views': 0, 'liked': false};
    final had = c['liked'] == true;
    setState(() => counts[id] = {
          ...c,
          'liked': !had,
          'likes': (c['likes'] as num).toInt() + (had ? -1 : 1),
        });
    try {
      if (had) {
        await supabase
            .from('listing_likes')
            .delete()
            .eq('listing_id', id)
            .eq('user_id', uid);
      } else {
        await supabase
            .from('listing_likes')
            .insert({'listing_id': id, 'user_id': uid});
      }
    } catch (_) {
      if (mounted) setState(() => counts[id] = c);
      say('Could not update like.');
    }
  }

  void openComments(String id) {
    Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => CommentsScreen(listingId: id)))
        .then((_) => loadCounts(posts));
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
              leading: const Icon(Icons.apps),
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
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Material(
        color: cs.primaryContainer.withOpacity(0.6),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: f,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Center(
              child: Badge(
                isLabelVisible: badge > 0,
                label: Text(badge > 99 ? '99+' : '$badge'),
                child: Icon(icon, size: 22, color: cs.onSurface),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget header(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 6),
      child: Row(children: [
        Image.asset(
          'savanna-icon-foreground.png',
          height: 34,
          width: 34,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) =>
              Icon(Icons.shopping_bag_outlined, size: 30, color: cs.primary),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text('Savanna',
              style: TextStyle(
                  fontSize: 25,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: cs.primary)),
        ),
        roundBtn(cs, Icons.add, () => openComposer()),
        roundBtn(cs, Icons.search,
            () => setState(() => showSearch = !showSearch)),
        roundBtn(cs, Icons.messenger_outline,
            () => widget.onOpenChats?.call(),
            badge: widget.unread),
      ]),
    );
  }

  // ---------- Top icon bar (every destination here is a real screen) ----------
  Widget topNavItem(ColorScheme cs, IconData icon, IconData selIcon,
      bool selected, VoidCallback f) {
    return Expanded(
      child: InkWell(
        onTap: f,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                  color: selected ? cs.primary : Colors.transparent,
                  width: 3),
            ),
          ),
          child: Icon(selected ? selIcon : icon,
              size: 25,
              color: selected ? cs.primary : cs.onSurfaceVariant),
        ),
      ),
    );
  }

  Widget topNav(ColorScheme cs) {
    return Material(
      color: cs.surface,
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          border: Border(
              bottom: BorderSide(color: cs.outlineVariant, width: 0.6)),
        ),
        child: Row(children: [
          topNavItem(cs, Icons.home_outlined, Icons.home, true, () {
            if (scrollCtrl.hasClients) {
              scrollCtrl.animateTo(0,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut);
            }
          }),
          topNavItem(cs, Icons.storefront_outlined, Icons.storefront, false,
              () => widget.onOpenMarket?.call()),
          topNavItem(cs, Icons.favorite_border, Icons.favorite, false,
              () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const FavouritesScreen()))),
          topNavItem(cs, Icons.sell_outlined, Icons.sell, false,
              () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const MyListingsScreen()))),
          topNavItem(cs, Icons.person_outline, Icons.person, false,
              () => widget.onOpenAccount?.call()),
        ]),
      ),
    );
  }

  // ---------- Composer ----------
  Widget composer(ColorScheme cs) {
    final av = myAvatar ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      child: Row(children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: cs.primaryContainer,
          backgroundImage: av.isEmpty
              ? null
              : NetworkImage(supabase.storage.from('avatars').getPublicUrl(av)),
          child: av.isEmpty ? Icon(Icons.person, color: cs.primary) : null,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => openComposer(),
            child: Container(
              height: 40,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withOpacity(0.45),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Text('What are you selling?',
                  style: TextStyle(fontSize: 15, color: cs.onSurfaceVariant)),
            ),
          ),
        ),
        const SizedBox(width: 6),
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => openComposer(photos: true),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.photo_library, color: Colors.green, size: 24),
              Text('Photo', style: TextStyle(fontSize: 11)),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget searchBox(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
      child: TextField(
        controller: searchCtrl,
        autofocus: true,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => load(),
        decoration: InputDecoration(
          hintText: 'Search for products...',
          prefixIcon: const Icon(Icons.search),
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: BorderSide(color: cs.outlineVariant),
          ),
        ),
      ),
    );
  }

  // Thin band between sections (like Facebook's grey separators)
  Widget band(ColorScheme cs) =>
      Container(height: 8, color: cs.outlineVariant.withOpacity(0.35));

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
        onComment: () => openComments(p['id'] as String),
        onHide: () => setState(() => hidden.add(p['id'] as String)),
      );

  Widget chip(ColorScheme cs, IconData icon, String label, bool on,
      VoidCallback f) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: f,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: on ? cs.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: on ? cs.primary : cs.outlineVariant),
          ),
          child: Row(children: [
            Icon(icon, size: 17, color: on ? cs.onPrimary : cs.onSurface),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: on ? cs.onPrimary : cs.onSurface)),
          ]),
        ),
      ),
    );
  }

  Widget chips(ColorScheme cs) {
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
        children: [
          chip(cs, Icons.dynamic_feed, 'All', catId == null, () {
            searchCtrl.clear();
            setCat(null, 'Categories');
          }),
          chip(cs, Icons.grid_view, catName, catId != null, pickCategory),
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
            SliverPersistentHeader(
                pinned: true, delegate: _PinnedBar(46, topNav(cs))),
            SliverToBoxAdapter(child: composer(cs)),
            SliverToBoxAdapter(child: band(cs)),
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

class _PinnedBar extends SliverPersistentHeaderDelegate {
  final double height;
  final Widget child;
  _PinnedBar(this.height, this.child);

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(
          BuildContext context, double shrinkOffset, bool overlapsContent) =>
      child;

  @override
  bool shouldRebuild(covariant _PinnedBar old) => true;
}
