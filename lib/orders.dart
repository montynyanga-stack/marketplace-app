import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'chat.dart';
import 'chat_view.dart';
import 'common.dart';
import 'design.dart';
import 'feed_post.dart' show shortAgo;
import 'hire_rider.dart';

// ------------------------------------------------------------ helpers

String orderStatusLabel(String s) {
  switch (s) {
    case 'requested':
      return 'Waiting for seller';
    case 'accepted':
      return 'Accepted';
    case 'dispatched':
      return 'On the way';
    case 'paid':
      return 'Paid, awaiting receipt';
    case 'completed':
      return 'Completed';
    case 'declined':
      return 'Declined';
    case 'cancelled':
      return 'Cancelled';
    case 'disputed':
      return 'In dispute';
    default:
      return s;
  }
}

Color orderStatusColor(BuildContext context, String s) {
  final c = context.sv;
  switch (s) {
    case 'completed':
      return c.success;
    case 'declined':
    case 'cancelled':
    case 'disputed':
      return c.error;
    case 'requested':
      return c.warning;
    default:
      return c.info;
  }
}

String orderError(Object e) {
  final s = e.toString();
  if (s.contains('login')) return 'Please log in first.';
  if (s.contains('own_listing')) return "You can't order your own listing.";
  if (s.contains('ask_price')) {
    return 'This item has no price yet. Message the seller to agree a price.';
  }
  if (s.contains('already_ordered')) {
    return 'You already have an open order for this item.';
  }
  if (s.contains('no_listing')) return 'This listing is no longer available.';
  if (s.contains('dispute_reason')) {
    return 'Please explain the problem (at least 5 characters).';
  }
  if (s.contains('address')) return 'Enter a full delivery address.';
  if (s.contains('not_allowed')) {
    return 'That step is not available right now. Pull to refresh.';
  }
  return 'Something went wrong. Please try again.';
}

String _money(Map<String, dynamic> o, [num? amount]) {
  final p = amount ?? (o['price'] as num);
  final s = p == p.roundToDouble() ? p.toStringAsFixed(0) : p.toStringAsFixed(2);
  return '${o['currency_code'] ?? 'ZMW'} $s';
}

Widget _statusPill(BuildContext context, String status) {
  final col = orderStatusColor(context, status);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: col.withOpacity(0.12),
      borderRadius: BorderRadius.circular(Rd.chip),
    ),
    child: Text(orderStatusLabel(status),
        style: SvText.meta.copyWith(color: col, fontWeight: FontWeight.w700)),
  );
}

// ------------------------------------------------------------ request

class OrderRequestScreen extends StatefulWidget {
  final Map<String, dynamic> listing;
  const OrderRequestScreen({super.key, required this.listing});
  @override
  State<OrderRequestScreen> createState() => _OrderRequestScreenState();
}

class _OrderRequestScreenState extends State<OrderRequestScreen> {
  final address = TextEditingController();
  final note = TextEditingController();
  int qty = 1;
  bool busy = false;

  @override
  void dispose() {
    address.dispose();
    note.dispose();
    super.dispose();
  }

  void say(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m)));

  Future<void> submit() async {
    if (address.text.trim().length < 5) {
      say('Enter a full delivery address.');
      return;
    }
    setState(() => busy = true);
    try {
      final id = await supabase.rpc('place_order', params: {
        'p_listing': widget.listing['id'],
        'p_qty': qty,
        'p_address': address.text.trim(),
        'p_note': note.text.trim().isEmpty ? null : note.text.trim(),
      });
      if (!mounted) return;
      Navigator.pushReplacement(
          context,
          MaterialPageRoute(
              builder: (_) => OrderDetailScreen(orderId: '$id')));
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        say(orderError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sv;
    final l = widget.listing;
    final price = (l['price'] as num?) ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Order with safe delivery')),
      body: ListView(
        padding: const EdgeInsets.all(Sp.page),
        children: [
          SvCard(
            child: Row(children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${l['title']}',
                          style: SvText.cardTitle
                              .copyWith(color: c.textPrimary)),
                      const SizedBox(height: Sp.x4),
                      Text(priceText(l),
                          style: SvText.price.copyWith(color: c.textPrimary)),
                    ]),
              ),
            ]),
          ),
          const SizedBox(height: Sp.x12),
          SvCard(
            child: Row(children: [
              Expanded(
                  child: Text('Quantity',
                      style: SvText.cardTitle.copyWith(color: c.textPrimary))),
              SvIconButton(
                  icon: LucideIcons.minus,
                  tooltip: 'Less',
                  onPressed: qty > 1 ? () => setState(() => qty--) : null),
              SizedBox(
                  width: 36,
                  child: Text('$qty',
                      textAlign: TextAlign.center,
                      style: SvText.sectionTitle
                          .copyWith(color: c.textPrimary))),
              SvIconButton(
                  icon: LucideIcons.plus,
                  tooltip: 'More',
                  onPressed: qty < 99 ? () => setState(() => qty++) : null),
            ]),
          ),
          const SizedBox(height: Sp.x12),
          TextField(
            controller: address,
            maxLength: 300,
            minLines: 2,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Delivery address',
              hintText: 'Area, street, landmark, phone number',
            ),
          ),
          const SizedBox(height: Sp.x8),
          TextField(
            controller: note,
            maxLength: 300,
            minLines: 1,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Note to seller (optional)',
            ),
          ),
          const SizedBox(height: Sp.x12),
          SvCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(LucideIcons.shieldCheck, size: 20, color: c.success),
                    const SizedBox(width: Sp.x8),
                    Text('How you stay safe',
                        style: SvText.cardTitle
                            .copyWith(color: c.textPrimary)),
                  ]),
                  const SizedBox(height: Sp.x8),
                  Text(
                      'Do not send money in advance. Pay the seller only when the rider arrives with the product. The seller confirms the money, the rider hands over the package, then you confirm you received it.',
                      style: SvText.body.copyWith(color: c.textSecondary)),
                ]),
          ),
          const SizedBox(height: Sp.x12),
          Text('Payment', style: SvText.cardTitle.copyWith(color: c.textPrimary)),
          const SizedBox(height: Sp.x8),
          SvCard(
            child: Row(children: [
              Icon(LucideIcons.circleCheck, size: 20, color: c.brandPrimary),
              const SizedBox(width: Sp.x12),
              Expanded(
                  child: Text('Pay seller directly when the rider arrives',
                      style: SvText.body.copyWith(color: c.textPrimary))),
            ]),
          ),
          const SizedBox(height: Sp.x8),
          Opacity(
            opacity: 0.55,
            child: SvCard(
              child: Row(children: [
                Icon(LucideIcons.smartphone, size: 20, color: c.textMuted),
                const SizedBox(width: Sp.x12),
                Expanded(
                    child: Text('Pay in app with mobile money (coming soon)',
                        style: SvText.body.copyWith(color: c.textPrimary))),
              ]),
            ),
          ),
          const SizedBox(height: Sp.x24),
          FilledButton(
            onPressed: busy ? null : submit,
            child: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Text(price == 0
                    ? 'Send order request'
                    : 'Send order request (${_money(l, price * qty)})'),
          ),
          const SizedBox(height: Sp.x8),
          Text('You pay nothing now. The seller must accept first.',
              textAlign: TextAlign.center,
              style: SvText.meta.copyWith(color: c.textMuted)),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------ my orders

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});
  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  List<Map<String, dynamic>> rows = [];
  Map<String, String> names = {};
  bool loading = true;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final me = supabase.auth.currentUser!.id;
      final data = await supabase
          .from('orders')
          .select()
          .or('buyer_id.eq.$me,seller_id.eq.$me')
          .order('created_at', ascending: false)
          .limit(100);
      final list = List<Map<String, dynamic>>.from(data);
      final ids = <String>{
        for (final o in list) o['buyer_id'] as String,
        for (final o in list) o['seller_id'] as String,
      };
      final n = await loadNames(ids);
      if (!mounted) return;
      setState(() {
        rows = list;
        names = n;
        loading = false;
        failed = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  Widget list(bool buying) {
    final me = supabase.auth.currentUser!.id;
    final mine =
        rows.where((o) => o[buying ? 'buyer_id' : 'seller_id'] == me).toList();
    final c = context.sv;
    if (mine.isEmpty) {
      return ListView(children: [
        const SizedBox(height: 60),
        SvEmptyState(
          icon: LucideIcons.package,
          title: buying ? 'No orders yet' : 'No orders to fulfil',
          message: buying
              ? 'Tap "Order with safe delivery" on any listing to start.'
              : 'When a buyer orders your product it will show here.',
        ),
      ]);
    }
    return ListView.separated(
      padding: const EdgeInsets.all(Sp.page),
      itemCount: mine.length,
      separatorBuilder: (_, __) => const SizedBox(height: Sp.x8),
      itemBuilder: (_, i) {
        final o = mine[i];
        final other = names[o[buying ? 'seller_id' : 'buyer_id']] ?? 'User';
        return SvCard(
          onTap: () async {
            await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => OrderDetailScreen(orderId: '${o['id']}')));
            load();
          },
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                      child: Text('${o['title']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SvText.cardTitle
                              .copyWith(color: c.textPrimary))),
                  const SizedBox(width: Sp.x8),
                  _statusPill(context, '${o['status']}'),
                ]),
                const SizedBox(height: Sp.x4),
                Text(
                    '${o['quantity']} x ${_money(o)}  ·  ${buying ? 'Seller' : 'Buyer'}: $other',
                    style: SvText.meta.copyWith(color: c.textSecondary)),
                const SizedBox(height: Sp.x4),
                Text(shortAgo(o['created_at'] as String?),
                    style: SvText.meta.copyWith(color: c.textMuted)),
              ]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My orders'),
          bottom: const TabBar(tabs: [Tab(text: 'Buying'), Tab(text: 'Selling')]),
        ),
        body: loading
            ? const Center(child: CircularProgressIndicator())
            : failed
                ? SvEmptyState(
                    icon: LucideIcons.circleAlert,
                    title: 'Could not load orders',
                    message:
                        'If this keeps happening, the orders setup may not be finished yet.',
                    actionLabel: 'Try again',
                    onAction: () {
                      setState(() => loading = true);
                      load();
                    })
                : TabBarView(children: [
                    RefreshIndicator(onRefresh: load, child: list(true)),
                    RefreshIndicator(onRefresh: load, child: list(false)),
                  ]),
      ),
    );
  }
}

// ------------------------------------------------------------ detail

class OrderDetailScreen extends StatefulWidget {
  final String orderId;
  const OrderDetailScreen({super.key, required this.orderId});
  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  Map<String, dynamic>? order;
  List<Map<String, dynamic>> events = [];
  Map<String, String> names = {};
  bool loading = true;
  bool busy = false;

  String get me => supabase.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    load();
  }

  void say(String m) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(m)));

  Future<void> load() async {
    try {
      final o = await supabase
          .from('orders')
          .select()
          .eq('id', widget.orderId)
          .maybeSingle();
      final ev = await supabase
          .from('order_events')
          .select()
          .eq('order_id', widget.orderId)
          .order('created_at')
          .order('id');
      Map<String, String> n = {};
      if (o != null) {
        n = await loadNames([o['buyer_id'] as String, o['seller_id'] as String]);
      }
      if (!mounted) return;
      setState(() {
        order = o;
        events = List<Map<String, dynamic>>.from(ev);
        names = n;
        loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> act(String action, {String? note}) async {
    setState(() => busy = true);
    try {
      await supabase.rpc('order_action', params: {
        'p_order': widget.orderId,
        'p_action': action,
        'p_note': note,
      });
      await load();
    } catch (e) {
      if (mounted) say(orderError(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<bool> confirm(String title, String message, String yes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Not yet')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> dispute() async {
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Report a problem'),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          maxLength: 300,
          decoration: const InputDecoration(
              hintText: 'What went wrong? The Savanna team will review it.'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Send')),
        ],
      ),
    );
    if (reason == null) return;
    if (reason.length < 5) {
      say('Please explain the problem (at least 5 characters).');
      return;
    }
    await act('dispute', note: reason);
  }

  Future<void> messageSeller() async {
    final lid = order?['listing_id'];
    if (lid == null) return;
    try {
      final id = await supabase
          .rpc('start_conversation', params: {'p_listing_id': lid});
      if (!mounted) return;
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => ChatScreen(
                  conversationId: id as String,
                  title: names[order!['seller_id']] ?? 'Seller')));
    } catch (_) {
      if (mounted) say("Couldn't open the chat.");
    }
  }

  Widget action(String label, VoidCallback onTap,
      {bool primary = true, Color? color}) {
    final child = Text(label);
    return SizedBox(
      width: double.infinity,
      child: primary
          ? FilledButton(
              style: color == null
                  ? null
                  : FilledButton.styleFrom(backgroundColor: color),
              onPressed: busy ? null : onTap,
              child: child)
          : OutlinedButton(
              style: color == null
                  ? null
                  : OutlinedButton.styleFrom(foregroundColor: color),
              onPressed: busy ? null : onTap,
              child: child),
    );
  }

  List<Widget> buttons(Map<String, dynamic> o, bool isBuyer, bool isSeller) {
    final s = o['status'] as String;
    final out = <Widget>[];
    void add(Widget w) {
      if (out.isNotEmpty) out.add(const SizedBox(height: Sp.x8));
      out.add(w);
    }

    if (isSeller) {
      if (s == 'requested') {
        add(action('Accept order', () => act('accept')));
        add(action('Decline', () => act('decline'), primary: false));
      } else if (s == 'accepted') {
        add(action('I gave it to the rider', () => act('dispatch')));
        add(action('Cancel order', () async {
          if (await confirm('Cancel this order?',
              'The buyer will be told.', 'Cancel order')) {
            act('cancel');
          }
        }, primary: false));
      } else if (s == 'dispatched') {
        add(action('Buyer paid me', () async {
          if (await confirm(
              'Did the money arrive?',
              'Only confirm after you have received the full amount. The rider will then hand over the package.',
              'Yes, I got it')) {
            act('confirm_paid');
          }
        }));
      }
    }
    if (isBuyer) {
      if (s == 'requested' || s == 'accepted') {
        add(action('Cancel order', () async {
          if (await confirm('Cancel this order?',
              'The seller will be told.', 'Cancel order')) {
            act('cancel');
          }
        }, primary: false));
      } else if (s == 'paid') {
        add(action('I received my package', () async {
          if (await confirm(
              'Did you receive it?',
              'Confirm only when the package is in your hands and as described.',
              'Yes, received')) {
            act('confirm_received');
          }
        }));
      }
    }
    if ((isBuyer || isSeller) &&
        (s == 'accepted' || s == 'dispatched' || s == 'paid')) {
      add(action('Report a problem', dispute,
          primary: false, color: context.sv.error));
    }
    return out;
  }

  String tip(Map<String, dynamic> o, bool isBuyer) {
    switch (o['status']) {
      case 'requested':
        return isBuyer
            ? 'Wait for the seller to accept. You have paid nothing.'
            : 'Accept only if you can deliver. The buyer pays you when the rider arrives.';
      case 'accepted':
        return isBuyer
            ? 'Do not send money yet. Keep your phone on for the rider.'
            : 'Hand the package to a rider, then tap "I gave it to the rider".';
      case 'dispatched':
        return isBuyer
            ? 'Pay the seller only when the rider is with you and the package matches the listing.'
            : 'When the buyer pays, confirm it here so the rider can release the package.';
      case 'paid':
        return isBuyer
            ? 'Check the package, then confirm you received it.'
            : 'Waiting for the buyer to confirm receipt.';
      case 'disputed':
        return 'The Savanna team is reviewing this order. Keep your messages and proof.';
      default:
        return '';
    }
  }

  String eventText(Map<String, dynamic> e) {
    final who = e['actor_id'] == me
        ? 'You'
        : (names['${e['actor_id']}'] ?? 'Someone');
    final to = e['to_status'] as String?;
    final base = to == null
        ? '$who ${e['action']}'
        : '$who: ${orderStatusLabel(to)}';
    final n = (e['note'] as String?)?.trim();
    return (n == null || n.isEmpty) ? base : '$base — $n';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.sv;
    final o = order;
    return Scaffold(
      appBar: AppBar(title: const Text('Order')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : o == null
              ? const SvEmptyState(
                  icon: LucideIcons.package, title: 'Order not found')
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(
                    padding: const EdgeInsets.all(Sp.page),
                    children: [
                      SvCard(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Expanded(
                                    child: Text('${o['title']}',
                                        style: SvText.sectionTitle.copyWith(
                                            color: c.textPrimary))),
                                _statusPill(context, '${o['status']}'),
                              ]),
                              const SizedBox(height: Sp.x8),
                              Text(
                                  '${o['quantity']} x ${_money(o)}  =  ${_money(o, (o['price'] as num) * (o['quantity'] as num))}',
                                  style: SvText.price
                                      .copyWith(color: c.textPrimary)),
                              const SizedBox(height: Sp.x12),
                              _row(c, 'Buyer',
                                  names['${o['buyer_id']}'] ?? 'User'),
                              _row(c, 'Seller',
                                  names['${o['seller_id']}'] ?? 'User'),
                              _row(c, 'Deliver to', '${o['delivery_address']}'),
                              if ((o['note'] as String?)?.isNotEmpty == true)
                                _row(c, 'Note', '${o['note']}'),
                              _row(c, 'Payment',
                                  'Seller directly, when the rider arrives'),
                            ]),
                      ),
                      if (tip(o, o['buyer_id'] == me).isNotEmpty) ...[
                        const SizedBox(height: Sp.x12),
                        SvCard(
                          child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(LucideIcons.shieldCheck,
                                    size: 20, color: c.success),
                                const SizedBox(width: Sp.x12),
                                Expanded(
                                    child: Text(tip(o, o['buyer_id'] == me),
                                        style: SvText.body.copyWith(
                                            color: c.textPrimary))),
                              ]),
                        ),
                      ],
                      const SizedBox(height: Sp.x16),
                      ...buttons(o, o['buyer_id'] == me, o['seller_id'] == me),
                      if (o['buyer_id'] == me && o['listing_id'] != null) ...[
                        const SizedBox(height: Sp.x8),
                        action('Message seller', messageSeller, primary: false),
                      ] else if (o['seller_id'] == me) ...[
                        const SizedBox(height: Sp.x8),
                        Text('Reply to the buyer from Messages.',
                            textAlign: TextAlign.center,
                            style: SvText.meta.copyWith(color: c.textMuted)),
                      ],
                      if (const {'accepted', 'dispatched'}
                          .contains(o['status'])) ...[
                        const SizedBox(height: Sp.x8),
                        const HireRiderButton(),
                      ],
                      const SizedBox(height: Sp.x24),
                      const SvSectionTitle('History'),
                      const SizedBox(height: Sp.x8),
                      if (events.isEmpty)
                        Text('Nothing yet.',
                            style: SvText.body.copyWith(color: c.textMuted)),
                      for (final e in events)
                        Padding(
                          padding: const EdgeInsets.only(bottom: Sp.x8),
                          child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                    child: Text(eventText(e),
                                        style: SvText.body.copyWith(
                                            color: c.textSecondary))),
                                const SizedBox(width: Sp.x8),
                                Text(shortAgo(e['created_at'] as String?),
                                    style: SvText.meta
                                        .copyWith(color: c.textMuted)),
                              ]),
                        ),
                      const SizedBox(height: Sp.x32),
                    ],
                  ),
                ),
    );
  }

  Widget _row(SvColors c, String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: Sp.x4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 86,
              child: Text(k,
                  style: SvText.meta.copyWith(color: c.textMuted))),
          Expanded(
              child: Text(v,
                  style: SvText.body.copyWith(color: c.textPrimary))),
        ]),
      );
}
