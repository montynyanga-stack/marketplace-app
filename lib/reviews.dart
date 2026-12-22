import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'design.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';

class SellerReviewsScreen extends StatefulWidget {
  final String sellerId;
  final String sellerName;
  final String listingId;
  const SellerReviewsScreen({
    super.key,
    required this.sellerId,
    required this.sellerName,
    required this.listingId,
  });

  @override
  State<SellerReviewsScreen> createState() => _SellerReviewsScreenState();
}

class _SellerReviewsScreenState extends State<SellerReviewsScreen> {
  List<Map<String, dynamic>> items = [];
  Map<String, String> names = {};
  bool loading = true;
  String? error;

  bool get isMe => supabase.auth.currentUser?.id == widget.sellerId;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final rows = await supabase
          .from('reviews')
          .select('id, reviewer_id, rating, comment, created_at')
          .eq('seller_id', widget.sellerId)
          .order('created_at', ascending: false)
          .limit(50);
      final list = List<Map<String, dynamic>>.from(rows);
      final ids = list.map((r) => r['reviewer_id'] as String).toSet().toList();
      final n = <String, String>{};
      if (ids.isNotEmpty) {
        final p = await supabase
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', ids);
        for (final r in p) {
          n[r['id'] as String] = (r['full_name'] as String?) ?? 'User';
        }
      }
      if (mounted) {
        setState(() {
          items = list;
          names = n;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load reviews.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> writeReview() async {
    final commentCtrl = TextEditingController();
    int rating = 5;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('Rate ${widget.sellerName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      padding: EdgeInsets.zero,
                      icon: Icon(
                          i <= rating ? Icons.star : Icons.star_border,
                          color: Colors.amber,
                          size: 34),
                      onPressed: () => setD(() => rating = i),
                    ),
                ],
              ),
              TextField(
                controller: commentCtrl,
                maxLines: 3,
                maxLength: 1000,
                decoration: const InputDecoration(
                    labelText: 'Comment (optional)',
                    border: OutlineInputBorder()),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Send')),
          ],
        ),
      ),
    );
    final comment = commentCtrl.text.trim();
    commentCtrl.dispose();
    if (ok != true) return;
    try {
      await supabase.from('reviews').insert({
        'reviewer_id': supabase.auth.currentUser!.id,
        'seller_id': widget.sellerId,
        'listing_id': widget.listingId,
        'rating': rating,
        if (comment.isNotEmpty) 'comment': comment,
      });
      say('Review sent. Thank you.');
      await load();
    } catch (e) {
      final s = e.toString();
      if (s.contains('duplicate') || s.contains('23505')) {
        say('You already reviewed this seller.');
      } else if (s.contains('row-level security') || s.contains('42501')) {
        say('You can review a seller after chatting with them.');
      } else {
        say('Could not send review. Try again.');
      }
    }
  }

  void say(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String shortDate(String? iso) =>
      (iso == null || iso.length < 10) ? '' : iso.substring(0, 10);

  Widget stars(int n) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++)
            Icon(i <= n ? Icons.star : Icons.star_border,
                size: 16, color: Colors.amber),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Reviews: ${widget.sellerName}')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  if (!isMe)
                    FilledButton.icon(
                      onPressed: writeReview,
                      icon: const Icon(LucideIcons.star),
                      label: const Text('Write a review'),
                    ),
                  const SizedBox(height: 12),
                  if (error != null) Center(child: Text(error!)),
                  if (error == null && items.isEmpty)
                    const SvEmptyState(
                        icon: LucideIcons.star, title: 'No reviews yet.'),
                  for (final r in items)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    names[r['reviewer_id']] ?? 'User',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                                Text(shortDate(r['created_at'] as String?),
                                    style: const TextStyle(
                                        fontSize: 12, color: Colors.grey)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            stars((r['rating'] as num).toInt()),
                            if ((r['comment'] as String?)?.isNotEmpty ==
                                true) ...[
                              const SizedBox(height: 6),
                              Text(r['comment'] as String),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
