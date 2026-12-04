import 'package:flutter/material.dart';
import 'common.dart';

class MyListingsScreen extends StatefulWidget {
  const MyListingsScreen({super.key});

  @override
  State<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends State<MyListingsScreen> {
  List<Map<String, dynamic>> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final uid = supabase.auth.currentUser!.id;
      final rows = await supabase
          .from('listings')
          .select(
              'id, title, price, currency_code, status, listing_images(storage_path, display_order)')
          .eq('seller_id', uid)
          .order('created_at', ascending: false);
      if (mounted) {
        setState(() {
          items = List<Map<String, dynamic>>.from(rows);
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load your listings.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void say(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> markSold(String id) async {
    try {
      await supabase.from('listings').update({'status': 'sold'}).eq('id', id);
      say('Marked as sold');
      await load();
    } catch (e) {
      say('Could not update. Try again.');
    }
  }

  Future<void> remove(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete listing?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supabase.from('listings').delete().eq('id', id);
      say('Deleted');
      await load();
    } catch (e) {
      say('Could not delete. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My listings')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(error!, textAlign: TextAlign.center)))
              : items.isEmpty
                  ? const Center(child: Text('You have not posted anything yet.'))
                  : RefreshIndicator(
                      onRefresh: load,
                      child: ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final l = items[i];
                          final urls = photoUrls(l);
                          final status = l['status'] as String;
                          return ListTile(
                            leading: SizedBox(
                              width: 56,
                              height: 56,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Photo(
                                    url: urls.isEmpty ? null : urls.first),
                              ),
                            ),
                            title: Text(l['title'] as String,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(
                                '${priceText(l)}  |  ${status.toUpperCase()}'),
                            trailing: PopupMenuButton<String>(
                              onSelected: (v) {
                                if (v == 'sold') markSold(l['id'] as String);
                                if (v == 'delete') remove(l['id'] as String);
                              },
                              itemBuilder: (_) => [
                                if (status == 'active')
                                  const PopupMenuItem(
                                      value: 'sold', child: Text('Mark as sold')),
                                const PopupMenuItem(
                                    value: 'delete', child: Text('Delete')),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
