import 'package:flutter/material.dart';
import 'common.dart';
import 'listings.dart';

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
      if (scrollCtrl.position.pixels >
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
    } else {
      if (loadingMore || !hasMore || loading) return;
      setState(() => loadingMore = true);
    }
    try {
      var q =
          supabase.from('listings').select(listingCols).eq('status', 'active');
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
      final list = List<Map<String, dynamic>>.from(rows);
      if (mounted) {
        setState(() {
          if (reset) {
            listings = list;
          } else {
            listings.addAll(list);
          }
          hasMore = list.length == pageSize;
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

  Widget chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
          label: Text(label), selected: selected, onSelected: (_) => onTap()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topCats = categories.where((c) => c['parent_id'] == null).toList();
    final subCats = selectedTop == null
        ? <Map<String, dynamic>>[]
        : categories.where((c) => c['parent_id'] == selectedTop).toList();

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: searchCtrl,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => load(),
                    decoration: InputDecoration(
                      hintText: 'Search listings',
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(28)),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.sort),
                  tooltip: 'Sort',
                  onSelected: (v) {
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
                  },
                                    itemBuilder: (_) => const [
                    PopupMenuItem(value: 'new', child: Text('Newest')),
                    PopupMenuItem(
                        value: 'low', child: Text('Price: low to high')),
                    PopupMenuItem(
                        value: 'high', child: Text('Price: high to low')),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                chip('All', selectedTop == null, () {
                  selectedTop = null;
                  selectedSub = null;
                  load();
                }),
                for (final c in topCats)
                  chip(c['name'] as String, selectedTop == c['id'], () {
                    selectedTop = c['id'] as String;
                    selectedSub = null;
                    load();
                  }),
              ],
            ),
          ),
          if (subCats.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final c in subCats)
                    chip(c['name'] as String, selectedSub == c['id'], () {
                      selectedSub =
                          selectedSub == c['id'] ? null : c['id'] as String;
                      load();
                    }),
                ],
              ),
            ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                    ? Center(
                        child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(error!)))
                    : listings.isEmpty
                        ? const Center(child: Text('No listings found.'))
                        : GridView.builder(
                            controller: scrollCtrl,
                            padding: const EdgeInsets.all(12),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              mainAxisSpacing: 10,
                              crossAxisSpacing: 10,
                              childAspectRatio: 0.78,
                            ),
                            itemCount: listings.length,
                            itemBuilder: (_, i) =>
                                ListingCard(listing: listings[i]),
                          ),
          ),
          if (loadingMore)
            const Padding(
              padding: EdgeInsets.all(8),
              child: SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            ),
        ],
      ),
    );
  }
}
