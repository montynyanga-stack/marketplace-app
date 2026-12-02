import 'package:flutter/material.dart';
import 'common.dart';
import 'contact.dart';

class ListingCard extends StatelessWidget {
  final Map<String, dynamic> listing;
  const ListingCard({super.key, required this.listing});

  @override
  Widget build(BuildContext context) {
    final id = listing['id'] as String;
    final bulk = listing['sale_type'] == 'bulk';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ListingDetailScreen(listingId: id)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Photo(
                      url: photoUrls(listing).isNotEmpty
                          ? photoUrls(listing).first
                          : null,
                    ),
                  ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: ListenableBuilder(
                      listenable: favs,
                      builder: (context, _) {
                        final isFav = favs.ids.contains(id);
                        return IconButton(
                          icon: Icon(
                              isFav ? Icons.favorite : Icons.favorite_border,
                              color: isFav ? Colors.red : null),
                          onPressed: () async {
                            final err = await favs.toggle(id);
                            if (err != null && context.mounted) {
                              ScaffoldMessenger.of(context)
                                  .showSnackBar(SnackBar(content: Text(err)));
                            }
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(listing['title'] as String,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(priceText(listing),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  if (bulk)
                    Text(
                        'Min ${listing['min_order_quantity']} ${listing['unit_label']}',
                        style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ListingDetailScreen extends StatefulWidget {
  final String listingId;
  const ListingDetailScreen({super.key, required this.listingId});

  @override
  State<ListingDetailScreen> createState() => _ListingDetailScreenState();
}

class _ListingDetailScreenState extends State<ListingDetailScreen> {
  Map<String, dynamic>? l;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final row = await supabase
          .from('listings')
          .select(
              '$listingCols, description, condition, is_negotiable, published_at, '
              'profiles(full_name, rating_avg, rating_count), categories(name)')
          .eq('id', widget.listingId)
          .single();
      if (mounted) setState(() => l = row);
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load listing: $e');
    }
  }

  String niceCondition(String c) {
    switch (c) {
      case 'like_new':
        return 'Like new';
      case 'new':
        return 'New';
      case 'used':
        return 'Used';
      case 'refurbished':
        return 'Refurbished';
      default:
        return c;
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.listingId;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Listing'),
        actions: [
          ListenableBuilder(
            listenable: favs,
            builder: (context, _) {
              final isFav = favs.ids.contains(id);
              return IconButton(
                icon: Icon(isFav ? Icons.favorite : Icons.favorite_border,
                    color: isFav ? Colors.red : null),
                onPressed: () async {
                  final err = await favs.toggle(id);
                  if (err != null && context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(err)));
                  }
                },
              );
            },
          ),
        ],
      ),
      body: error != null
          ? Center(
              child: Padding(
                  padding: const EdgeInsets.all(24), child: Text(error!)))
          : l == null
              ? const Center(child: CircularProgressIndicator())
              : buildBody(context),
    );
  }

  Widget buildBody(BuildContext context) {
    final x = l!;
    final seller = x['profiles'] as Map<String, dynamic>?;
    final cat = x['categories'] as Map<String, dynamic>?;
    final bulk = x['sale_type'] == 'bulk';
    final cond = x['condition'] as String?;
    final date = (x['published_at'] as String?)?.substring(0, 10);
    final desc = (x['description'] as String?) ?? '';
    final ratingCount = (seller?['rating_count'] ?? 0) as int;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SizedBox(
          height: 240,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: PhotoGallery(urls: photoUrls(x)),
          ),
        ),
        const SizedBox(height: 16),
        Text(x['title'] as String,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(priceText(x),
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary)),
            if (x['is_negotiable'] == true) ...[
              const SizedBox(width: 8),
              const Chip(label: Text('Negotiable')),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            if (cat != null) Chip(label: Text(cat['name'] as String)),
            if (cond != null) Chip(label: Text(niceCondition(cond))),
            if (bulk)
              Chip(
                  label: Text(
                      'Min ${x['min_order_quantity']} ${x['unit_label']}')),
          ],
        ),
        if (date != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Posted $date',
                style: const TextStyle(color: Colors.grey)),
          ),
        const Divider(height: 32),
        const Text('Description',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(desc.isEmpty ? 'No description.' : desc),
        const Divider(height: 32),
                ContactButtons(
            listingId: x['id'] as String, title: x['title'] as String),
        const Text('Seller',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const CircleAvatar(child: Icon(Icons.person)),
          title: Text((seller?['full_name'] as String?) ?? 'Seller'),
          subtitle: Text(ratingCount == 0
              ? 'No reviews yet'
              : '${seller?['rating_avg']} stars ($ratingCount reviews)'),
        ),
      ],
    );
  }
}
