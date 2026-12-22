import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'common.dart';

// ---------------------------------------------------------------------------
// Reactions (Like, Love, Haha, Wow, Sad, Angry)
// ---------------------------------------------------------------------------

const reactionOrder = ['like', 'love', 'haha', 'wow', 'sad', 'angry'];

const reactionEmoji = <String, String>{
  'like': '\u{1F44D}',
  'love': '\u2764\uFE0F',
  'haha': '\u{1F606}',
  'wow': '\u{1F62E}',
  'sad': '\u{1F622}',
  'angry': '\u{1F621}',
};

const fbBlue = Color(0xFF1877F2);

/// One small round badge for a reaction type.
Widget reactionDot(String r, double size) {
  final Color bg;
  final Widget inner;
  if (r == 'like') {
    bg = fbBlue;
    inner = Icon(LucideIcons.thumbsUp, size: size * 0.58, color: Colors.white);
  } else if (r == 'love') {
    bg = const Color(0xFFF33E58);
    inner = Icon(LucideIcons.heart, size: size * 0.6, color: Colors.white);
  } else {
    bg = const Color(0xFFF7B125);
    inner = Text(reactionEmoji[r] ?? '',
        style: TextStyle(fontSize: size * 0.6, height: 1));
  }
  return Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: bg,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 1.5),
    ),
    child: inner,
  );
}

/// Overlapping badges, first one on top (like Facebook).
Widget reactionStack(List<String> keys, {double size = 20}) {
  if (keys.isEmpty) return const SizedBox.shrink();
  final step = size * 0.68;
  return SizedBox(
    width: size + (keys.length - 1) * step,
    height: size,
    child: Stack(children: [
      for (var i = keys.length - 1; i >= 0; i--)
        Positioned(left: i * step, child: reactionDot(keys[i], size)),
    ]),
  );
}

/// The (up to 3) most used reactions, most used first.
List<String> topReactions(Object? m, {int max = 3}) {
  if (m is! Map) return const [];
  final list = <MapEntry<String, int>>[];
  m.forEach((k, v) {
    final n = v is num ? v.toInt() : 0;
    if (n > 0 && reactionEmoji.containsKey('$k')) list.add(MapEntry('$k', n));
  });
  list.sort((a, b) => b.value.compareTo(a.value));
  return list.take(max).map((e) => e.key).toList();
}

/// Returns a copy of [c] (a feed_counts row) after the person reacts.
/// Picking the reaction they already have removes it.
Map<String, dynamic> applyReaction(Map<String, dynamic> c, String reaction) {
  final prev =
      c['my_reaction'] as String? ?? (c['liked'] == true ? 'like' : null);
  final removing = prev == reaction;
  final map = Map<String, dynamic>.from((c['reactions'] as Map?) ?? {});
  void dec(String k) {
    final n = ((map[k] ?? 0) as num).toInt() - 1;
    if (n <= 0) {
      map.remove(k);
    } else {
      map[k] = n;
    }
  }

  void inc(String k) => map[k] = ((map[k] ?? 0) as num).toInt() + 1;
  if (prev != null) dec(prev);
  if (!removing) inc(reaction);
  var likes = ((c['likes'] ?? 0) as num).toInt();
  if (removing) {
    likes--;
  } else if (prev == null) {
    likes++;
  }
  return {
    ...c,
    'liked': !removing,
    'my_reaction': removing ? null : reaction,
    'reactions': map,
    'likes': likes < 0 ? 0 : likes,
  };
}

/// The press-and-hold reaction bar. Returns the chosen reaction or null.
Future<String?> showReactionPicker(BuildContext context, {String? current}) {
  final box = context.findRenderObject() as RenderBox?;
  final origin = box?.localToGlobal(Offset.zero) ?? const Offset(40, 300);
  final h = box?.size.height ?? 40;
  final screen = MediaQuery.of(context).size;
  final topInset = MediaQuery.of(context).padding.top;
  const w = 6 * 46.0 + 16;
  final left = math.max(8.0, math.min(origin.dx, screen.width - w - 8));
  var top = origin.dy - 64;
  if (top < topInset + 8) top = origin.dy + h + 8;
  return showGeneralDialog<String>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Reactions',
    barrierColor: Colors.black12,
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (ctx, a, b) => Stack(children: [
      Positioned(
        left: left,
        top: top,
        child: Material(
          color: Colors.white,
          elevation: 8,
          borderRadius: BorderRadius.circular(32),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (final r in reactionOrder)
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.pop(ctx, r),
                  child: Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: current == r
                        ? BoxDecoration(
                            color: Colors.grey.shade200, shape: BoxShape.circle)
                        : null,
                    child: Text(reactionEmoji[r]!,
                        style: const TextStyle(fontSize: 28, height: 1)),
                  ),
                ),
            ]),
          ),
        ),
      ),
    ]),
  );
}

// ---------------------------------------------------------------------------
// Share links: https://.../marketplace-app/?l=<listing id>
// ---------------------------------------------------------------------------

const siteUrl = 'https://montynyanga-stack.github.io/marketplace-app/';

String listingLink(String id) => '$siteUrl?l=$id';

String shareTextFor(Map<String, dynamic> p) =>
    '${p['title']} - ${priceText(p)}\n${listingLink(p['id'] as String)}';

/// If the web app was opened from a share link, the listing id in it.
String? incomingListingId() {
  if (!kIsWeb) return null;
  final v = Uri.base.queryParameters['l'];
  return (v == null || v.trim().isEmpty) ? null : v.trim();
}

// ---------------------------------------------------------------------------
// Admin (only accounts in public.app_admins see testing tools)
// ---------------------------------------------------------------------------

final adminNotifier = ValueNotifier<bool>(false);

Future<void> loadAdmin() async {
  adminNotifier.value = false;
  try {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    final r = await supabase
        .from('app_admins')
        .select('user_id')
        .eq('user_id', uid)
        .maybeSingle();
    adminNotifier.value = r != null;
  } catch (_) {
    adminNotifier.value = false;
  }
}
