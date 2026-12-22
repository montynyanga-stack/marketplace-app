import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'common.dart';
import 'blocked.dart';
import 'home_tab.dart';
import 'discover_feed.dart';
import 'account.dart';
import 'chat.dart';
import 'listings.dart';
import 'sell.dart';
import 'favourites.dart';
import 'online.dart';
import 'social.dart';
import 'listing_detail.dart';
import 'notifications.dart';
import 'onboarding.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

bool _linkOpened = false;

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  DateTime? lastBack;
  int tab = 0;
  int inboxKey = 0;
  int unread = 0;
  RealtimeChannel? badgeChannel;
  RealtimeChannel? notifChannel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    favs.load();
    loadAdmin();
    refreshNotifUnread();
    final myId = supabase.auth.currentUser?.id;
    if (myId != null) {
      notifChannel = supabase
          .channel('notifications-$myId')
          .onPostgresChanges(
              event: PostgresChangeEvent.insert,
              schema: 'public',
              table: 'notifications',
              filter: PostgresChangeFilter(
                  type: PostgresChangeFilterType.eq,
                  column: 'user_id',
                  value: myId),
              callback: (p) {
                refreshNotifUnread();
                final kind = p.newRecord['kind'];
                if (!mounted || kind == 'message') return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(kind == 'comment'
                      ? 'Someone commented on your listing'
                      : kind == 'request'
                          ? 'A buyer is looking for something you sell'
                          : kind == 'offer'
                              ? 'A seller sent you an offer'
                              : 'Someone reacted to your listing'),
                  action: SnackBarAction(
                      label: 'View',
                      onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const NotificationsScreen()))),
                ));
              })
          .subscribe();
    }
    onlineTracker.start();
    // Opened from a share link (?l=<listing id>): go straight to that product.
    final linked = incomingListingId();
    if (linked != null && !_linkOpened) {
      _linkOpened = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => ListingDetailScreen(listingId: linked)));
      });
    }
    if (linked == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) maybeShowOnboarding(context);
      });
    }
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
    WidgetsBinding.instance.removeObserver(this);
    if (badgeChannel != null) supabase.removeChannel(badgeChannel!);
    if (notifChannel != null) supabase.removeChannel(notifChannel!);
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) checkInactivity();
  }

  void onBack() {
    if (tab != 0) {
      setState(() => tab = 0);
      return;
    }
    final now = DateTime.now();
    if (lastBack != null && now.difference(lastBack!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    lastBack = now;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Press back again to exit'),
        duration: Duration(seconds: 2)));
  }

  void pick(int i) {
    setState(() {
      tab = i;
      if (i == 2) inboxKey++;
    });
    loadUnread();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) onBack();
      },
      child: Scaffold(
      body: IndexedStack(
        index: tab,
        children: [
          DiscoverFeed(
            onOpenMarket: () => pick(1),
            onOpenChats: () => pick(2),
            onOpenAccount: () => pick(3),
            unread: unread,
          ),
          const HomeTab(),
          InboxScreen(key: ValueKey(inboxKey)),
          const AccountTab(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Container(
            height: 66,
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? cs.surfaceContainerHigh
                  : Colors.white,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: cs.primary.withOpacity(0.08)),
              boxShadow: [
                BoxShadow(
                  color: cs.primary.withOpacity(0.16),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: _NavItem(
                    icon: Icons.home_outlined,
                    selectedIcon: Icons.home_rounded,
                    label: 'Home',
                    selected: tab == 0,
                    onTap: () => pick(0),
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: Icons.storefront_outlined,
                    selectedIcon: Icons.storefront_rounded,
                    label: 'Market',
                    selected: tab == 1,
                    onTap: () => pick(1),
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: Icons.chat_bubble_outline_rounded,
                    selectedIcon: Icons.chat_bubble_rounded,
                    label: 'Chats',
                    badge: unread,
                    selected: tab == 2,
                    onTap: () => pick(2),
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: Icons.person_outline_rounded,
                    selectedIcon: Icons.person_rounded,
                    label: 'Account',
                    selected: tab == 3,
                    onTap: () => pick(3),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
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
    final iconColor = selected ? cs.onPrimary : cs.onSurfaceVariant;
    final textColor = selected ? cs.primary : cs.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            width: selected ? 54 : 40,
            height: 30,
            decoration: BoxDecoration(
              color: selected ? cs.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(15),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: cs.primary.withOpacity(0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Center(
              child: Badge(
                isLabelVisible: badge > 0,
                label: Text(badge > 99 ? '99+' : '$badge'),
                child: Icon(selected ? selectedIcon : icon,
                    color: iconColor, size: 22),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              letterSpacing: 0.2,
              color: textColor,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
