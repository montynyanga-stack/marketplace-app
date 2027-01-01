import 'package:flutter_test/flutter_test.dart';
import 'package:marketplace_app/feed_rank.dart';

RankedPost post(String id,
        {String cat = 'c1',
        String seller = 's1',
        int hoursOld = 1,
        int likes = 0,
        bool engaged = false,
        bool verified = false}) =>
    RankedPost(
      id: id,
      categoryId: cat,
      locationId: 'l1',
      sellerId: seller,
      publishedAt: DateTime(2027, 1, 1, 12).subtract(Duration(hours: hoursOld)),
      likes: likes,
      comments: 0,
      shares: 0,
      sellerVerified: verified,
      engagedByMe: engaged,
    );

List<String> run(List<RankedPost> posts,
        {Map<String, double> cats = const {}}) =>
    FeedRanker.rank(
      posts: posts,
      categoryInterest: cats,
      sellerAffinity: const {},
      userLocationId: 'l1',
      now: DateTime(2027, 1, 1, 12),
    );

void main() {
  test('newer post beats an older one', () {
    expect(run([post('old', hoursOld: 200), post('new', hoursOld: 2)]).first, 'new');
  });

  test('liked category is boosted', () {
    final order = run(
      [post('a', cat: 'phones', hoursOld: 30), post('b', cat: 'shoes', hoursOld: 30)],
      cats: {'phones': 1.0},
    );
    expect(order.first, 'a');
  });

  test('post already engaged with is shown lower', () {
    final order = run([
      post('seen', hoursOld: 2, likes: 5, engaged: true, seller: 's2'),
      post('fresh', hoursOld: 2, likes: 5, seller: 's3'),
    ]);
    expect(order.first, 'fresh');
  });

  test('no more than 2 posts in a row from one seller', () {
    final order = run([
      post('a1', seller: 'A', hoursOld: 1),
      post('a2', seller: 'A', hoursOld: 2),
      post('a3', seller: 'A', hoursOld: 3),
      post('b1', seller: 'B', hoursOld: 60),
    ]);
    expect(order.length, 4);
    expect(order.indexOf('b1') <= 2, true);
  });

  test('verified seller gets a small lift', () {
    final order = run([
      post('plain', hoursOld: 10, seller: 's2'),
      post('verified', hoursOld: 10, seller: 's3', verified: true),
    ]);
    expect(order.first, 'verified');
  });
}
