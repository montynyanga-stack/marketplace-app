import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'common.dart';
import 'feed_post.dart' show shortAgo;
import 'profile.dart';

/// Facebook-style "Reactions" page: who reacted to a listing.
///
/// Reads the existing `listing_likes` table and the existing `profiles`
/// table. No database changes are needed.
///
/// The app only has plain likes today, so only the "All" and "Like" tabs
/// appear. If a `reaction` column is added to `listing_likes` later, the tabs
/// for Love, Haha, Wow, Sad and Angry show up by themselves.
const _emoji = <String, String>{
  'like': '\u{1F44D}',
  'love': '\u2764\uFE0F',
  'haha': '\u{1F606}',
  'wow': '\u{1F62E}',
  'sad': '\u{1F622}',
  'angry': '\u{1F621}',
};
const _order = ['like', 'love', 'haha', 'wow', 'sad', 'angry'];

const _blue = Color(0xFF1877F2);

class ReactionsScreen extends StatefulWidget {
  final String listingId;
  const ReactionsScreen({super.key, required this.listingId});

  @override
  State<ReactionsScreen> createState() => _ReactionsScreenState();
}

class _ReactionsScreenState extends State<ReactionsScreen> {
  List<Map<String, dynamic>> people = [];
  bool loading = true;
  String? error;
  String selected = 'all';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final rows = await supabase
          .from('listing_likes')
          .select('user_id, reaction, created_at, profiles(full_name, avatar_path)')
          .eq('listing_id', widget.listingId)
          .order('created_at', ascending: false)
          .limit(500);
      if (!mounted) return;
      setState(() => people = List<Map<String, dynamic>>.from(rows));
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load reactions.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String typeOf(Map<String, dynamic> r) {
    final t = (r['reaction'] as String?) ?? 'like';
    return _emoji.containsKey(t) ? t : 'like';
  }

  String nameOf(Map<String, dynamic> r) {
    final p = r['profiles'] as Map<String, dynamic>?;
    final n = (p?['full_name'] as String?)?.trim() ?? '';
    return n.isEmpty ? 'User' : n;
  }

  String whenText(Map<String, dynamic> r) {
    final s = shortAgo(r['created_at'] as String?);
    if (s.isEmpty) return '';
    return s == 'Now' ? 'Reacted just now' : 'Reacted $s ago';
  }

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final r in people) {
      counts.update(typeOf(r), (v) => v + 1, ifAbsent: () => 1);
    }
    final tabs = <String>[
      'all',
      ..._order.where((t) => (counts[t] ?? 0) > 0),
    ];
    if (!tabs.contains(selected)) selected = 'all';
    final shown = selected == 'all'
        ? people
        : people.where((r) => typeOf(r) == selected).toList();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: const Text('Reactions',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: Colors.grey.shade300),
        ),
      ),
      body: Column(children: [
        _tabBar(tabs, counts),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : error != null
                  ? _message(error!, retry: true)
                  : people.isEmpty
                      ? _message('No reactions yet.')
                      : _list(shown),
        ),
      ]),
    );
  }

  Widget _message(String t, {bool retry = false}) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(t, style: TextStyle(fontSize: 16, color: Colors.grey.shade600)),
          if (retry) TextButton(onPressed: load, child: const Text('Try again')),
        ]),
      );

  Widget _tabBar(List<String> tabs, Map<String, int> counts) {
    return Container(
      color: Colors.white,
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        children: [
          for (final t in tabs)
            _tab(
              t,
              t == 'all' ? people.length : (counts[t] ?? 0),
            ),
        ],
      ),
    );
  }

  Widget _tab(String t, int n) {
    final on = selected == t;
    final color = on ? _blue : Colors.grey.shade700;
    return InkWell(
      onTap: () => setState(() => selected = t),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
                color: on ? _blue : Colors.transparent, width: 3),
          ),
        ),
        alignment: Alignment.center,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (t != 'all') ...[
            Text(_emoji[t]!, style: const TextStyle(fontSize: 17)),
            const SizedBox(width: 5),
          ] else
            Padding(
              padding: const EdgeInsets.only(right: 5),
              child: Text('All',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600, color: color)),
            ),
          Text('$n',
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w600, color: color)),
        ]),
      ),
    );
  }

  Widget _list(List<Map<String, dynamic>> shown) {
    return ListView.builder(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 12),
      itemCount: shown.length + 1,
      itemBuilder: (ctx, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              'Everyone who reacted to this listing is shown here.',
              style: TextStyle(
                  fontSize: 17, height: 1.35, color: Colors.grey.shade600),
            ),
          );
        }
        return _person(shown[i - 1]);
      },
    );
  }

  Widget _person(Map<String, dynamic> r) {
    final p = r['profiles'] as Map<String, dynamic>?;
    final ap = (p?['avatar_path'] as String?) ?? '';
    final when = whenText(r);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(children: [
        SizedBox(
          width: 56,
          height: 56,
          child: Stack(clipBehavior: Clip.none, children: [
            GestureDetector(
              onTap: () => openProfile(context, r['user_id'] as String?),
              child: CircleAvatar(
              radius: 28,
              backgroundColor: Colors.grey.shade300,
              backgroundImage: ap.isEmpty
                  ? null
                  : NetworkImage(
                      supabase.storage.from('avatars').getPublicUrl(ap)),
              child: ap.isEmpty
                  ? const Icon(LucideIcons.userRound, size: 30, color: Colors.white)
                  : null,
            )),
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Text(_emoji[typeOf(r)]!,
                    style: const TextStyle(fontSize: 15, height: 1)),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nameOf(r),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: Colors.black)),
                if (when.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(when,
                        style: TextStyle(
                            fontSize: 14, color: Colors.grey.shade600)),
                  ),
              ]),
        ),
      ]),
    );
  }
}
