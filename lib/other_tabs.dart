import 'package:flutter/material.dart';
import 'common.dart';
import 'listings.dart';

class FavouritesTab extends StatefulWidget {
  const FavouritesTab({super.key});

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
    favs.addListener(load);
    load();
  }

  @override
  void dispose() {
    favs.removeListener(load);
    super.dispose();
  }

  Future<void> load() async {
    final ids = favs.ids.toList();
    if (ids.isEmpty) {
      if (mounted) {
        setState(() {
          items = [];
          loading = false;
        });
      }
      return;
    }
    try {
      final rows = await supabase
          .from('listings')
          .select(listingCols)
          .inFilter('id', ids);
      if (mounted) {
        setState(() {
          items = List<Map<String, dynamic>>.from(rows);
          loading = false;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          error = 'Could not load favourites: $e';
          loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24), child: Text(error!)))
              : items.isEmpty
                  ? const Center(child: Text('No favourites yet.'))
                  : GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        childAspectRatio: 0.78,
                      ),
                      itemCount: items.length,
                      itemBuilder: (_, i) => ListingCard(listing: items[i]),
                    ),
    );
  }
}

class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context) {
    final user = supabase.auth.currentUser;
    final name = (user?.userMetadata?['full_name'] as String?) ?? 'Your account';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 24),
            const Center(
                child: CircleAvatar(radius: 36, child: Icon(Icons.person))),
            const SizedBox(height: 16),
            Text(name,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text(user?.email ?? '',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 32),
            OutlinedButton(
              onPressed: () => supabase.auth.signOut(),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Log out'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
