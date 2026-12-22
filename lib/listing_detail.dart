import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'app_icons.dart';
import 'bounce.dart';
import 'common.dart';
import 'contact.dart';
import 'report.dart';
import 'reviews.dart';
import 'hire_rider.dart';
import 'profile.dart';

class ListingDetailScreen extends StatefulWidget {
  final String listingId;
  const ListingDetailScreen({super.key, required this.listingId});

  @override
  State<ListingDetailScreen> createState() => _ListingDetailScreenState();
}

class _ListingDetailScreenState extends State<ListingDetailScreen> {
  Map<String, dynamic>? l;
  String? area;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      Future<dynamic> fetch(bool v) => supabase
          .from('listings')
          .select(
              '$listingCols, seller_id, description, condition, is_negotiable, published_at, '
              'profiles!listings_seller_id_fkey(full_name, rating_avg, rating_count, avatar_path, business_name, bio, location_id${v ? ', is_verified' : ''}), categories(name)')
          .eq('id', widget.listingId)
          .single();
      dynamic raw;
      try {
        raw = await fetch(true);
      } catch (_) {
        raw = await fetch(false);
      }
      final row = Map<String, dynamic>.from(raw as Map);
      try {
        final lid = (row['profiles'] as Map?)?['location_id'];
        if (lid != null) {
          final loc = await supabase
              .from('locations')
              .select('name')
              .eq('id', lid)
              .maybeSingle();
          area = loc?['name'] as String?;
        }
      } catch (_) {}
      if (mounted) setState(() => l = row);
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load listing: $e');
    }
  }

  String niceCondition(String c) {
    switch (c) {
      case 'like_new':
        return 'Like new';
      case 'new':
        return 'New';
      case 'used':
        return 'Used';
      case 'refurbished':
        return 'Refurbished';
      default:
        return c;
    }
  }

  void say(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> onMenu(String v) async {
    if (v == 'report') {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ReportScreen(listingId: widget.listingId)));
    } else if (v == 'block') {
      final sellerId = l?['seller_id'] as String?;
      if (sellerId == null) return;
      final err = await blockUser(sellerId);
      say(err ?? 'Seller blocked. You can no longer message each other.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.listingId;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Listing'),
        actions: [
          ListenableBuilder(
            listenable: favs,
            builder: (context, _) {
              final isFav = favs.ids.contains(id);
              return IconButton(
                icon: Bounce(
                    play: isFav,
                    child: Icon(LucideIcons.heart,
                        color: isFav ? kIconActive : kIconGrey)),
                onPressed: () async {
                  final err = await favs.toggle(id);
                  if (err != null && context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(err)));
                  }
                },
              );
            },
          ),
          PopupMenuButton<String>(
            onSelected: onMenu,
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'report', child: Text('Report listing')),
              PopupMenuItem(value: 'block', child: Text('Block seller')),
            ],
          ),
        ],
      ),
      body: error != null
          ? Center(
              child: Padding(
                  padding: const EdgeInsets.all(24), child: Text(error!)))
          : l == null
              ? const Center(child: CircularProgressIndicator())
              : buildBody(context),
    );
  }

  Widget buildBody(BuildContext context) {
    final x = l!;
    final seller =
        x['profiles'] as Map<String, dynamic>?;
    final cat = x['categories'] as Map<String, dynamic>?;
    final bulk = x['sale_type'] == 'bulk';
    final cond = x['condition'] as String?;
    final date = (x['published_at'] as String?)?.substring(0, 10);
    final desc = (x['description'] as String?) ?? '';
    final ratingCount = (seller?['rating_count'] ?? 0) as int;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SizedBox(
          height: 240,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: PhotoGallery(urls: photoUrls(x)),
          ),
        ),
        const SizedBox(height: 16),
        Text(x['title'] as String,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(priceText(x),
                style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary)),
            if (x['is_negotiable'] == true) ...[
              const SizedBox(width: 8),
              const Chip(label: Text('Negotiable')),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            if (cat != null) Chip(label: Text(cat['name'] as String)),
            if (cond != null) Chip(label: Text(niceCondition(cond))),
            if (bulk)
              Chip(
                  label: Text(
                      'Min ${x['min_order_quantity']} ${x['unit_label']}')),
          ],
        ),
        if (date != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Posted $date',
                style: const TextStyle(color: Colors.grey)),
          ),
        const SizedBox(height: 16),
        ContactButtons(
            listingId: x['id'] as String, title: x['title'] as String),
        const SizedBox(height: 12),
        const HireRiderButton(),
        const Divider(height: 32),
        const Text('Description',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text(desc.isEmpty ? 'No description.' : desc),
        const Divider(height: 32),
        const Text('Seller',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: GestureDetector(
              onTap: () => openProfile(context, x['seller_id'] as String?),
              child: CircleAvatar(
              backgroundImage:
                  ((seller?['avatar_path'] as String?) ?? '').isEmpty
                      ? null
                      : NetworkImage(supabase.storage
                          .from('avatars')
                          .getPublicUrl(seller!['avatar_path'] as String)),
              child: ((seller?['avatar_path'] as String?) ?? '').isEmpty
                  ? const Icon(LucideIcons.userRound)
                  : null)),
          title: Row(children: [
            Flexible(
                child: Text((seller?['full_name'] as String?) ?? 'Seller')),
            if (seller?['is_verified'] == true) ...[
              const SizedBox(width: 4),
              const Icon(LucideIcons.badgeCheck, size: 17, color: Color(0xFF1877F2)),
            ],
          ]),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (((seller?['business_name'] as String?) ?? '').isNotEmpty)
                Text(seller!['business_name'] as String,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              if (area != null) Text(area!),
              Text(ratingCount == 0
                  ? 'No reviews yet'
                  : '${seller?['rating_avg']} stars ($ratingCount reviews)'),
              if (((seller?['bio'] as String?) ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(seller!['bio'] as String,
                      maxLines: 4, overflow: TextOverflow.ellipsis),
                ),
            ],
          ),
          trailing: const Icon(LucideIcons.chevronRight),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) =>
                      ProfileScreen(userId: x['seller_id'] as String))),
        ),
      ],
    );
  }
}
