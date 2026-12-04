import 'package:flutter/material.dart';
import 'common.dart';
import 'listing_detail.dart';

class ListingCard extends StatelessWidget {
  final Map<String, dynamic> listing;
  const ListingCard({super.key, required this.listing});

  @override
  Widget build(BuildContext context) {
    final id = listing['id'] as String;
    final bulk = listing['sale_type'] == 'bulk';
    final urls = photoUrls(listing);
    final locMap = listing['locations'];
    final String? loc =
        locMap is Map<String, dynamic> ? locMap['name'] as String? : null;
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
                    child: Photo(url: urls.isEmpty ? null : urls.first),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: ListenableBuilder(
                      listenable: favs,
                      builder: (context, _) {
                        final isFav = favs.ids.contains(id);
                        return CircleAvatar(
                          radius: 18,
                          backgroundColor: Colors.white.withOpacity(0.9),
                          child: IconButton(
                            padding: EdgeInsets.zero,
                            icon: Icon(
                                isFav ? Icons.favorite : Icons.favorite_border,
                                size: 20,
                                color: isFav ? Colors.red : Colors.black87),
                            onPressed: () async {
                              final err = await favs.toggle(id);
                              if (err != null && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(err)));
                              }
                            },
                          ),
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
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold)),
                  if (bulk)
                    Text(
                        'Min ${listing['min_order_quantity']} ${listing['unit_label']}',
                        style: const TextStyle(fontSize: 12)),
                  if (loc != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 14),
                          const SizedBox(width: 2),
                          Expanded(
                            child: Text(loc,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
