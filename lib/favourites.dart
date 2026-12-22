import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'common.dart';
import 'design.dart';
import 'blocked.dart';
import 'listings.dart';

/// Full-screen wrapper so Favourites can be opened from Market or Account.
class FavouritesScreen extends StatelessWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Favourites')),
      body: const FavouritesTab(active: true, showTitle: false),
    );
  }
}

class FavouritesTab extends StatefulWidget {
  final bool active;
  final bool showTitle;

  const FavouritesTab({
    super.key,
    required this.active,
    this.showTitle = true,
  });

  @override
  State<FavouritesTab> createState() => _FavouritesTabState();
}

class _FavouritesTabState extends State<FavouritesTab> {
  List<Map<String, dynamic>> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    favs.addListener(_onFavsChanged);
    load();
  }

  @override
  void dispose() {
    favs.removeListener(_onFavsChanged);
    super.dispose();
  }

  void _onFavsChanged() {
    if (widget.active) load();
  }

  @override
  void didUpdateWidget(covariant FavouritesTab old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) load();
  }

  Future<void> load() async {
    try {
      final blocked = await loadBlockedIds();

      final rows = await supabase
          .from('favourites')
          .select('created_at, listings($listingCols, seller_id)')
          .order('created_at', ascending: false);

      final list = <Map<String, dynamic>>[];

      for (final r in rows) {
        final l = r['listings'];
        if (l is Map<String, dynamic> &&
            !blocked.contains(l['seller_id'])) {
          list.add(l);
        }
      }

      if (mounted) {
        setState(() {
          items = list;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => error = 'Could not load favourites.');
      }
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showTitle)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Favourites',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            child: loading
                ? const Center(
                    child: CircularProgressIndicator(),
                  )
                : error != null
                    ? SvEmptyState(
                        icon: LucideIcons.circleAlert,
                        title: error!,
                        actionLabel: 'Retry',
                        onAction: load)
                    : items.isEmpty
                        ? const SvEmptyState(
                            icon: LucideIcons.heart,
                            title: 'No favourites yet',
                            message: 'Tap the heart on a listing to save it.')
                        : GridView.builder(
                            padding: const EdgeInsets.all(Sp.x12),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              childAspectRatio: 0.70,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                            ),
                            itemCount: items.length,
                            itemBuilder: (context, i) =>
                                ListingCard(listing: items[i]),
                          ),
          ),
        ],
      ),
    );
  }
}
