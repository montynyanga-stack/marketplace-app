import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'common.dart';
import 'contact.dart';
import 'edit_profile.dart';
import 'listings.dart';
import 'reviews.dart';
import 'verification.dart';

/// A seller's shop page: who they are, how trusted they are, and everything
/// they are selling.
class ShopScreen extends StatefulWidget {
  final String sellerId;
  const ShopScreen({super.key, required this.sellerId});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  Map<String, dynamic>? prof;
  bool verified = false;
  String? area;
  String? since;
  List<Map<String, dynamic>> items = [];
  bool loading = true;
  String? error;

  bool get mine => supabase.auth.currentUser?.id == widget.sellerId;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final p = await supabase
          .from('profiles')
          .select(
              'full_name, avatar_path, business_name, bio, location_id, rating_avg, rating_count')
          .eq('id', widget.sellerId)
          .maybeSingle();
      if (p == null) throw 'Seller not found.';
      prof = p;
      try {
        final v = await supabase
            .from('profiles')
            .select('is_verified')
            .eq('id', widget.sellerId)
            .maybeSingle();
        verified = v?['is_verified'] == true;
      } catch (_) {}
      try {
        final c = await supabase
            .from('profiles')
            .select('created_at')
            .eq('id', widget.sellerId)
            .maybeSingle();
        final t = DateTime.tryParse((c?['created_at'] as String?) ?? '');
        if (t != null) since = '${t.year}';
      } catch (_) {}
      try {
        final lid = p['location_id'];
        if (lid != null) {
          final loc = await supabase
              .from('locations')
              .select('name')
              .eq('id', lid)
              .maybeSingle();
          area = loc?['name'] as String?;
        }
      } catch (_) {}
      final rows = await supabase
          .from('listings')
          .select('$listingCols, seller_id, locations(name)')
          .eq('seller_id', widget.sellerId)
          .eq('status', 'active')
          .order('published_at', ascending: false);
      items = List<Map<String, dynamic>>.from(rows);
      error = null;
    } catch (e) {
      error = 'Could not load this shop.';
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String get shopName {
    final biz = ((prof?['business_name'] as String?) ?? '').trim();
    if (biz.isNotEmpty) return biz;
    return ((prof?['full_name'] as String?) ?? 'Seller').trim();
  }

  void share() {
    Clipboard.setData(ClipboardData(
        text: '$shopName on Savanna\nhttps://montynyanga-stack.github.io/marketplace-app/'));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Shop link copied')));
  }

  Widget stat(String value, String label) => Expanded(
        child: Column(children: [
          Text(value,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        ]),
      );

  Widget header(ColorScheme cs) {
    final ap = (prof?['avatar_path'] as String?) ?? '';
    final bio = ((prof?['bio'] as String?) ?? '').trim();
    final full = ((prof?['full_name'] as String?) ?? '').trim();
    final biz = ((prof?['business_name'] as String?) ?? '').trim();
    final count = ((prof?['rating_count'] ?? 0) as num).toInt();
    final avg = prof?['rating_avg'];
    final first = items.isEmpty ? null : items.first;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Stack(clipBehavior: Clip.none, children: [
        Container(
          height: 110,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [cs.primary, cs.primaryContainer],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        Positioned(
          left: 16,
          bottom: -40,
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration:
                BoxDecoration(color: cs.surface, shape: BoxShape.circle),
            child: CircleAvatar(
              radius: 40,
              backgroundColor: cs.primaryContainer,
              backgroundImage: ap.isEmpty
                  ? null
                  : NetworkImage(
                      supabase.storage.from('avatars').getPublicUrl(ap)),
              child: ap.isEmpty
                  ? Icon(Icons.person, size: 38, color: cs.primary)
                  : null,
            ),
          ),
        ),
      ]),
      const SizedBox(height: 46),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Flexible(
              child: Text(shopName,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800)),
            ),
            if (verified) ...[
              const SizedBox(width: 6),
              const Icon(Icons.verified, size: 22, color: Color(0xFF1877F2)),
            ],
          ]),
          if (biz.isNotEmpty && full.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(full,
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 14)),
            ),
          if (verified)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Verified seller. Identity checked by Savanna.',
                  style: TextStyle(
                      color: Colors.blue.shade700,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600)),
            ),
          if (area != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Icon(Icons.place_outlined,
                    size: 17, color: Colors.grey.shade700),
                const SizedBox(width: 4),
                Text(area!, style: const TextStyle(fontSize: 14)),
              ]),
            ),
          if (bio.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(bio, style: const TextStyle(fontSize: 14.5, height: 1.35)),
            ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withOpacity(0.35),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(children: [
              stat('${items.length}', 'Listings'),
              InkWell(
                onTap: first == null
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => SellerReviewsScreen(
                                sellerId: widget.sellerId,
                                sellerName: shopName,
                                listingId: first['id'] as String))),
                child: SizedBox(
                  width: 110,
                  child: Column(children: [
                    Text(count == 0 ? 'New' : '$avg \u2605',
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(count == 0 ? 'No reviews yet' : '$count reviews',
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey.shade600)),
                  ]),
                ),
              ),
              stat(since ?? '-', 'Member since'),
            ]),
          ),
          const SizedBox(height: 14),
          if (mine) ...[
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const EditProfileScreen())),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit shop'),
                ),
              ),
              if (!verified) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const VerifyScreen())),
                    icon: const Icon(Icons.verified_outlined, size: 18),
                    label: const Text('Get verified'),
                  ),
                ),
              ],
            ]),
          ] else if (first != null) ...[
            Text('Contact this seller',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey.shade700)),
            const SizedBox(height: 6),
            ContactButtons(
                listingId: first['id'] as String,
                title: first['title'] as String),
          ],
          const SizedBox(height: 18),
          Text(mine ? 'Your listings' : 'Listings',
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
        ]),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shop'),
        actions: [
          IconButton(
              tooltip: 'Copy shop link',
              onPressed: loading || error != null ? null : share,
              icon: const Icon(Icons.share_outlined)),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(child: Text(error!))
              : RefreshIndicator(
                  onRefresh: load,
                  child: CustomScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    slivers: [
                      SliverToBoxAdapter(child: header(cs)),
                      if (items.isEmpty)
                        const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.all(40),
                            child: Center(
                                child: Text('No active listings yet.')),
                          ),
                        )
                      else
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                          sliver: SliverGrid(
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              childAspectRatio: 0.72,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, i) => ListingCard(listing: items[i]),
                              childCount: items.length,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
    );
  }
}
