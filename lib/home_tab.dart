import 'package:flutter/material.dart';
import 'common.dart';
import 'blocked.dart';
import 'listings.dart';
import 'discover.dart';

IconData categoryIcon(String name) {
  final n = name.toLowerCase();
  if (n.contains('phone')) return Icons.phone_android;
  if (n.contains('fashion') || n.contains('cloth')) return Icons.checkroom;
  if (n.contains('shoe')) return Icons.directions_walk;
  if (n.contains('computer') || n.contains('laptop')) return Icons.laptop;
  if (n.contains('electronic')) return Icons.devices;
  if (n.contains('furniture') || n.contains('appliance')) {
    return Icons.chair_outlined;
  }
  if (n.contains('restaurant') || n.contains('food')) return Icons.restaurant;
  if (n.contains('wholesale') || n.contains('bulk')) {
    return Icons.inventory_2_outlined;
  }
  if (n.contains('beauty')) return Icons.face_retouching_natural;
  if (n.contains('home') || n.contains('garden')) return Icons.home_outlined;
  return Icons.category_outlined;
}

class HomeTab extends StatefulWidget {
  const HomeTab({super.key});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  static const pageSize = 12;
  final searchCtrl = TextEditingController();
  final scrollCtrl = ScrollController();

  List<Map<String, dynamic>> categories = [];
  List<Map<String, dynamic>> listings = [];
  Set<String> blocked = {};
  String? selectedTop;
  String? selectedSub;
  String sortCol = 'published_at';
  bool sortAsc = false;
  int page = 0;
  bool hasMore = true;
  bool loading = true;
  bool loadingMore = false;
  String? error;

  @override
  void initState() {
    super.initState();
    scrollCtrl.addListener(() {
      if (scrollCtrl.hasClients &&
          scrollCtrl.position.pixels >
              scrollCtrl.position.maxScrollExtent - 300) {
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
    } catch (e) {
      error = 'Categories error: $e';
    }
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
          .select('$listingCols, seller_id, locations(name)')
          .eq('status', 'active');
      final catId = selectedSub ?? selectedTop;
      if (catId != null) {
        q = q.inFilter('category_id', descendantsOf(catId).toList());
      }
      final text = searchCtrl.text.trim();
      if (text.isNotEmpty) {
        q = q.ilike('title', '%$text%');
      }
      final from = page * pageSize;
      final rows = await q
          .order(sortCol, ascending: sortAsc)
          .range(from, from + pageSize - 1);
      final raw = List<Map<String, dynamic>>.from(rows);
      final list =
          raw.where((l) => !blocked.contains(l['seller_id'])).toList();
      if (mounted) {
        setState(() {
          if (reset) {
            listings = list;
          } else {
            listings.addAll(list);
          }
          hasMore = raw.length == pageSize;
          page++;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load listings: $e');
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
          loadingMore = false;
        });
      }
    }
  }

  void openDiscover() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(),
          body: const DiscoverTab(),
        ),
      ),
    );
  }

  void sortSelected(String v) {
    if (v == 'new') {
      sortCol = 'published_at';
      sortAsc = false;
    } else if (v == 'low') {
      sortCol = 'price';
      sortAsc = true;
    } else {
      sortCol = 'price';
      sortAsc = false;
    }
    load();
  }

  Widget header(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
      child: Row(
        children: [
          Icon(Icons.shopping_bag, size: 40, color: cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('MarketPlace',
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: cs.primary)),
                const Text('Buy \u2022 Sell \u2022 Connect',
                    style: TextStyle(fontSize: 13)),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.explore_outlined, size: 28),
            tooltip: 'Discover',
            onPressed: openDiscover,
          ),
        ],
      ),
    );
  }

  Widget searchRow(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: searchCtrl,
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
          ),
          const SizedBox(width: 10),
          PopupMenuButton<String>(
            tooltip: 'Sort',
            onSelected: sortSelected,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'new', child: Text('Newest')),
              PopupMenuItem(value: 'low', child: Text('Price: low to high')),
              PopupMenuItem(value: 'high', child: Text('Price: high to low')),
            ],
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: cs.primary,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(Icons.tune, color: cs.onPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget tile(ColorScheme cs, String label, IconData icon, bool selected,
      VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          width: 84,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: selected
                ? cs.primary
                : cs.primaryContainer.withOpacity(0.55),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 28, color: selected ? cs.onPrimary : cs.primary),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? cs.onPrimary : cs.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget categoryRow(ColorScheme cs, List<Map<String, dynamic>> topCats) {
    return SizedBox(
      height: 96,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          tile(cs, 'All', Icons.apps, selectedTop == null, () {
            selectedTop = null;
            selectedSub = null;
            load();
          }),
          for (final c in topCats)
            tile(cs, c['name'] as String, categoryIcon(c['name'] as String),
                selectedTop == c['id'], () {
              selectedTop = c['id'] as String;
              selectedSub = null;
              load();
            }),
        ],
      ),
    );
  }

  Widget subRow(List<Map<String, dynamic>> subCats) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        children: [
          for (final c in subCats)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                label: Text(c['name'] as String),
                selected: selectedSub == c['id'],
                onSelected: (on) {
                  selectedSub = on ? c['id'] as String : null;
                  load();
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget banner(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: cs.primaryContainer,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Shop Smarter,\nLive Better',
                      style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                          color: cs.onPrimaryContainer)),
                  const SizedBox(height: 6),
                  Text('Find great deals near you!',
                      style: TextStyle(color: cs.onPrimaryContainer)),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: openDiscover,
                    icon: const Icon(Icons.arrow_forward, size: 18),
                    label: const Text('Browse Now'),
                  ),
                ],
              ),
            ),
            Icon(Icons.shopping_cart_outlined,
                size: 80, color: cs.primary.withOpacity(0.6)),
          ],
        ),
      ),
    );
  }

  Widget dealsTitle() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Icon(Icons.local_fire_department, color: Colors.deepOrange),
          SizedBox(width: 6),
          Text('Latest Deals',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget notice(String t) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: Center(child: Text(t, textAlign: TextAlign.center)),
      ),
    );
  }

  Widget bodySliver() {
    if (loading) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(48),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (error != null) return notice(error!);
    if (listings.isEmpty) {
      return notice('No listings found.\nPull down to refresh.');
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 0.72,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, i) => ListingCard(listing: listings[i]),
          childCount: listings.length,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final topCats = categories.where((c) => c['parent_id'] == null).toList();
    final subCats = selectedTop == null
        ? <Map<String, dynamic>>[]
        : categories.where((c) => c['parent_id'] == selectedTop).toList();

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () => load(),
        child: CustomScrollView(
          controller: scrollCtrl,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: header(cs)),
            SliverToBoxAdapter(child: searchRow(cs)),
            SliverToBoxAdapter(child: categoryRow(cs, topCats)),
            if (subCats.isNotEmpty) SliverToBoxAdapter(child: subRow(subCats)),
            SliverToBoxAdapter(child: banner(cs)),
            SliverToBoxAdapter(child: dealsTitle()),
            bodySliver(),
            if (loadingMore)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Center(
                    child: SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
