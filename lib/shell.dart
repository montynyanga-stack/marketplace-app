import 'referral.dart';
import 'package:flutter/material.dart';
import 'design.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'app_icons.dart';
import 'bounce.dart';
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
import 'phone_otp.dart';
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
    recordDevice();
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
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await maybeShowOnboarding(context);
        if (!mounted) return;
        await maybeAskVerifyPhone(context);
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
    final c = context.sv;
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
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: c.borderSubtle),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.07),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: _NavItem(
                    icon: LucideIcons.house,
                    selectedIcon: LucideIcons.house,
                    label: 'Home',
                    selected: tab == 0,
                    onTap: () => pick(0),
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: LucideIcons.store,
                    selectedIcon: LucideIcons.store,
                    label: 'Market',
                    selected: tab == 1,
                    onTap: () => pick(1),
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: LucideIcons.messageCircle,
                    selectedIcon: LucideIcons.messageCircle,
                    label: 'Chats',
                    badge: unread,
                    selected: tab == 2,
                    onTap: () => pick(2),
                  ),
                ),
                Expanded(
                  child: _NavItem(
                    icon: LucideIcons.userRound,
                    selectedIcon: LucideIcons.userRound,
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
    final c = context.sv;
    final color = selected ? c.brandPrimary : c.textMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: kIconFade,
              curve: Curves.easeOut,
              width: 52,
              height: 28,
              decoration: BoxDecoration(
                color: selected
                    ? c.brandPrimary.withOpacity(0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: color),
                  duration: kIconFade,
                  builder: (context, col, _) => Badge(
                    isLabelVisible: badge > 0,
                    label: Text(badge > 9 ? '9+' : '$badge'),
                    child: Bounce(
                        play: selected,
                        child: Icon(selected ? selectedIcon : icon,
                            color: col, size: 22)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 3),
            AnimatedDefaultTextStyle(
              duration: kIconFade,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 0.2,
                color: color,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
              child: Text(label),
            ),
          ],
        ),
      ),
    );
  }
}
