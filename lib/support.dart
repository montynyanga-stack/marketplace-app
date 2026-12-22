import 'dart:async';
import 'design.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

String _when(String? iso) {
  if (iso == null) return '';
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return '';
  final now = DateTime.now();
  final hm =
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  if (d.year == now.year && d.month == now.month && d.day == now.day) {
    return hm;
  }
  return '${d.day} ${_months[d.month - 1]}, $hm';
}

/// Customer care chat. With no userId it is the signed-in person's own chat
/// with Savanna Support. With a userId (admins only) it is the owner replying
/// to that customer.
class SupportScreen extends StatefulWidget {
  final String? userId;
  final String? title;
  const SupportScreen({super.key, this.userId, this.title});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  final ctrl = TextEditingController();
  var msgs = <Map<String, dynamic>>[];
  bool loading = true, sending = false, failed = false;
  Timer? timer;

  bool get admin => widget.userId != null;
  String get threadUser => widget.userId ?? supabase.auth.currentUser!.id;

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 5), (_) => load(quiet: true));
  }

  @override
  void dispose() {
    timer?.cancel();
    ctrl.dispose();
    super.dispose();
  }

  Future<void> load({bool quiet = false}) async {
    try {
      final rows = await supabase
          .from('support_messages')
          .select('id, body, from_admin, created_at')
          .eq('user_id', threadUser)
          .order('created_at', ascending: true)
          .limit(300);
      if (!mounted) return;
      setState(() {
        msgs = List<Map<String, dynamic>>.from(rows);
        loading = false;
        failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        if (!quiet) failed = true;
      });
    }
  }

  Future<void> send() async {
    final t = ctrl.text.trim();
    if (t.isEmpty || sending) return;
    setState(() => sending = true);
    ctrl.clear();
    try {
      await supabase.from('support_messages').insert({
        'user_id': threadUser,
        'body': t,
        if (admin) 'from_admin': true,
      });
      await load(quiet: true);
    } catch (_) {
      ctrl.text = t;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not send. Please try again.')));
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Widget bubble(ColorScheme cs, String text, String time, bool mine) {
    final w = MediaQuery.of(context).size.width * 0.78;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: w),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(13, 9, 13, 7),
          decoration: BoxDecoration(
            color: mine ? cs.primary : cs.surfaceContainerHigh,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(mine ? 16 : 4),
              bottomRight: Radius.circular(mine ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(text,
                    style: TextStyle(
                        fontSize: 15,
                        height: 1.3,
                        color: mine ? cs.onPrimary : cs.onSurface)),
              ),
              if (time.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(time,
                    style: TextStyle(
                        fontSize: 11,
                        color: (mine ? cs.onPrimary : cs.onSurface)
                            .withOpacity(0.65))),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final list = msgs.reversed.toList();
    Widget body;
    if (loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (failed && msgs.isEmpty) {
      body = const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text('Support chat is not switched on yet.',
              textAlign: TextAlign.center),
        ),
      );
    } else {
      body = ListView.builder(
        reverse: true,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        itemCount: list.length + (admin ? 0 : 1),
        itemBuilder: (_, i) {
          if (!admin && i == list.length) {
            return bubble(
                cs,
                'Hi! Tell us what went wrong or what you need help with. '
                'We read every message and reply here.',
                '',
                false);
          }
          final m = list[i];
          final fromAdmin = m['from_admin'] == true;
          return bubble(cs, m['body'] as String,
              _when(m['created_at'] as String?), admin ? fromAdmin : !fromAdmin);
        },
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(widget.title ?? 'Support')),
      body: Column(children: [
        Expanded(child: body),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: ctrl,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: admin ? 'Reply...' : 'Write your message...',
                    counterText: '',
                    isDense: true,
                    filled: true,
                    fillColor: cs.primaryContainer.withOpacity(0.4),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 11),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                onPressed: sending ? null : send,
                icon: const Icon(LucideIcons.send, size: 20),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Owner view: every customer who has written to Support, newest first.
class SupportInboxScreen extends StatefulWidget {
  const SupportInboxScreen({super.key});

  @override
  State<SupportInboxScreen> createState() => _SupportInboxScreenState();
}

class _SupportInboxScreenState extends State<SupportInboxScreen> {
  var threads = <Map<String, dynamic>>[];
  bool loading = true, failed = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final rows = await supabase.rpc('support_threads');
      if (!mounted) return;
      setState(() {
        threads = List<Map<String, dynamic>>.from(rows as List);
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
              child: Text('Could not load the support inbox.',
                  textAlign: TextAlign.center)));
    } else if (threads.isEmpty) {
      body = ListView(children: const [
        SizedBox(height: 80),
        SvEmptyState(
            icon: LucideIcons.headset, title: 'No support messages yet.'),
      ]);
    } else {
      body = ListView.separated(
        itemCount: threads.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (_, i) {
          final t = threads[i];
          final name = (t['name'] as String?) ?? 'Customer';
          final needsReply = t['last_from_admin'] != true;
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: cs.primaryContainer,
              child: Text(name.isEmpty ? '?' : name[0].toUpperCase()),
            ),
            title: Text(name,
                style: TextStyle(
                    fontWeight: needsReply ? FontWeight.w800 : FontWeight.w500)),
            subtitle: Text((t['last_body'] as String?) ?? '',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(_when(t['last_at'] as String?),
                    style: const TextStyle(fontSize: 12)),
                if (needsReply)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                        color: cs.primary, shape: BoxShape.circle),
                  ),
              ],
            ),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SupportScreen(
                      userId: t['thread_user'] as String, title: name),
                ),
              );
              load();
            },
          );
        },
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Support inbox')),
      body: RefreshIndicator(onRefresh: load, child: body),
    );
  }
}
