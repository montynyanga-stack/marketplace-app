import 'package:flutter_test/flutter_test.dart';
import 'package:marketplace_app/feed_rank.dart';

RankedPost post(String id,
        {String cat = 'c1',
        String seller = 's1',
        String loc = 'l1',
        int hoursOld = 1,
        int likes = 0,
        int comments = 0,
        bool verified = false,
        bool engaged = false}) =>
    RankedPost(
      id: id,
      categoryId: cat,
      locationId: loc,
      sellerId: seller,
      publishedAt: DateTime(2027, 1, 1, 12).subtract(Duration(hours: hoursOld)),
      likes: likes,
      comments: comments,
      shares: 0,
      sellerVerified: verified,
      engagedByMe: engaged,
    );

List<String> rank(List<RankedPost> posts,
        {Map<String, double> cats = const {},
        Map<String, double> sellers = const {},
        String? loc}) =>
    FeedRanker.rank(
      posts: posts,
      categoryInterest: cats,
      sellerAffinity: sellers,
      userLocationId: loc,
      now: DateTime(2027, 1, 1, 12),
    );

void main() {
  test('newer post beats an older identical one', () {
    final r = rank([post('old', hoursOld: 100), post('new', hoursOld: 2)]);
    expect(r.first, 'new');
  });

  test('a liked category ranks higher', () {
    final r = rank(
      [post('a', cat: 'phones', seller: 'x'), post('b', cat: 'shoes', seller: 'y')],
      cats: {'shoes': 1.0},
    );
    expect(r.first, 'b');
  });

  test('same area ranks higher', () {
    final r = rank(
      [post('far', loc: 'l2', seller: 'x'), post('near', loc: 'l1', seller: 'y')],
      loc: 'l1',
    );
    expect(r.first, 'near');
  });

  test('post already liked is shown lower', () {
    final r = rank([
      post('seen', engaged: true, likes: 5, seller: 'x'),
      post('fresh', likes: 5, seller: 'y'),
    ]);
    expect(r.first, 'fresh');
  });

  test('never more than two in a row from one seller', () {
    final posts = [
      for (var i = 0; i < 6; i++) post('a$i', seller: 'A', hoursOld: i + 1),
      post('b0', seller: 'B', hoursOld: 30),
    ];
    final r = rank(posts);
    for (var i = 2; i < r.length; i++) {
      final sellers = r.sublist(i - 2, i + 1).map((id) => id.startsWith('a')).toList();
      final allA = sellers.every((x) => x);
      if (r.contains('b0') && i <= r.indexOf('b0')) expect(allA, isFalse);
    }
  });

  test('empty list is fine', () {
    expect(rank([]), isEmpty);
  });
}
