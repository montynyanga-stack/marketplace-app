import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'common.dart';
import 'design.dart';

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
              style: TextButton.styleFrom(foregroundColor: context.sv.error),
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
              ? SvEmptyState(
                  icon: LucideIcons.circleAlert,
                  title: error!,
                  actionLabel: 'Retry',
                  onAction: load)
              : items.isEmpty
                  ? const SvEmptyState(
                      icon: LucideIcons.store,
                      title: 'You have not posted anything yet.')
                  : RefreshIndicator(
                      onRefresh: load,
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(Sp.page),
                        itemCount: items.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: Sp.x8),
                        itemBuilder: (context, i) => row(items[i]),
                      ),
                    ),
    );
  }

  Widget row(Map<String, dynamic> l) {
    final c = context.sv;
    final urls = photoUrls(l);
    final status = l['status'] as String;
    final label = status.isEmpty
        ? status
        : '${status[0].toUpperCase()}${status.substring(1)}';
    return SvCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 2, 10),
      child: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(Rd.chip),
          child: SizedBox(
              width: 68,
              height: 68,
              child: Photo(url: urls.isEmpty ? null : urls.first)),
        ),
        const SizedBox(width: Sp.x12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l['title'] as String,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: SvText.cardTitle.copyWith(color: c.textPrimary)),
            const SizedBox(height: 3),
            Text(priceText(l),
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: c.brandPrimary)),
            const SizedBox(height: 3),
            Text(label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: status == 'active' ? c.success : c.textMuted)),
          ]),
        ),
        PopupMenuButton<String>(
          tooltip: 'More',
          icon: const Icon(LucideIcons.ellipsis),
          onSelected: (v) {
            if (v == 'sold') markSold(l['id'] as String);
            if (v == 'delete') remove(l['id'] as String);
          },
          itemBuilder: (_) => [
            if (status == 'active')
              const PopupMenuItem(value: 'sold', child: Text('Mark as sold')),
            const PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ]),
    );
  }
}
