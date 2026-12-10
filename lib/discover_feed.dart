import 'package:flutter/material.dart';
import 'common.dart';
import 'blocked.dart';
import 'feed_post.dart';
import 'home_tab.dart' show categoryIcon;

class DiscoverFeed extends StatefulWidget {
  const DiscoverFeed({super.key});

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

  Widget header(ColorScheme cs) {
    final av = myAvatar ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
      child: Row(children: [
        Icon(Icons.shopping_bag_outlined, size: 36, color: cs.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text('MarketPlace',
              style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: cs.primary)),
        ),
        IconButton(
          icon: const Icon(Icons.search, size: 30),
          onPressed: () => setState(() => showSearch = !showSearch),
        ),
        CircleAvatar(
          radius: 18,
          backgroundColor: cs.primaryContainer,
          backgroundImage: av.isEmpty
              ? null
              : NetworkImage(supabase.storage.from('avatars').getPublicUrl(av)),
          child: av.isEmpty ? Icon(Icons.person, color: cs.primary) : null,
        ),
      ]),
    );
  }

  Widget searchBox(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: TextField(
        controller: searchCtrl,
        autofocus: true,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => load(),
        decoration: InputDecoration(
          hintText: 'Search for products...',
          prefixIcon: const Icon(Icons.search),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(28),
            borderSide: BorderSide(color: cs.outlineVariant),
          ),
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }

  Widget chip(ColorScheme cs, IconData icon, String label, bool on,
      VoidCallback f) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: f,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: on ? cs.primary : cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: on ? cs.primary : cs.outlineVariant),
          ),
          child: Row(children: [
            Icon(icon, size: 20, color: on ? cs.onPrimary : null),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: on ? cs.onPrimary : null)),
          ]),
        ),
      ),
    );
  }

  Widget chips(ColorScheme cs) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          chip(cs, Icons.explore, 'Discover', catId == null, () {
            searchCtrl.clear();
            setCat(null, 'Categories');
          }),
          chip(cs, Icons.auto_awesome_outlined, 'For You', false,
              () => say('Coming soon.')),
          chip(cs, Icons.people_outline, 'Following', false,
              () => say('Coming soon.')),
          chip(cs, Icons.grid_view, catName, catId != null, pickCategory),
        ],
      ),
    );
  }

  Widget banner(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cs.primaryContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(children: [
          const Icon(Icons.verified, color: Colors.blue, size: 46),
          const SizedBox(width: 10),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Get Verified as a Seller',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                Text(
                    "Upload your NRC, selfie and other details to prove you're real. Only K10!",
                    style: TextStyle(fontSize: 12.5)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () => say('Verification is coming soon.'),
            child: const Text('Get Verified'),
          ),
        ]),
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
        (context, i) => FeedPost(
          key: ValueKey(shown[i]['id']),
          post: shown[i],
          onHide: () => setState(() => hidden.add(shown[i]['id'] as String)),
        ),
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
            SliverToBoxAdapter(child: chips(cs)),
            SliverToBoxAdapter(child: banner(cs)),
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
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
    );
  }
}
