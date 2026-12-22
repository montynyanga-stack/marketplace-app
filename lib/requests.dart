import 'package:flutter/material.dart';
import 'design.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'chat_view.dart';
import 'common.dart';
import 'listing_detail.dart';
import 'profile.dart';

// ---------- small helpers ----------
String _money(dynamic v) {
  final n = num.tryParse('$v');
  if (n == null) return '';
  final s = n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2);
  return 'ZMW $s';
}

String _ago(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  return '${diff.inDays}d';
}

String _nameOf(Map<String, dynamic>? p, {String fallback = 'Someone'}) {
  final b = (p?['business_name'] as String?)?.trim() ?? '';
  final n = (p?['full_name'] as String?)?.trim() ?? '';
  return b.isNotEmpty ? b : (n.isNotEmpty ? n : fallback);
}

List<Map<String, dynamic>>? _catCache;
Future<List<Map<String, dynamic>>> _cats() async {
  if (_catCache != null) return _catCache!;
  final r = await supabase
      .from('categories')
      .select('id, name, parent_id')
      .eq('is_active', true);
  _catCache = List<Map<String, dynamic>>.from(r);
  return _catCache!;
}

String _catLabel(List<Map<String, dynamic>> all, dynamic id) {
  for (final c in all) {
    if (c['id'] == id) {
      for (final p in all) {
        if (p['id'] == c['parent_id']) return '${p['name']} > ${c['name']}';
      }
      return '${c['name']}';
    }
  }
  return '';
}

Future<String?> _pickOne(BuildContext context, String title,
    List<MapEntry<String, String>> options) {
  final h = MediaQuery.of(context).size.height;
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: h * 0.7),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(title,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final o in options)
                ListTile(
                    title: Text(o.value),
                    onTap: () => Navigator.pop(ctx, o.key)),
            ]),
          ),
        ]),
      ),
    ),
  );
}

void _snack(BuildContext context, String t) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

// ---------- Home strip: "Wanted by buyers" ----------
class WantedStrip extends StatefulWidget {
  const WantedStrip({super.key});

  @override
  State<WantedStrip> createState() => _WantedStripState();
}

class _WantedStripState extends State<WantedStrip> {
  var items = <Map<String, dynamic>>[];
  var cats = <Map<String, dynamic>>[];
  bool loading = true, failed = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final rows = await supabase
          .from('buyer_requests')
          .select('id, title, budget, category_id, created_at')
          .eq('status', 'open')
          .order('created_at', ascending: false)
          .limit(10);
      final c = await _cats();
      if (!mounted) return;
      setState(() {
        items = List<Map<String, dynamic>>.from(rows);
        cats = c;
        loading = false;
        failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        failed = true;
      });
    }
  }

  Future<void> newRequest() async {
    final ok = await Navigator.push<bool>(
        context, MaterialPageRoute(builder: (_) => const NewRequestScreen()));
    if (ok == true) load();
  }

  Future<void> open(String id) async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => BuyerRequestScreen(requestId: id)));
    load();
  }

  @override
  Widget build(BuildContext context) {
    if (loading || failed) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
        child: Row(children: [
          Icon(LucideIcons.megaphone, color: cs.primary, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Wanted by buyers',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
              Text('Buyers ask, sellers reply',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            ]),
          ),
          if (items.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const WantedScreen())).then((_) => load()),
              child: const Text('See all'),
            ),
          FilledButton.tonalIcon(
            onPressed: newRequest,
            icon: const Icon(LucideIcons.plus, size: 18),
            label: const Text('Request'),
            style: FilledButton.styleFrom(
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 14)),
          ),
        ]),
      ),
      if (items.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
          child: Text(
              'Can\'t find something? Tap Request. Sellers who have it will be told and send you offers.',
              style: TextStyle(color: cs.onSurfaceVariant, height: 1.35)),
        )
      else
        SizedBox(
          height: 112,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            itemCount: items.length,
            itemBuilder: (_, i) {
              final r = items[i];
              final budget = _money(r['budget']);
              final cat = _catLabel(cats, r['category_id']);
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => open(r['id'] as String),
                  child: Container(
                    width: 220,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer.withOpacity(0.45),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                          color: const Color(0xFFC9A24A).withOpacity(0.5),
                          width: 0.8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${r['title']}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        if (budget.isNotEmpty)
                          Text('Budget $budget',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: cs.primary)),
                        Text(
                            [if (cat.isNotEmpty) cat, _ago(r['created_at'] as String?)]
                                .where((e) => e.isNotEmpty)
                                .join(' \u2022 '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12, color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      Divider(
          height: 1,
          thickness: 0.6,
          color: cs.outlineVariant.withOpacity(0.7)),
    ]);
  }
}

// ---------- Post a request ----------
class NewRequestScreen extends StatefulWidget {
  const NewRequestScreen({super.key});

  @override
  State<NewRequestScreen> createState() => _NewRequestScreenState();
}

class _NewRequestScreenState extends State<NewRequestScreen> {
  final titleCtrl = TextEditingController();
  final detailsCtrl = TextEditingController();
  final budgetCtrl = TextEditingController();
  var allCats = <Map<String, dynamic>>[];
  var leaves = <Map<String, dynamic>>[];
  var locs = <Map<String, dynamic>>[];
  String? catId, locId;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    titleCtrl.dispose();
    detailsCtrl.dispose();
    budgetCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final c = await _cats();
      final l =
          await supabase.from('locations').select('id, name').eq('is_active', true);
      final parents = c.map((e) => e['parent_id']).toSet();
      if (!mounted) return;
      setState(() {
        allCats = c;
        leaves = c.where((e) => !parents.contains(e['id'])).toList();
        locs = List<Map<String, dynamic>>.from(l);
      });
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load the form. Try again.');
    }
  }

  Future<void> submit() async {
    final title = titleCtrl.text.trim();
    if (title.length < 3) {
      setState(() => error = 'Please write what you need.');
      return;
    }
    if (catId == null) {
      setState(() => error =
          'Please choose a category, so the right sellers are told.');
      return;
    }
    final budgetText = budgetCtrl.text.trim();
    final budget = budgetText.isEmpty ? null : num.tryParse(budgetText);
    if (budgetText.isNotEmpty && budget == null) {
      setState(() => error = 'The budget must be a number.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final details = detailsCtrl.text.trim();
      await supabase.from('buyer_requests').insert({
        'category_id': catId,
        'title': title,
        if (details.isNotEmpty) 'details': details,
        if (budget != null) 'budget': budget,
        if (locId != null) 'location_id': locId,
      });
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = 'Could not post your request. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    String locName() {
      for (final x in locs) {
        if (x['id'] == locId) return '${x['name']}';
      }
      return 'Any area';
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Request an item')),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: busy ? null : submit,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(busy ? 'Posting...' : 'Post request',
                  style: const TextStyle(fontSize: 16)),
            ),
          ),
        ),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(
            'Tell sellers what you need. Every seller in that category is told, and they send you offers. You choose who to chat with.',
            style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
        const SizedBox(height: 16),
        TextField(
          controller: titleCtrl,
          maxLength: 120,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
              labelText: 'What do you need?',
              hintText: 'e.g. iPhone 12, good condition',
              border: OutlineInputBorder()),
        ),
        const SizedBox(height: 4),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(LucideIcons.tags, color: cs.primary),
          title: const Text('Category'),
          subtitle: Text(catId == null
              ? 'Choose a category'
              : _catLabel(allCats, catId)),
          trailing: const Icon(LucideIcons.chevronRight),
          onTap: () async {
            final v = await _pickOne(context, 'Choose a category', [
              for (final x in leaves)
                MapEntry('${x['id']}', _catLabel(allCats, x['id'])),
            ]);
            if (v != null) setState(() => catId = v);
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(LucideIcons.mapPin, color: Colors.red),
          title: const Text('Area (optional)'),
          subtitle: Text(locName()),
          trailing: const Icon(LucideIcons.chevronRight),
          onTap: () async {
            final v = await _pickOne(context, 'Choose an area', [
              for (final x in locs) MapEntry('${x['id']}', '${x['name']}'),
            ]);
            if (v != null) setState(() => locId = v);
          },
        ),
        const SizedBox(height: 8),
        TextField(
          controller: budgetCtrl,
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
              labelText: 'Budget (optional)',
              prefixText: 'ZMW ',
              border: OutlineInputBorder()),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: detailsCtrl,
          maxLines: 4,
          maxLength: 1000,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
              labelText: 'Details (optional)',
              alignLabelWithHint: true,
              border: OutlineInputBorder()),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(error!, style: TextStyle(color: cs.error)),
          ),
      ]),
    );
  }
}

// ---------- One request: buyer sees offers, sellers send an offer ----------
class BuyerRequestScreen extends StatefulWidget {
  final String requestId;
  const BuyerRequestScreen({super.key, required this.requestId});

  @override
  State<BuyerRequestScreen> createState() => _BuyerRequestScreenState();
}

class _BuyerRequestScreenState extends State<BuyerRequestScreen> {
  Map<String, dynamic>? req;
  Map<String, dynamic>? buyer;
  var cats = <Map<String, dynamic>>[];
  var offers = <Map<String, dynamic>>[];
  var sellers = <String, Map<String, dynamic>>{};
  var listings = <String, Map<String, dynamic>>{};
  String areaName = '';
  bool loading = true, failed = false, iOffered = false, busy = false;

  String get me => supabase.auth.currentUser!.id;
  bool get mine => req?['buyer_id'] == me;
  bool get open => req?['status'] == 'open';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final r = await supabase
          .from('buyer_requests')
          .select('*')
          .eq('id', widget.requestId)
          .maybeSingle();
      if (r == null) throw 'missing';
      final c = await _cats();
      Map<String, dynamic>? b;
      try {
        b = await supabase
            .from('profiles')
            .select('id, full_name, business_name, avatar_path')
            .eq('id', r['buyer_id'])
            .maybeSingle();
      } catch (_) {}
      var area = '';
      if (r['location_id'] != null) {
        try {
          final l = await supabase
              .from('locations')
              .select('name')
              .eq('id', r['location_id'])
              .maybeSingle();
          area = '${l?['name'] ?? ''}';
        } catch (_) {}
      }
      var off = <Map<String, dynamic>>[];
      final sel = <String, Map<String, dynamic>>{};
      final lst = <String, Map<String, dynamic>>{};
      var offered = false;
      if (r['buyer_id'] == me) {
        final o = await supabase
            .from('request_offers')
            .select('id, seller_id, listing_id, message, created_at')
            .eq('request_id', widget.requestId)
            .order('created_at', ascending: true);
        off = List<Map<String, dynamic>>.from(o);
        final sIds = off.map((e) => e['seller_id']).toSet().toList();
        final lIds = off.map((e) => e['listing_id']).toSet().toList();
        if (sIds.isNotEmpty) {
          final sr = await supabase
              .from('profiles')
              .select('id, full_name, business_name, avatar_path')
              .inFilter('id', sIds);
          for (final x in (sr as List)) {
            sel['${x['id']}'] = Map<String, dynamic>.from(x as Map);
          }
        }
        if (lIds.isNotEmpty) {
          final lr = await supabase
              .from('listings')
              .select('id, title, price')
              .inFilter('id', lIds);
          for (final x in (lr as List)) {
            lst['${x['id']}'] = Map<String, dynamic>.from(x as Map);
          }
        }
      } else {
        final mineOffer = await supabase
            .from('request_offers')
            .select('id')
            .eq('request_id', widget.requestId)
            .eq('seller_id', me)
            .maybeSingle();
        offered = mineOffer != null;
      }
      if (!mounted) return;
      setState(() {
        req = Map<String, dynamic>.from(r);
        buyer = b;
        cats = c;
        areaName = area;
        offers = off;
        sellers = sel;
        listings = lst;
        iOffered = offered;
        loading = false;
        failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        failed = true;
      });
    }
  }

  Future<void> closeRequest() async {
    setState(() => busy = true);
    try {
      await supabase
          .from('buyer_requests')
          .update({'status': 'closed'}).eq('id', widget.requestId);
      await load();
    } catch (_) {
      if (mounted) _snack(context, 'Could not close the request.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> sendOffer() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: _OfferSheet(
            requestId: widget.requestId,
            categoryId: req?['category_id'] as String?),
      ),
    );
    if (ok == true) {
      if (mounted) _snack(context, 'Offer sent. The buyer has been told.');
      load();
    }
  }

  Future<void> chatWith(Map<String, dynamic> o) async {
    final name = _nameOf(sellers['${o['seller_id']}'], fallback: 'Seller');
    try {
      final id = await supabase
          .rpc('start_conversation', params: {'p_listing_id': o['listing_id']});
      if (!mounted) return;
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) =>
                  ChatScreen(conversationId: id as String, title: name)));
    } catch (_) {
      if (mounted) _snack(context, 'Could not start the chat. Try again.');
    }
  }

  Widget chip(ColorScheme cs, IconData icon, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: cs.primaryContainer.withOpacity(0.5),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: cs.primary),
          const SizedBox(width: 5),
          Text(text, style: const TextStyle(fontSize: 13)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget body;
    if (loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (failed || req == null) {
      body = const Center(
          child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('This request is not available.',
                  textAlign: TextAlign.center)));
    } else {
      final r = req!;
      final av = (buyer?['avatar_path'] as String?) ?? '';
      final budget = _money(r['budget']);
      final cat = _catLabel(cats, r['category_id']);
      final details = (r['details'] as String?)?.trim() ?? '';
      body = ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          GestureDetector(
            onTap: () => openProfile(context, r['buyer_id'] as String?),
            child: CircleAvatar(
              radius: 22,
              backgroundColor: cs.primaryContainer,
              backgroundImage: av.isEmpty
                  ? null
                  : NetworkImage(
                      supabase.storage.from('avatars').getPublicUrl(av)),
              child: av.isEmpty ? Icon(LucideIcons.userRound, color: cs.primary) : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_nameOf(buyer, fallback: 'Buyer'),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
              Text('is looking for \u2022 ${_ago(r['created_at'] as String?)}',
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Text('${r['title']}',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (budget.isNotEmpty) chip(cs, LucideIcons.banknote, 'Budget $budget'),
          if (cat.isNotEmpty) chip(cs, LucideIcons.tags, cat),
          if (areaName.isNotEmpty) chip(cs, LucideIcons.mapPin, areaName),
          if (!open) chip(cs, LucideIcons.lockKeyhole, 'Closed'),
        ]),
        if (details.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(details, style: const TextStyle(fontSize: 15, height: 1.4)),
        ],
        const SizedBox(height: 18),
        Divider(color: cs.outlineVariant),
        const SizedBox(height: 8),
        if (mine) ...[
          Text('Offers (${offers.length})',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (offers.isEmpty)
            Text(
                'No offers yet. Sellers in this category have been told. They will appear here.',
                style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
          for (final o in offers) offerCard(cs, o),
          if (open) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: busy ? null : closeRequest,
              icon: const Icon(LucideIcons.circleCheck),
              label: const Text('I found it. Close request'),
            ),
          ],
        ] else if (!open)
          Text('This request is closed.',
              style: TextStyle(color: cs.onSurfaceVariant))
        else if (iOffered)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.10),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              Icon(LucideIcons.circleCheck, color: context.sv.success),
              SizedBox(width: 10),
              Expanded(
                  child: Text(
                      'You sent an offer. The buyer will chat with you if they choose it.')),
            ]),
          )
        else
          FilledButton.icon(
            onPressed: sendOffer,
            icon: const Icon(LucideIcons.tag),
            label: const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('I can sell this', style: TextStyle(fontSize: 16)),
            ),
          ),
      ]);
    }
    return Scaffold(appBar: AppBar(title: const Text('Request')), body: body);
  }

  Widget offerCard(ColorScheme cs, Map<String, dynamic> o) {
    final s = sellers['${o['seller_id']}'];
    final l = listings['${o['listing_id']}'];
    final av = (s?['avatar_path'] as String?) ?? '';
    final msg = (o['message'] as String?)?.trim() ?? '';
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withOpacity(0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant.withOpacity(0.6), width: 0.6),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          GestureDetector(
            onTap: () => openProfile(context, o['seller_id'] as String?),
            child: CircleAvatar(
              radius: 18,
              backgroundColor: cs.primaryContainer,
              backgroundImage: av.isEmpty
                  ? null
                  : NetworkImage(
                      supabase.storage.from('avatars').getPublicUrl(av)),
              child: av.isEmpty
                  ? Icon(LucideIcons.userRound, size: 18, color: cs.primary)
                  : null,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_nameOf(s, fallback: 'Seller'),
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          Text(_ago(o['created_at'] as String?),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        ]),
        const SizedBox(height: 8),
        Text('${l?['title'] ?? 'Listing'}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        if (_money(l?['price']).isNotEmpty)
          Text(_money(l?['price']),
              style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary)),
        if (msg.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(msg, style: const TextStyle(height: 1.35)),
        ],
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => ListingDetailScreen(
                          listingId: '${o['listing_id']}'))),
              child: const Text('View listing'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: () => chatWith(o),
              child: const Text('Chat with seller'),
            ),
          ),
        ]),
      ]),
    );
  }
}

// ---------- Seller picks one of their listings to offer ----------
class _OfferSheet extends StatefulWidget {
  final String requestId;
  final String? categoryId;
  const _OfferSheet({required this.requestId, required this.categoryId});

  @override
  State<_OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends State<_OfferSheet> {
  var mine = <Map<String, dynamic>>[];
  final msgCtrl = TextEditingController();
  String? selected;
  bool loading = true, busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    msgCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final rows = await supabase
          .from('listings')
          .select('id, title, price, category_id')
          .eq('seller_id', supabase.auth.currentUser!.id)
          .eq('status', 'active')
          .order('created_at', ascending: false)
          .limit(50);
      final list = List<Map<String, dynamic>>.from(rows);
      list.sort((a, b) {
        final am = a['category_id'] == widget.categoryId ? 0 : 1;
        final bm = b['category_id'] == widget.categoryId ? 0 : 1;
        return am.compareTo(bm);
      });
      if (!mounted) return;
      setState(() {
        mine = list;
        selected = list.isEmpty ? null : list.first['id'] as String;
        loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = 'Could not load your listings.';
      });
    }
  }

  Future<void> send() async {
    if (selected == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final m = msgCtrl.text.trim();
      await supabase.from('request_offers').insert({
        'request_id': widget.requestId,
        'listing_id': selected,
        if (m.isNotEmpty) 'message': m,
      });
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = '$e'.contains('duplicate')
            ? 'You already sent an offer for this request.'
            : 'Could not send your offer. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final h = MediaQuery.of(context).size.height;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: h * 0.8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: loading
              ? const SizedBox(
                  height: 120,
                  child: Center(child: CircularProgressIndicator()))
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Send an offer',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(height: 8),
                  if (mine.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                          'You have no active listings. Post the product first, then come back and send it as an offer.',
                          style: TextStyle(
                              color: cs.onSurfaceVariant, height: 1.4)),
                    )
                  else ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Choose the listing to offer',
                          style: TextStyle(color: cs.onSurfaceVariant)),
                    ),
                    Flexible(
                      child: ListView(shrinkWrap: true, children: [
                        for (final l in mine)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('${l['title']}',
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(_money(l['price'])),
                            trailing: selected == l['id']
                                ? Icon(LucideIcons.circleCheck, color: cs.primary)
                                : const Icon(LucideIcons.circle),
                            onTap: () =>
                                setState(() => selected = l['id'] as String),
                          ),
                      ]),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: msgCtrl,
                      maxLength: 300,
                      maxLines: 2,
                      decoration: const InputDecoration(
                          labelText: 'Message to the buyer (optional)',
                          border: OutlineInputBorder()),
                    ),
                  ],
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(error!, style: TextStyle(color: cs.error)),
                    ),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: (busy || mine.isEmpty) ? null : send,
                      child: Text(busy ? 'Sending...' : 'Send offer'),
                    ),
                  ),
                ]),
        ),
      ),
    );
  }
}

// ---------- List of requests ----------
class WantedScreen extends StatefulWidget {
  /// true = only my own requests (open and closed).
  final bool mine;
  const WantedScreen({super.key, this.mine = false});

  @override
  State<WantedScreen> createState() => _WantedScreenState();
}

class _WantedScreenState extends State<WantedScreen> {
  var items = <Map<String, dynamic>>[];
  var cats = <Map<String, dynamic>>[];
  bool loading = true, failed = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      var q = supabase
          .from('buyer_requests')
          .select('id, title, budget, category_id, created_at, status');
      final rows = widget.mine
          ? await q
              .eq('buyer_id', supabase.auth.currentUser!.id)
              .order('created_at', ascending: false)
              .limit(100)
          : await q
              .eq('status', 'open')
              .order('created_at', ascending: false)
              .limit(100);
      final c = await _cats();
      if (!mounted) return;
      setState(() {
        items = List<Map<String, dynamic>>.from(rows);
        cats = c;
        loading = false;
        failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget body;
    if (loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (failed) {
      body = const Center(
          child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('Requests are not switched on yet.',
                  textAlign: TextAlign.center)));
    } else if (items.isEmpty) {
      body = ListView(children: [
        const SizedBox(height: 120),
        Center(
            child: Text(widget.mine
                ? 'You have not requested anything yet.'
                : 'No open requests right now.')),
      ]);
    } else {
      body = ListView.separated(
        itemCount: items.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final r = items[i];
          final budget = _money(r['budget']);
          final cat = _catLabel(cats, r['category_id']);
          final closed = r['status'] == 'closed';
          return ListTile(
            title: Text('${r['title']}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
                [
                  if (budget.isNotEmpty) 'Budget $budget',
                  if (cat.isNotEmpty) cat,
                  if (closed) 'Closed',
                ].join(' \u2022 '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            trailing: Text(_ago(r['created_at'] as String?),
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            onTap: () async {
              await Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) =>
                          BuyerRequestScreen(requestId: r['id'] as String)));
              load();
            },
          );
        },
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.mine ? 'My requests' : 'Wanted')),
      floatingActionButton: widget.mine || failed
          ? null
          : FloatingActionButton.extended(
              onPressed: () async {
                final ok = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const NewRequestScreen()));
                if (ok == true) load();
              },
              icon: const Icon(LucideIcons.plus),
              label: const Text('Request'),
            ),
      body: RefreshIndicator(onRefresh: load, child: body),
    );
  }
}
