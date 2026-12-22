import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'common.dart';
import 'blocked.dart';
import 'listings.dart';
import 'favourites.dart';

IconData categoryIcon(String name) {
  final n = name.toLowerCase();
  if (n.contains('phone')) return LucideIcons.smartphone;
  if (n.contains('fashion') || n.contains('cloth')) return Icons.checkroom;
  if (n.contains('shoe')) return Icons.directions_walk;
  if (n.contains('computer') || n.contains('laptop')) return Icons.laptop;
  if (n.contains('electronic')) return Icons.devices;
  if (n.contains('furniture') || n.contains('appliance')) {
    return Icons.chair_outlined;
  }
  if (n.contains('restaurant') || n.contains('food')) return LucideIcons.utensils;
  if (n.contains('wholesale') || n.contains('bulk')) {
    return LucideIcons.package;
  }
  if (n.contains('beauty')) return Icons.face_retouching_natural;
  if (n.contains('home') || n.contains('garden')) return LucideIcons.house;
  return LucideIcons.tags;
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

  List<Map<String, dynamic>> areas = [];
  List<Map<String, dynamic>> listings = [];
  Set<String> blocked = {};
  String? areaId;
  String? condition; // 'new' or 'used'
  bool negotiableOnly = false;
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
      final rows = await supabase
          .from('locations')
          .select('id, name')
          .eq('is_active', true)
          .order('name');
      areas = List<Map<String, dynamic>>.from(rows);
    } catch (_) {}
    await load();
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
      if (areaId != null) q = q.eq('location_id', areaId!);
      if (condition != null) q = q.eq('condition', condition!);
      if (negotiableOnly) q = q.eq('is_negotiable', true);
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
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text('Market',
                style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: cs.primary)),
          ),
          IconButton(
            icon: const Icon(LucideIcons.heart, size: 24),
            tooltip: 'Favourites',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FavouritesScreen()),
            ),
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
                prefixIcon: const Icon(LucideIcons.search),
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
              child: Icon(LucideIcons.slidersHorizontal, color: cs.onPrimary),
            ),
          ),
        ],
      ),
    );
  }

  bool get filtersOn => areaId != null || condition != null || negotiableOnly;

  String get areaLabel {
    if (areaId == null) return 'All areas';
    for (final a in areas) {
      if (a['id'] == areaId) return a['name'] as String;
    }
    return 'Area';
  }

  Future<void> pickArea() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (_, sc) => ListView(
          controller: sc,
          children: [
            ListTile(
              leading: const Icon(LucideIcons.globe),
              title: const Text('All areas'),
              trailing: areaId == null ? const Icon(LucideIcons.check) : null,
              onTap: () => Navigator.pop(ctx, ''),
            ),
            for (final a in areas)
              ListTile(
                leading: const Icon(LucideIcons.mapPin),
                title: Text(a['name'] as String),
                trailing: areaId == a['id'] ? const Icon(LucideIcons.check) : null,
                onTap: () => Navigator.pop(ctx, a['id'] as String),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    areaId = picked.isEmpty ? null : picked;
    load();
  }

  Widget filterRow(ColorScheme cs) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ActionChip(
              avatar: Icon(LucideIcons.mapPin,
                  size: 18, color: areaId == null ? null : cs.onPrimary),
              label: Text(areaLabel),
              backgroundColor: areaId == null ? null : cs.primary,
              labelStyle:
                  TextStyle(color: areaId == null ? null : cs.onPrimary),
              onPressed: pickArea,
            ),
          ),
          for (final k in const ['new', 'used'])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(k == 'new' ? 'New' : 'Used'),
                selected: condition == k,
                onSelected: (on) {
                  condition = on ? k : null;
                  load();
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              label: const Text('Negotiable'),
              selected: negotiableOnly,
              onSelected: (on) {
                negotiableOnly = on;
                load();
              },
            ),
          ),
          if (filtersOn)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ActionChip(
                avatar: const Icon(LucideIcons.x, size: 16),
                label: const Text('Clear'),
                onPressed: () {
                  areaId = null;
                  condition = null;
                  negotiableOnly = false;
                  load();
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget dealsTitle() {
    return const Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Text('Latest listings',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () => load(),
        child: CustomScrollView(
          controller: scrollCtrl,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: header(cs)),
            SliverToBoxAdapter(child: searchRow(cs)),
            SliverToBoxAdapter(child: filterRow(cs)),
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
