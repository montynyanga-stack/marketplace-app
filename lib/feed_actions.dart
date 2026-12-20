import 'package:flutter/material.dart';
import 'comments.dart';
import 'common.dart';
import 'social.dart';

/// Likes, reactions, shares and comments for a list of FeedPost cards.
/// Used by screens that show listings as posts (e.g. a seller's profile).
mixin FeedStats<T extends StatefulWidget> on State<T> {
  final Map<String, Map<String, dynamic>> counts = {};
  final Set<String> seen = {};

  /// The listings currently shown.
  List<Map<String, dynamic>> get feedPosts;

  void say(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> loadCounts(List<Map<String, dynamic>> list) async {
    if (list.isEmpty) return;
    final ids = list.map((e) => e['id']).toList();
    dynamic rows;
    try {
      rows = await supabase.rpc('feed_counts_v2', params: {'p_ids': ids});
    } catch (_) {
      try {
        rows = await supabase.rpc('feed_counts', params: {'p_ids': ids});
      } catch (_) {
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      for (final r in (rows as List)) {
        counts['${r['listing_id']}'] = Map<String, dynamic>.from(r as Map);
      }
    });
  }

  Future<void> recordView(String id) async {
    try {
      await supabase.rpc('record_view', params: {'p_listing': id});
    } catch (_) {}
  }

  Map<String, dynamic>? seeing(String id) {
    if (seen.add(id)) recordView(id);
    return counts[id];
  }

  Future<void> toggleLike(String id) {
    final c = counts[id];
    final mine =
        c?['my_reaction'] as String? ?? (c?['liked'] == true ? 'like' : null);
    return react(id, mine ?? 'like');
  }

  Future<void> react(String id, String reaction) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    final c = counts[id] ??
        {'likes': 0, 'comments': 0, 'views': 0, 'shares': 0, 'liked': false};
    final prev =
        c['my_reaction'] as String? ?? (c['liked'] == true ? 'like' : null);
    final removing = prev == reaction;
    setState(() => counts[id] = applyReaction(c, reaction));
    try {
      if (removing) {
        await supabase
            .from('listing_likes')
            .delete()
            .eq('listing_id', id)
            .eq('user_id', uid);
      } else if (prev == null) {
        await supabase.from('listing_likes').insert(
            {'listing_id': id, 'user_id': uid, 'reaction': reaction});
      } else {
        await supabase
            .from('listing_likes')
            .update({'reaction': reaction})
            .eq('listing_id', id)
            .eq('user_id', uid);
      }
    } catch (_) {
      if (mounted) setState(() => counts[id] = c);
      say('Could not update reaction.');
    }
  }

  Future<void> recordShare(String id) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    final c = counts[id] ??
        {'likes': 0, 'comments': 0, 'views': 0, 'shares': 0, 'liked': false};
    setState(() => counts[id] = {
          ...c,
          'shares': ((c['shares'] ?? 0) as num).toInt() + 1,
        });
    try {
      await supabase
          .from('listing_shares')
          .insert({'listing_id': id, 'user_id': uid});
      await loadCounts([
        {'id': id}
      ]);
    } catch (_) {}
  }

  void openComments(Map<String, dynamic> p) {
    final id = p['id'] as String;
    showCommentsSheet(
      context,
      listingId: id,
      sellerId: p['seller_id'] as String?,
      shareText: shareTextFor(p),
      onShare: () => recordShare(id),
      stats: counts[id],
      onReact: (r) => react(id, r),
    ).then((_) => loadCounts(feedPosts));
  }
}
