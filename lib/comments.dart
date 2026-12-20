import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'common.dart';
import 'emoji_panel.dart';
import 'feed_post.dart' show shortAgo;
import 'reactions.dart';
import 'profile.dart';
import 'social.dart';

/// Facebook-style comments: a bottom sheet over the feed.
Future<void> showCommentsSheet(
  BuildContext context, {
  required String listingId,
  String? sellerId,
  String shareText = '',
  Map<String, dynamic>? stats,
  Future<void> Function(String reaction)? onReact,
  VoidCallback? onShare,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black54,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => _CommentsSheet(
        scroll: scroll,
        listingId: listingId,
        sellerId: sellerId,
        shareText: shareText,
        stats: stats,
        onReact: onReact,
        onShare: onShare,
      ),
    ),
  );
}

class _Node {
  final Map<String, dynamic> c;
  final List<_Node> replies = [];
  _Node(this.c);
}

class _Pinned extends SliverPersistentHeaderDelegate {
  final double h;
  final Widget child;
  _Pinned(this.h, this.child);
  @override
  double get minExtent => h;
  @override
  double get maxExtent => h;
  @override
  Widget build(BuildContext c, double shrink, bool overlaps) => child;
  @override
  bool shouldRebuild(covariant _Pinned old) => true;
}

const _ink = Color(0xFF111111);

class _CommentsSheet extends StatefulWidget {
  final ScrollController scroll;
  final String listingId;
  final String? sellerId;
  final String shareText;
  final Map<String, dynamic>? stats;
  final Future<void> Function(String reaction)? onReact;
  final VoidCallback? onShare;
  const _CommentsSheet({
    required this.scroll,
    required this.listingId,
    required this.sellerId,
    required this.shareText,
    required this.stats,
    required this.onReact,
    required this.onShare,
  });

  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  final ctrl = TextEditingController();
  final focus = FocusNode();
  List<Map<String, dynamic>> items = [];
  // comment id -> {likes: int, liked: bool}
  Map<String, Map<String, dynamic>> cl = {};
  bool loading = true, sending = false, showEmoji = false;
  String? error;
  String? errorDetail;
  String myName = '';
  String? replyTo;
  late Map<String, dynamic> stats =
      Map<String, dynamic>.from(widget.stats ?? {});

  @override
  void initState() {
    super.initState();
    ctrl.addListener(() {
      if (mounted) setState(() {});
    });
    focus.addListener(() {
      if (focus.hasFocus && showEmoji && mounted) {
        setState(() => showEmoji = false);
      }
    });
    load();
    loadMe();
  }

  @override
  void dispose() {
    ctrl.dispose();
    focus.dispose();
    super.dispose();
  }

  Future<void> loadMe() async {
    try {
      final me = await supabase
          .from('profiles')
          .select('full_name')
          .eq('id', supabase.auth.currentUser!.id)
          .maybeSingle();
      if (mounted) {
        setState(() => myName = (me?['full_name'] as String?)?.trim() ?? '');
      }
    } catch (_) {}
  }

  // Loads the comments with no assumptions about joins: comments first,
  // then the commenters' profiles in a second, separate request.
  Future<void> load() async {
    try {
      final rows = await supabase
          .from('listing_comments')
          .select('*')
          .eq('listing_id', widget.listingId);
      final list = List<Map<String, dynamic>>.from(
          (rows as List).map((e) => Map<String, dynamic>.from(e as Map)));
      for (final c in list) {
        c['body'] = (c['body'] ?? c['content'] ?? c['text'] ?? c['comment'] ?? '')
            .toString();
        c['user_id'] = c['user_id'] ?? c['author_id'] ?? c['profile_id'];
      }
      list.sort((a, b) => ('${a['created_at'] ?? ''}')
          .compareTo('${b['created_at'] ?? ''}'));
      final uids = list.map((c) => c['user_id']).whereType<String>().toSet();
      final profs = <String, Map<String, dynamic>>{};
      if (uids.isNotEmpty) {
        try {
          final pr = await supabase
              .from('profiles')
              .select('id, full_name, avatar_path')
              .inFilter('id', uids.toList());
          for (final p in (pr as List)) {
            final m = Map<String, dynamic>.from(p as Map);
            profs['${m['id']}'] = m;
          }
        } catch (_) {}
      }
      for (final c in list) {
        c['profiles'] = profs['${c['user_id']}'];
      }
      if (mounted) {
        setState(() {
          items = list;
          error = null;
          errorDetail = null;
        });
      }
      loadCommentLikes();
    } catch (e) {
      if (mounted) {
        setState(() {
          error = 'Could not load comments.';
          errorDetail = adminNotifier.value ? '$e' : null;
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> loadCommentLikes() async {
    final ids = items.map((c) => c['id']).whereType<String>().toList();
    if (ids.isEmpty) return;
    try {
      final rows =
          await supabase.rpc('comment_like_counts', params: {'p_ids': ids});
      final m = <String, Map<String, dynamic>>{};
      for (final r in (rows as List)) {
        final x = Map<String, dynamic>.from(r as Map);
        m['${x['comment_id']}'] = {
          'likes': ((x['likes'] ?? 0) as num).toInt(),
          'liked': x['liked'] == true,
        };
      }
      if (mounted) setState(() => cl = m);
    } catch (_) {}
  }

  Future<void> toggleCommentLike(String cid) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    final cur = cl[cid] ?? {'likes': 0, 'liked': false};
    final had = cur['liked'] == true;
    final n = ((cur['likes'] ?? 0) as num).toInt() + (had ? -1 : 1);
    setState(() => cl[cid] = {'likes': n < 0 ? 0 : n, 'liked': !had});
    try {
      if (had) {
        await supabase
            .from('comment_likes')
            .delete()
            .eq('comment_id', cid)
            .eq('user_id', uid);
      } else {
        await supabase
            .from('comment_likes')
            .insert({'comment_id': cid, 'user_id': uid});
      }
    } catch (_) {
      if (mounted) setState(() => cl[cid] = cur);
      say('Could not update like.');
    }
  }

  void say(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  String nameOf(Map<String, dynamic> c) {
    final p = c['profiles'] as Map<String, dynamic>?;
    final n = (p?['full_name'] as String?)?.trim() ?? '';
    return n.isEmpty ? 'User' : n;
  }

  // Replies are comments that start with "@Name " of an earlier commenter.
  List<_Node> buildThreads() {
    final roots = <_Node>[];
    final rootOf = <String, _Node>{};
    for (final c in items) {
      final body = (c['body'] as String?) ?? '';
      final name = nameOf(c);
      _Node? parent;
      if (body.startsWith('@')) {
        String? best;
        for (final n in rootOf.keys) {
          if (body.startsWith('@$n ') && (best == null || n.length > best.length)) {
            best = n;
          }
        }
        if (best != null) parent = rootOf[best];
      }
      final node = _Node(c);
      if (parent == null) {
        roots.add(node);
        rootOf[name] = node;
      } else {
        parent.replies.add(node);
        rootOf[name] = parent;
      }
    }
    return roots;
  }

  Future<void> send() async {
    final t = ctrl.text.trim();
    if (t.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      await supabase.from('listing_comments').insert({
        'listing_id': widget.listingId,
        'user_id': supabase.auth.currentUser!.id,
        'body': t,
      });
      ctrl.clear();
      replyTo = null;
      await load();
    } catch (e) {
      say(adminNotifier.value
          ? 'Comment not sent: $e'
          : 'Comment not sent. Try again.');
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> remove(String id) async {
    try {
      await supabase.from('listing_comments').delete().eq('id', id);
      await load();
    } catch (e) {
      say('Could not delete.');
    }
  }

  void startReply(String name) {
    setState(() {
      replyTo = name;
      showEmoji = false;
    });
    ctrl.text = '@$name ';
    ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
    focus.requestFocus();
  }

  void insert(String s) {
    final v = ctrl.value;
    final sel = v.selection;
    final at = sel.isValid ? sel.start : v.text.length;
    final end = sel.isValid ? sel.end : v.text.length;
    final text = v.text.replaceRange(at, end, s);
    ctrl.value = TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: at + s.length));
  }

  void toggleEmoji() {
    if (showEmoji) {
      setState(() => showEmoji = false);
      focus.requestFocus();
    } else {
      FocusScope.of(context).unfocus();
      setState(() => showEmoji = true);
    }
  }

  String? get myReaction =>
      stats['my_reaction'] as String? ?? (stats['liked'] == true ? 'like' : null);

  Future<void> react(String r) async {
    if (widget.onReact == null) return;
    setState(() => stats = applyReaction(stats, r));
    await widget.onReact!(r);
  }

  Widget bodyText(String body, Set<String> names) {
    String? mention;
    if (body.startsWith('@')) {
      for (final n in names) {
        if (body.startsWith('@$n ') &&
            (mention == null || n.length + 1 > mention.length)) {
          mention = '@$n';
        }
      }
    }
    const style = TextStyle(fontSize: 15.5, height: 1.3, color: _ink);
    if (mention == null) return Text(body, style: style);
    final cs = Theme.of(context).colorScheme;
    return Text.rich(TextSpan(style: style, children: [
      TextSpan(
          text: mention,
          style: TextStyle(color: cs.primary, fontWeight: FontWeight.w700)),
      TextSpan(text: body.substring(mention.length)),
    ]));
  }

  Widget tile(_Node n, Set<String> names, {bool reply = false}) {
    final cs = Theme.of(context).colorScheme;
    final c = n.c;
    final cid = '${c['id']}';
    final p = c['profiles'] as Map<String, dynamic>?;
    final ap = (p?['avatar_path'] as String?) ?? '';
    final name = nameOf(c);
    final mine = c['user_id'] == supabase.auth.currentUser?.id;
    final isAuthor = widget.sellerId != null && c['user_id'] == widget.sellerId;
    final grey = Colors.grey.shade600;
    final likeInfo = cl[cid];
    final cLikes = ((likeInfo?['likes'] ?? 0) as num).toInt();
    final cLiked = likeInfo?['liked'] == true;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        GestureDetector(
          onTap: () => openProfile(context, c['user_id'] as String?),
          child: CircleAvatar(
          radius: reply ? 14 : 18,
          backgroundColor: Colors.grey.shade300,
          backgroundImage: ap.isEmpty
              ? null
              : NetworkImage(supabase.storage.from('avatars').getPublicUrl(ap)),
          child: ap.isEmpty
              ? Icon(Icons.person, size: reply ? 16 : 20, color: Colors.white)
              : null,
        )),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: _ink)),
              ),
              const SizedBox(width: 6),
              Text(shortAgo(c['created_at'] as String?),
                  style: TextStyle(fontSize: 12, color: grey)),
              if (isAuthor) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text('Author',
                      style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: cs.onPrimaryContainer)),
                ),
              ],
            ]),
            const SizedBox(height: 2),
            bodyText((c['body'] as String?) ?? '', names),
            const SizedBox(height: 6),
            Row(children: [
              GestureDetector(
                onTap: () => startReply(name),
                child: Text('Reply',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: grey)),
              ),
              if (cLikes > 0) ...[
                const SizedBox(width: 16),
                Icon(Icons.thumb_up, size: 12, color: fbBlue),
                const SizedBox(width: 4),
                Text('$cLikes',
                    style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600, color: grey)),
              ],
              if (mine) ...[
                const SizedBox(width: 18),
                GestureDetector(
                  onTap: () => remove(c['id'] as String),
                  child: Text('Delete',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: grey)),
                ),
              ],
            ]),
            if (!reply && n.replies.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 2),
                padding: const EdgeInsets.only(left: 10),
                decoration: BoxDecoration(
                  border: Border(
                      left: BorderSide(color: Colors.grey.shade300, width: 1.5)),
                ),
                child: Column(children: [
                  for (final r in n.replies) tile(r, names, reply: true),
                ]),
              ),
          ]),
        ),
        // Outline thumb at the right of every comment
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => toggleCommentLike(cid),
          child: Padding(
            padding: const EdgeInsets.only(left: 8, top: 4, bottom: 8),
            child: Icon(cLiked ? Icons.thumb_up : Icons.thumb_up_outlined,
                size: 19, color: cLiked ? fbBlue : Colors.grey.shade600),
          ),
        ),
      ]),
    );
  }

  Widget likeButton() {
    final mine = myReaction;
    final plain = mine == null || mine == 'like';
    return Builder(
      builder: (bctx) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => react(mine ?? 'like'),
        onLongPress: () async {
          final r = await showReactionPicker(bctx, current: mine);
          if (r != null) react(r);
        },
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: plain
              ? Icon(mine == 'like' ? Icons.thumb_up : Icons.thumb_up_outlined,
                  size: 27, color: mine == 'like' ? fbBlue : _ink)
              : Text(reactionEmoji[mine]!,
                  style: const TextStyle(fontSize: 25, height: 1.1)),
        ),
      ),
    );
  }

  Widget actionsRow() {
    final likes = ((stats['likes'] ?? 0) as num).toInt();
    var kinds = topReactions(stats['reactions']);
    if (kinds.isEmpty && likes > 0) kinds = ['like'];
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(children: [
        SizedBox(
          height: 51,
          child: Row(children: [
            if (likes > 0)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            ReactionsScreen(listingId: widget.listingId))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  reactionStack(kinds, size: 22),
                  const SizedBox(width: 6),
                  Text('$likes',
                      style: TextStyle(fontSize: 14.5, color: Colors.grey.shade700)),
                ]),
              ),
            const Spacer(),
            likeButton(),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => focus.requestFocus(),
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.chat_bubble_outline, size: 26, color: _ink),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                Clipboard.setData(ClipboardData(text: widget.shareText));
                say('Link copied. Paste it to share.');
                widget.onShare?.call();
              },
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Transform.flip(
                    flipX: true,
                    child: const Icon(Icons.reply_outlined,
                        size: 28, color: _ink)),
              ),
            ),
          ]),
        ),
        Divider(height: 1, color: Colors.grey.shade200),
      ]),
    );
  }

  Widget composer() {
    final has = ctrl.text.trim().isNotEmpty;
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      padding: EdgeInsets.fromLTRB(
          12, 8, 12, showEmoji ? 8 : 8 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (replyTo != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6, left: 4),
            child: Row(children: [
              Text('Replying to $replyTo',
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700)),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => setState(() {
                  replyTo = null;
                  ctrl.clear();
                }),
                child: Icon(Icons.close, size: 16, color: Colors.grey.shade700),
              ),
            ]),
          ),
        Row(children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(24),
              ),
              padding: const EdgeInsets.only(left: 16, right: 4),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: ctrl,
                    focusNode: focus,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 500,
                    cursorColor: cs.primary,
                    textCapitalization: TextCapitalization.sentences,
                    style: const TextStyle(fontSize: 15.5, color: _ink),
                    decoration: InputDecoration(
                      hintText:
                          myName.isEmpty ? 'Comment' : 'Comment as $myName',
                      hintStyle: TextStyle(color: Colors.grey.shade600),
                      counterText: '',
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => insert('@'),
                  icon: Icon(Icons.alternate_email,
                      size: 22, color: Colors.grey.shade700),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: toggleEmoji,
                  icon: Icon(
                      showEmoji
                          ? Icons.keyboard_outlined
                          : Icons.emoji_emotions_outlined,
                      size: 22,
                      color: Colors.grey.shade700),
                ),
              ]),
            ),
          ),
          if (has)
            IconButton(
              onPressed: sending ? null : send,
              icon: Icon(Icons.send_rounded, color: cs.primary),
            ),
        ]),
        if (showEmoji)
          EmojiPanel(onEmoji: insert, onSticker: insert),
      ]),
    );
  }

  Widget errorBox() => Padding(
        padding: const EdgeInsets.all(32),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(error!,
                style: const TextStyle(fontSize: 15.5, color: _ink)),
            if (errorDetail != null) ...[
              const SizedBox(height: 8),
              SelectableText(errorDetail!,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
            ],
            TextButton(
                onPressed: () {
                  setState(() {
                    loading = true;
                    error = null;
                  });
                  load();
                },
                child: const Text('Try again')),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final threads = buildThreads();
    final names = {for (final c in items) nameOf(c)};
    final base = Theme.of(context);
    // The sheet is always white, so force dark text even in dark mode.
    return Theme(
      data: base.copyWith(
        textTheme: base.textTheme.apply(bodyColor: _ink, displayColor: _ink),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: _ink),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Container(
            color: Colors.white,
            child: Column(children: [
              Expanded(
                child: CustomScrollView(
                  controller: widget.scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Container(
                        color: Colors.white,
                        padding: const EdgeInsets.only(top: 10, bottom: 6),
                        child: Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Colors.grey.shade400,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SliverPersistentHeader(
                        pinned: true, delegate: _Pinned(52, actionsRow())),
                    if (loading)
                      const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.all(40),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      )
                    else if (error != null)
                      SliverToBoxAdapter(child: errorBox())
                    else if (items.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(40),
                          child: Center(
                            child: Text('No comments yet.\nBe the first to comment.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 15, color: Colors.grey.shade600)),
                          ),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        sliver: SliverList(
                          delegate: SliverChildListDelegate(
                              [for (final n in threads) tile(n, names)]),
                        ),
                      ),
                  ],
                ),
              ),
              composer(),
            ]),
          ),
        ),
      ),
    );
  }
}
