import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';

// Testing tool: adds 50 demo listings to YOUR account, and removes them again.
// Demo photos are saved as <you>/<listing>/demo.jpg, which is how they are found.
class _D {
  final int img; // 1..10 = assets/demo/d1.jpg ... d10.jpg
  final List<String> kw; // words used to pick a matching category
  final String title;
  final int price;
  final String desc;
  const _D(this.img, this.kw, this.title, this.price, this.desc);
}

const _items = <_D>[
  _D(1, ["phone", "mobile", "electronics"], "Samsung Galaxy A14 128GB", 2400, "Great condition, genuine item. Price is slightly negotiable for fast buyers."),
  _D(1, ["phone", "mobile", "electronics"], "iPhone 11 64GB clean", 5200, "Available now in Lusaka. Delivery can be arranged for a small fee."),
  _D(1, ["phone", "mobile", "electronics"], "Tecno Spark 10 Pro", 1850, "Selling because I am upgrading. No time wasters please."),
  _D(1, ["phone", "mobile", "electronics"], "Infinix Hot 30 Play", 1450, "Quality item at a fair price. Inbox me for more photos."),
  _D(1, ["phone", "mobile", "electronics"], "Itel A60s budget phone", 780, "Well kept and ready to use. Serious buyers only, message me to arrange viewing."),
  _D(2, ["car", "vehicle", "motor"], "Toyota Corolla 2012 automatic", 89000, "Available now in Lusaka. Delivery can be arranged for a small fee."),
  _D(2, ["car", "vehicle", "motor"], "Toyota Hilux double cab 2015", 235000, "Selling because I am upgrading. No time wasters please."),
  _D(2, ["car", "vehicle", "motor"], "Nissan Note 2014 low mileage", 64000, "Quality item at a fair price. Inbox me for more photos."),
  _D(2, ["car", "vehicle", "motor"], "Honda Fit 2013 hybrid", 72000, "Well kept and ready to use. Serious buyers only, message me to arrange viewing."),
  _D(2, ["car", "vehicle", "motor"], "Suzuki Alto 2016 fuel saver", 48000, "Great condition, genuine item. Price is slightly negotiable for fast buyers."),
  _D(3, ["furniture", "sofa", "home"], "5-seater sofa set, fabric", 6800, "Selling because I am upgrading. No time wasters please."),
  _D(3, ["furniture", "sofa", "home"], "Queen size bed with mattress", 4200, "Quality item at a fair price. Inbox me for more photos."),
  _D(3, ["furniture", "sofa", "home"], "Wooden dining table + 6 chairs", 5500, "Well kept and ready to use. Serious buyers only, message me to arrange viewing."),
  _D(3, ["furniture", "sofa", "home"], "Wardrobe 3-door, solid wood", 3600, "Great condition, genuine item. Price is slightly negotiable for fast buyers."),
  _D(3, ["furniture", "sofa", "home"], "TV stand with storage", 1400, "Available now in Lusaka. Delivery can be arranged for a small fee."),
  _D(4, ["fashion", "clothing", "clothes"], "Chitenge dress, custom made", 320, "Quality item at a fair price. Inbox me for more photos."),
  _D(4, ["fashion", "clothing", "clothes"], "Men's two-piece suit, navy", 1250, "Well kept and ready to use. Serious buyers only, message me to arrange viewing."),
  _D(4, ["fashion", "clothing", "clothes"], "Ladies handbag, leather", 460, "Great condition, genuine item. Price is slightly negotiable for fast buyers."),
  _D(4, ["fashion", "clothing", "clothes"], "Kids school uniform set", 290, "Available now in Lusaka. Delivery can be arranged for a small fee."),
  _D(4, ["fashion", "clothing", "clothes"], "Winter jacket, warm", 540, "Selling because I am upgrading. No time wasters please."),
  _D(5, ["shoes", "footwear"], "Nike Air Force 1, size 42", 950, "Well kept and ready to use. Serious buyers only, message me to arrange viewing."),
  _D(5, ["shoes", "footwear"], "Men's leather office shoes", 620, "Great condition, genuine item. Price is slightly negotiable for fast buyers."),
  _D(5, ["shoes", "footwear"], "Ladies heels, size 38", 380, "Available now in Lusaka. Delivery can be arranged for a small fee."),
  _D(5, ["shoes", "footwear"], "Running shoes, size 44", 720, "Selling because I am upgrading. No time wasters please."),
  _D(5, ["shoes", "footwear"], "Kids sneakers, size 30", 260, "Quality item at a fair price. Inbox me for more photos."),
  _D(6, ["electronics", "computer", "laptop"], "HP laptop 15, 8GB RAM 256GB SSD", 5400, "Great condition, genuine item. Price is slightly negotiable for fast buyers."),
  _D(6, ["electronics", "computer", "laptop"], "32 inch Smart TV", 3100, "Available now in Lusaka. Delivery can be arranged for a small fee."),
  _D(6, ["electronics", "computer", "laptop"], "JBL Bluetooth speaker", 890, "Selling because I am upgrading. No time wasters please."),
  _D(6, ["electronics", "computer", "laptop"], "PlayStation 4 + 2 controllers", 4600, "Quality item at a fair price. Inbox me for more photos."),
  _D(6, ["electronics", "computer", "laptop"], "Solar power kit 200W", 3800, "Well kept and ready to use. Serious buyers only, message me to arrange viewing."),
  _D(7, ["home", "garden", "household"], "Twin tub washing machine", 2900, "Available now in Lusaka. Delivery can be arranged for a small fee."),
  _D(7, ["home", "garden", "household"], "Gas cooker, 4 burner", 2300, "Selling because I am upgrading. No time wasters please."),
  _D(7, ["home", "garden", "household"], "Chest freezer 200L", 4700, "Quality item at a fair price. Inbox me for more photos."),
  _D(7, ["home", "garden", "household"], "Standing fan, quiet", 360, "Well kept and ready to use. Serious buyers only, message me to arrange viewing."),
  _D(7, ["home", "garden", "household"], "Rechargeable lantern pack", 210, "Great condition, genuine item. Price is slightly negotiable for fast buyers."),
  _D(8, ["farm", "agri", "livestock"], "Hybrid maize seed, 10kg", 450, "Selling because I am upgrading. No time wasters please."),
  _D(8, ["farm", "agri", "livestock"], "Broiler chicks, per 50", 1100, "Quality item at a fair price. Inbox me for more photos."),
  _D(8, ["farm", "agri", "livestock"], "Fresh tomatoes, crate", 280, "Well kept and ready to use. Serious buyers only, message me to arrange viewing."),
  _D(8, ["farm", "agri", "livestock"], "Knapsack sprayer 16L", 520, "Great condition, genuine item. Price is slightly negotiable for fast buyers."),
  _D(8, ["farm", "agri", "livestock"], "Goat, healthy male", 1600, "Available now in Lusaka. Delivery can be arranged for a small fee."),
  _D(9, ["kitchen", "food"], "Non-stick pot set, 6 piece", 740, "Quality item at a fair price. Inbox me for more photos."),
  _D(9, ["kitchen", "food"], "Electric kettle 1.7L", 190, "Well kept and ready to use. Serious buyers only, message me to arrange viewing."),
  _D(9, ["kitchen", "food"], "Blender 1.5L, strong motor", 330, "Great condition, genuine item. Price is slightly negotiable for fast buyers."),
  _D(9, ["kitchen", "food"], "Cake baking tray set", 150, "Available now in Lusaka. Delivery can be arranged for a small fee."),
  _D(9, ["kitchen", "food"], "Dinner set, 24 piece", 610, "Selling because I am upgrading. No time wasters please."),
  _D(10, ["tools", "building", "hardware"], "Cordless drill with 2 batteries", 1250, "Well kept and ready to use. Serious buyers only, message me to arrange viewing."),
  _D(10, ["tools", "building", "hardware"], "Welding machine, 200A", 3400, "Great condition, genuine item. Price is slightly negotiable for fast buyers."),
  _D(10, ["tools", "building", "hardware"], "Generator 3.5kVA", 7800, "Available now in Lusaka. Delivery can be arranged for a small fee."),
  _D(10, ["tools", "building", "hardware"], "Builders wheelbarrow", 420, "Selling because I am upgrading. No time wasters please."),
  _D(10, ["tools", "building", "hardware"], "Toolbox set, 120 piece", 880, "Quality item at a fair price. Inbox me for more photos."),
];

class DemoSeedScreen extends StatefulWidget {
  const DemoSeedScreen({super.key});

  @override
  State<DemoSeedScreen> createState() => _DemoSeedScreenState();
}

class _DemoSeedScreenState extends State<DemoSeedScreen> {
  bool busy = false;
  String msg = 'Adds ${_items.length} demo listings to your account so the feed has posts.';

  Future<void> add() async {
    setState(() {
      busy = true;
      msg = 'Loading categories...';
    });
    try {
      final uid = supabase.auth.currentUser!.id;
      final cats = List<Map<String, dynamic>>.from(await supabase
          .from('categories')
          .select('id, name, parent_id, uses_condition, requires_bulk')
          .eq('is_active', true));
      final locs = List<Map<String, dynamic>>.from(await supabase
          .from('locations')
          .select('id')
          .eq('is_active', true));
      if (locs.isEmpty) throw 'No areas found.';
      final parents = cats.map((c) => c['parent_id']).toSet();
      final leaves = cats
          .where((c) => !parents.contains(c['id']) && c['requires_bulk'] != true)
          .toList();
      // Only categories with no required extra fields, so every listing is valid.
      final usable = <Map<String, dynamic>>[];
      for (final c in leaves) {
        try {
          final f = List<Map<String, dynamic>>.from(await supabase
              .rpc('category_form_fields', params: {'p_category_id': c['id']})
              as List);
          if (!f.any((x) => x['is_required'] == true)) usable.add(c);
        } catch (_) {}
      }
      if (usable.isEmpty) throw 'No simple categories found.';
      final photos = <int, Uint8List>{};
      var made = 0;
      for (var i = 0; i < _items.length; i++) {
        final d = _items[i];
        if (mounted) setState(() => msg = 'Adding ${i + 1} of ${_items.length}...');
        Map<String, dynamic> cat = usable[i % usable.length];
        for (final c in usable) {
          final n = (c['name'] as String).toLowerCase();
          if (d.kw.any((w) => n.contains(w))) {
            cat = c;
            break;
          }
        }
        final data = <String, dynamic>{
          'seller_id': uid,
          'category_id': cat['id'],
          'title': d.title,
          'description': d.desc,
          'price': d.price,
          'is_negotiable': i % 3 != 0,
          'location_id': locs[i % locs.length]['id'],
          'sale_type': 'individual',
          'attributes': <String, dynamic>{},
        };
        if (cat['uses_condition'] == true) {
          data['condition'] = const ['new', 'like_new', 'used'][i % 3];
        }
        String? lid;
        try {
          final row =
              await supabase.from('listings').insert(data).select('id').single();
          lid = row['id'] as String;
          final bytes = photos[d.img] ??= (await rootBundle
                  .load('assets/demo/d${d.img}.jpg'))
              .buffer
              .asUint8List();
          final path = '$uid/$lid/demo.jpg';
          await supabase.storage.from('listing-images').uploadBinary(path, bytes,
              fileOptions: const FileOptions(contentType: 'image/jpeg'));
          await supabase.from('listing_images').insert(
              {'listing_id': lid, 'storage_path': path, 'display_order': 0});
          await supabase
              .from('listings')
              .update({'status': 'active'}).eq('id', lid);
          made++;
        } catch (e) {
          if (lid != null) {
            try {
              await supabase.from('listings').delete().eq('id', lid);
            } catch (_) {}
          }
          if (made == 0) rethrow;
        }
      }
      if (mounted) setState(() => msg = 'Done. Added $made demo listings. Pull down on Home to refresh.');
    } catch (e) {
      final m = e is PostgrestException ? e.message : e.toString();
      if (mounted) setState(() => msg = 'Failed: $m');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> confirmRemove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove all demo listings?'),
        content: const Text(
            'This deletes every demo listing and its likes, comments and shares. Real listings are not touched.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remove')),
        ],
      ),
    );
    if (ok == true) await removeAll();
  }

  Future<void> removeAll() async {
    setState(() {
      busy = true;
      msg = 'Removing demo listings...';
    });
    try {
      final uid = supabase.auth.currentUser!.id;
      final rows = List<Map<String, dynamic>>.from(await supabase
          .from('listing_images')
          .select('listing_id, storage_path')
          .like('storage_path', '$uid/%/demo.jpg'));
      final ids = rows.map((r) => r['listing_id'] as String).toSet().toList();
      final paths = rows.map((r) => r['storage_path'] as String).toList();
      for (var i = 0; i < ids.length; i += 20) {
        final part = ids.sublist(i, i + 20 > ids.length ? ids.length : i + 20);
        await supabase.from('listings').delete().inFilter('id', part);
      }
      if (paths.isNotEmpty) {
        try {
          await supabase.storage.from('listing-images').remove(paths);
        } catch (_) {}
      }
      if (mounted) setState(() => msg = 'Removed ${ids.length} demo listings.');
    } catch (e) {
      final m = e is PostgrestException ? e.message : e.toString();
      if (mounted) setState(() => msg = 'Failed: $m');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Demo listings')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(msg, style: const TextStyle(fontSize: 15)),
          const SizedBox(height: 20),
          if (busy) const LinearProgressIndicator(),
          const SizedBox(height: 20),
          FilledButton(
              onPressed: busy ? null : add,
              child: Text('Add ${_items.length} demo listings')),
          const SizedBox(height: 12),
          OutlinedButton(
              onPressed: busy ? null : confirmRemove,
              child: const Text('Remove all demo listings')),
        ]),
      ),
    );
  }
}
