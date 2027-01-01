import 'dart:math';

/// What the ranker needs to know about one post.
class RankedPost {
  final String id;
  final String? categoryId;
  final String? locationId;
  final String? sellerId;
  final DateTime publishedAt;
  final int likes;
  final int comments;
  final int shares;
  final bool sellerVerified;
  final bool engagedByMe; // I already liked or commented on it

  const RankedPost({
    required this.id,
    required this.categoryId,
    required this.locationId,
    required this.sellerId,
    required this.publishedAt,
    required this.likes,
    required this.comments,
    required this.shares,
    required this.sellerVerified,
    required this.engagedByMe,
  });
}

/// Orders feed posts for one person. Pure Dart, no network.
class FeedRanker {
  /// Returns post ids, best first.
  ///
  /// [categoryInterest] and [sellerAffinity] are 0..1 (1 = the category or
  /// seller this person engages with most).
  static List<String> rank({
    required List<RankedPost> posts,
    required Map<String, double> categoryInterest,
    required Map<String, double> sellerAffinity,
    required String? userLocationId,
    required DateTime now,
    int maxSameSellerInRow = 2,
  }) {
    // Score every post once.
    final scores = <String, double>{};
    for (final p in posts) {
      scores[p.id] = _score(
          p, categoryInterest, sellerAffinity, userLocationId, now);
    }

    final sorted = List<RankedPost>.of(posts)
      ..sort((a, b) {
        final c = scores[b.id]!.compareTo(scores[a.id]!);
        return c != 0 ? c : b.publishedAt.compareTo(a.publishedAt);
      });

    // Do not show more than [maxSameSellerInRow] posts in a row from one seller.
    final out = <RankedPost>[];
    final pool = List<RankedPost>.of(sorted);
    while (pool.isNotEmpty) {
      var pick = 0;
      if (out.length >= maxSameSellerInRow) {
        final tail = out.sublist(out.length - maxSameSellerInRow);
        final seller = pool.first.sellerId;
        if (seller != null && tail.every((t) => t.sellerId == seller)) {
          final i = pool.indexWhere((p) => p.sellerId != seller);
          if (i != -1) pick = i;
        }
      }
      out.add(pool.removeAt(pick));
    }
    return out.map((p) => p.id).toList();
  }

  static double _score(
    RankedPost p,
    Map<String, double> categoryInterest,
    Map<String, double> sellerAffinity,
    String? userLocationId,
    DateTime now,
  ) {
    final category = (categoryInterest[p.categoryId] ?? 0.0).clamp(0.0, 1.0);
    final seller = (sellerAffinity[p.sellerId] ?? 0.0).clamp(0.0, 1.0);
    final location = (userLocationId != null && p.locationId == userLocationId)
        ? 1.0
        : 0.0;

    final engagement = p.likes + (p.comments * 2) + (p.shares * 3);
    final engagementScore = (log(1 + engagement) / log(101)).clamp(0.0, 1.0);

    final ageHours =
        max(0.0, now.difference(p.publishedAt).inMinutes / 60.0);
    final freshness = exp(-ageHours / 72);

    final trust = p.sellerVerified ? 1.0 : 0.0;

    var score = (category * 0.30) +
        (seller * 0.15) +
        (location * 0.15) +
        (engagementScore * 0.15) +
        (freshness * 0.15) +
        (trust * 0.05);

    // Give brand-new posts with no activity a small lift so they get seen.
    if (ageHours < 6 && engagement < 3) score += 0.05;

    // Already liked or commented on: the person has seen it, show it lower.
    if (p.engagedByMe) score *= 0.6;

    return score;
  }
}
