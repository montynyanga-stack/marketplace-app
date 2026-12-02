import 'package:flutter/material.dart';
import 'common.dart';
import 'home_tab.dart';
import 'listings.dart';
import 'sell.dart';
import 'my_listings.dart';
import 'chat.dart';
import 'edit_contact.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    favs.load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: tab,
        children: [
          const HomeTab(),
          FavouritesTab(active: tab == 1),
          const AccountTab(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const SellScreen())),
        icon: const Icon(Icons.add),
        label: const Text('Sell'),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(
              icon: Icon(Icons.favorite_border), label: 'Favourites'),
          NavigationDestination(
              icon: Icon(Icons.person_outline), label: 'Account'),
        ],
      ),
    );
  }
}

class FavouritesTab extends StatefulWidget {
  final bool active;
  const FavouritesTab({super.key, required this.active});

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
      final rows = await supabase
          .from('favourites')
          .select('created_at, listings($listingCols)')
          .order('created_at', ascending: false);
      final list = <Map<String, dynamic>>[];
      for (final r in rows) {
        final l = r['listings'];
        if (l is Map<String, dynamic>) list.add(l);
      }
      if (mounted) {
        setState(() {
          items = list;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load favourites: $e');
    } finally {
      if (mounted) setState(() => loading = false);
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
            child: Text('Favourites',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                    ? Center(child: Text(error!, textAlign: TextAlign.center))
                    : items.isEmpty
                        ? const Center(
                            child:
                                Text('Tap the heart on a listing to save it.'))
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

class AccountTab extends StatefulWidget {
  const AccountTab({super.key});

  @override
  State<AccountTab> createState() => _AccountTabState();
}

class _AccountTabState extends State<AccountTab> {
  String info = 'Loading profile...';

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  Future<void> loadProfile() async {
    try {
      final user = supabase.auth.currentUser!;
      final row = await supabase
          .from('profiles')
          .select('full_name')
          .eq('id', user.id)
          .maybeSingle();
      final name = row?['full_name'] ?? '(no profile row found)';
      if (mounted) setState(() => info = '$name\n${user.email}');
    } catch (e) {
      if (mounted) setState(() => info = 'Profile error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                  radius: 36, child: Icon(Icons.person, size: 36)),
              const SizedBox(height: 16),
              Text(info,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20)),
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const MyListingsScreen())),
                child: const Text('My listings'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const InboxScreen())),
                child: const Text('Messages'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const EditContactScreen())),
                child: const Text('Edit contact'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => supabase.auth.signOut(),
                child: const Text('Log out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
