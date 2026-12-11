import 'package:flutter/material.dart';
import 'common.dart';
import 'blocked.dart';
import 'home_tab.dart';
import 'discover_feed.dart';
import 'account.dart';
import 'chat.dart';
import 'listings.dart';
import 'sell.dart';
import 'online.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;
  int inboxKey = 0;
  int unread = 0;
  RealtimeChannel? badgeChannel;

  @override
  void initState() {
    super.initState();
    favs.load();
    onlineTracker.start();
    loadUnread();
    badgeChannel = supabase
        .channel('unread-badge')
        .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'messages',
            callback: (_) => loadUnread())
        .subscribe();
  }

  @override
  void dispose() {
    if (badgeChannel != null) supabase.removeChannel(badgeChannel!);
    onlineTracker.stop();
    super.dispose();
  }

  Future<void> loadUnread() async {
    try {
      final me = supabase.auth.currentUser?.id;
      if (me == null) return;
      final rows = await supabase
          .from('messages')
          .select('id')
          .neq('sender_id', me)
          .isFilter('read_at', null)
          .limit(100);
      if (mounted) setState(() => unread = rows.length);
    } catch (_) {}
  }

  void pick(int i) {
    setState(() {
      tab = i;
      if (i == 1) inboxKey++;
    });
    loadUnread();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: IndexedStack(
        index: tab,
        children: [
          const DiscoverFeed(),
          InboxScreen(key: ValueKey(inboxKey)),
          FavouritesTab(active: tab == 2),
          const AccountTab(),
        ],
      ),
      floatingActionButtonLocation:
          FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        shape: const CircleBorder(),
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SellScreen()),
        ),
        child: const Icon(Icons.add, size: 32),
      ),
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 6,
        height: 68,
        padding: EdgeInsets.zero,
        child: Row(
          children: [
            Expanded(
              child: _NavItem(
                icon: Icons.explore_outlined,
                selectedIcon: Icons.explore,
                label: 'Discover',
                selected: tab == 0,
                onTap: () => pick(0),
              ),
            ),
            Expanded(
              child: _NavItem(
                icon: Icons.chat_bubble_outline,
                selectedIcon: Icons.chat_bubble,
                label: 'Messages',
                badge: unread,
                selected: tab == 1,
                onTap: () => pick(1),
              ),
            ),
            const Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Text(
                    'Sell',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ),
            Expanded(
              child: _NavItem(
                icon: Icons.favorite_border,
                selectedIcon: Icons.favorite,
                label: 'Favourites',
                selected: tab == 2,
                onTap: () => pick(2),
              ),
            ),
            Expanded(
              child: _NavItem(
                icon: Icons.person_outline,
                selectedIcon: Icons.person,
                label: 'Account',
                selected: tab == 3,
                onTap: () => pick(3),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badge;

  const _NavItem({
    this.badge = 0,
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = selected ? cs.primary : cs.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? cs.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Badge(
                isLabelVisible: badge > 0,
                label: Text(badge > 99 ? '99+' : '$badge'),
                child: Icon(
                    selected ? selectedIcon : icon, color: color, size: 26),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FavouritesTab extends StatefulWidget {
  final bool active;

  const FavouritesTab({
    super.key,
    required this.active,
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
                    ? Center(
                        child: Text(
                          error!,
                          textAlign: TextAlign.center,
                        ),
                      )
                    : items.isEmpty
                        ? const Center(
                            child: Text(
                              'Tap the heart on a listing to save it.',
                            ),
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.all(8),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              childAspectRatio: 0.78,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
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
