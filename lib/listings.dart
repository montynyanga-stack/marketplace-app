import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'app_icons.dart';
import 'bounce.dart';
import 'common.dart';
import 'design.dart';
import 'listing_detail.dart';

class ListingCard extends StatelessWidget {
  final Map<String, dynamic> listing;
  const ListingCard({super.key, required this.listing});

  @override
  Widget build(BuildContext context) {
    final id = listing['id'] as String;
    final bulk = listing['sale_type'] == 'bulk';
    final urls = photoUrls(listing);
    final c = context.sv;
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
                    top: 6,
                    right: 6,
                    child: ListenableBuilder(
                      listenable: favs,
                      builder: (context, _) {
                        final isFav = favs.ids.contains(id);
                        return Material(
                          color: Colors.white.withOpacity(0.88),
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () async {
                              final err = await favs.toggle(id);
                              if (err != null && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(err)));
                              }
                            },
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: Center(
                                child: Bounce(
                                  play: isFav,
                                  child: Icon(LucideIcons.heart,
                                      size: 20,
                                      color: isFav
                                          ? SvColors.light.brandPrimary
                                          : const Color(0xFF6B5E52)),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(listing['title'] as String,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13.5,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary)),
                  const SizedBox(height: 4),
                  Text(priceText(listing),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: c.brandPrimary)),
                  if (bulk)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                          'Min ${listing['min_order_quantity']} ${listing['unit_label']}',
                          style: TextStyle(fontSize: 11.5, color: c.textMuted)),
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
