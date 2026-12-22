import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'app_icons.dart';
import 'bounce.dart';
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
                    top: 2,
                    right: 2,
                    child: ListenableBuilder(
                      listenable: favs,
                      builder: (context, _) {
                        final isFav = favs.ids.contains(id);
                        return IconButton(
                          icon: Bounce(
                              play: isFav,
                              child: Icon(LucideIcons.heart,
                                  color: isFav ? kIconActive : kIconGrey)),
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
