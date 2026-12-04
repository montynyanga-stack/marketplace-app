import 'package:flutter/material.dart';
import 'common.dart';
import 'blocked.dart';
import 'listing_detail.dart';

class DiscoverTab extends StatefulWidget {
  const DiscoverTab({super.key});

  @override
  State<DiscoverTab> createState() => _DiscoverTabState();
}

class _DiscoverTabState extends State<DiscoverTab> {
  List<Map<String, dynamic>> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final blocked = await loadBlockedIds();
      final rows = await supabase
          .from('listings')
          .select('$listingCols, seller_id')
          .eq('status', 'active')
          .order('published_at', ascending: false)
          .limit(30);
      final list = List<Map<String, dynamic>>.from(rows)
          .where((l) => !blocked.contains(l['seller_id']))
          .toList();
      if (mounted) {
        setState(() {
          items = list;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load Discover.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(12),
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(4, 4, 4, 12),
                    child: Text('Discover',
                        style: TextStyle(
                            fontSize: 24, fontWeight: FontWeight.bold)),
                  ),
                  if (error != null)
                    Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(child: Text(error!))),
                  if (error == null && items.isEmpty)
                    const Padding(
                        padding: EdgeInsets.all(48),
                        child: Center(child: Text('Nothing to show yet.'))),
                  for (final l in items) _DiscoverCard(listing: l),
                ],
              ),
            ),
    );
  }
}

class _DiscoverCard extends StatelessWidget {
  final Map<String, dynamic> listing;
  const _DiscoverCard({required this.listing});

  @override
  Widget build(BuildContext context) {
    final urls = photoUrls(listing);
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  ListingDetailScreen(listingId: listing['id'] as String)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 260,
              width: double.infinity,
              child: Photo(url: urls.isEmpty ? null : urls.first),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(listing['title'] as String,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16)),
                  const SizedBox(height: 4),
                  Text(priceText(listing),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
