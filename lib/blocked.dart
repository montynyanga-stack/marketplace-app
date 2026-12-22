import 'package:flutter/material.dart';
import 'design.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'common.dart';

Future<Set<String>> loadBlockedIds() async {
  try {
    final me = supabase.auth.currentUser?.id;
    if (me == null) return {};
    final rows = await supabase
        .from('blocks')
        .select('blocked_id')
        .eq('blocker_id', me);
    return {for (final r in rows) r['blocked_id'] as String};
  } catch (_) {
    return {};
  }
}

class BlockedScreen extends StatefulWidget {
  const BlockedScreen({super.key});

  @override
  State<BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<BlockedScreen> {
  List<Map<String, dynamic>> people = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final ids = await loadBlockedIds();
      var list = <Map<String, dynamic>>[];
      if (ids.isNotEmpty) {
        final rows = await supabase
            .from('profiles')
            .select('id, full_name')
            .inFilter('id', ids.toList());
        list = List<Map<String, dynamic>>.from(rows);
      }
      if (mounted) {
        setState(() {
          people = list;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Could not load blocked sellers.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> unblock(String id) async {
    try {
      await supabase
          .from('blocks')
          .delete()
          .eq('blocker_id', supabase.auth.currentUser!.id)
          .eq('blocked_id', id);
      await load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not unblock. Try again.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked sellers')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? SvEmptyState(icon: LucideIcons.circleAlert, title: error!)
              : people.isEmpty
                  ? const SvEmptyState(
                      icon: LucideIcons.ban,
                      title: 'You have not blocked anyone.')
                  : ListView.separated(
                      itemCount: people.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final p = people[i];
                        return ListTile(
                          leading: const CircleAvatar(child: Icon(LucideIcons.userRound)),
                          title: Text((p['full_name'] as String?) ?? 'User'),
                          trailing: OutlinedButton(
                            onPressed: () => unblock(p['id'] as String),
                            child: const Text('Unblock'),
                          ),
                        );
                      },
                    ),
    );
  }
}

