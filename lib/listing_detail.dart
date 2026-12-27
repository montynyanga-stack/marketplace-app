import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'app_icons.dart';
import 'bounce.dart';
import 'common.dart';
import 'design.dart';
import 'contact.dart';
import 'report.dart';
import 'reviews.dart';
import 'hire_rider.dart';
import 'orders.dart';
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
                tooltip: 'Favourite',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: Bounce(
                    play: isFav,
                    child: Icon(LucideIcons.heart,
                        size: 22,
                        color: isFav
                            ? context.sv.brandPrimary
                            : context.sv.textSecondary)),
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
            tooltip: 'More',
            icon: const Icon(LucideIcons.ellipsis, size: 22),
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

    final c = context.sv;
    Widget attr(String t) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: c.surfaceSubtle,
            borderRadius: BorderRadius.circular(Rd.chip),
            border: Border.all(color: c.borderSubtle),
          ),
          child: Text(t,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: c.textSecondary)),
        );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AspectRatio(
          aspectRatio: 4 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Rd.card),
            child: PhotoGallery(urls: photoUrls(x)),
          ),
        ),
        const SizedBox(height: 16),
        Text(x['title'] as String,
            style: TextStyle(
                fontSize: 22,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: c.textPrimary)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(priceText(x),
                style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: c.brandPrimary)),
            if (x['is_negotiable'] == true) attr('Negotiable'),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (cat != null) attr(cat['name'] as String),
            if (cond != null) attr(niceCondition(cond)),
            if (bulk) attr('Min ${x['min_order_quantity']} ${x['unit_label']}'),
          ],
        ),
        if (date != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('Posted $date',
                style: TextStyle(fontSize: 12, color: c.textMuted)),
          ),
        const SizedBox(height: 16),
        ContactButtons(
            listingId: x['id'] as String, title: x['title'] as String),
        if (supabase.auth.currentUser != null &&
            x['seller_id'] != supabase.auth.currentUser!.id) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: const Icon(LucideIcons.shieldCheck, size: 18),
              label: const Text('Order with safe delivery'),
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => OrderRequestScreen(listing: x))),
            ),
          ),
        ],
        const SizedBox(height: 12),
        const HireRiderButton(),
        const Divider(height: 32),
        Text('Description', style: SvText.sectionTitle.copyWith(color: c.textPrimary)),
        const SizedBox(height: 8),
        Text(desc.isEmpty ? 'No description.' : desc,
            style: SvText.body.copyWith(color: c.textPrimary, height: 1.5)),
        const SizedBox(height: 24),
        Text('Seller', style: SvText.sectionTitle.copyWith(color: c.textPrimary)),
        const SizedBox(height: 10),
        SvCard(
          padding: const EdgeInsets.all(14),
          onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) =>
                      ProfileScreen(userId: x['seller_id'] as String))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
                radius: 24,
                backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                backgroundImage:
                    ((seller?['avatar_path'] as String?) ?? '').isEmpty
                        ? null
                        : NetworkImage(supabase.storage
                            .from('avatars')
                            .getPublicUrl(seller!['avatar_path'] as String)),
                child: ((seller?['avatar_path'] as String?) ?? '').isEmpty
                    ? Icon(LucideIcons.userRound,
                        color: Theme.of(context).colorScheme.primary)
                    : null),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text((seller?['full_name'] as String?) ?? 'Seller',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary)),
                  ),
                  if (seller?['is_verified'] == true) ...[
                    const SizedBox(width: 4),
                    const VerifiedBadge(size: 16),
                  ],
                ]),
                if (((seller?['business_name'] as String?) ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(seller!['business_name'] as String,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: c.textSecondary)),
                  ),
                if (area != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(children: [
                      Icon(LucideIcons.mapPin, size: 14, color: c.textMuted),
                      const SizedBox(width: 4),
                      Flexible(
                          child: Text(area!,
                              style: TextStyle(fontSize: 12.5, color: c.textMuted))),
                    ]),
                  ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                      ratingCount == 0
                          ? 'No reviews yet'
                          : '${seller?['rating_avg']} stars ($ratingCount reviews)',
                      style: TextStyle(fontSize: 12.5, color: c.textMuted)),
                ),
                if (((seller?['bio'] as String?) ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(seller!['bio'] as String,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13.5, height: 1.35, color: c.textSecondary)),
                  ),
              ]),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Icon(LucideIcons.chevronRight, size: 18, color: c.textMuted),
            ),
          ]),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
