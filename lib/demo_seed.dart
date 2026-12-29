import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';

// Testing tool: adds demo listings to YOUR account, and removes them again.
// Photos are real ones from Wikimedia Commons, credited in the description.
// Demo photos are saved as <you>/<listing>/demo.jpg, which is how they are found.
class _D {
  final List<String> kw; // words used to pick a matching category
  final String title;
  final int price;
  final String desc;
  final String search; // what to look for on Wikimedia Commons
  const _D(this.kw, this.title, this.price, this.desc, this.search);
}

class _Photo {
  final Uint8List bytes;
  final String credit;
  const _Photo(this.bytes, this.credit);
}

// Wikimedia asks apps to identify themselves. Browsers set their own.
const _headers = kIsWeb
    ? <String, String>{}
    : {
        'User-Agent':
            'SavannaDemoSeeder/1.0 (https://github.com/montynyanga-stack/marketplace-app)'
      };

String _plain(Object? v) => (v?.toString() ?? '')
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

// Finds a photo that has not been used yet. Returns null if none is found.
Future<_Photo?> _findPhoto(String search, Set<String> used) async {
  final uri = Uri.https('commons.wikimedia.org', '/w/api.php', {
    'action': 'query',
    'format': 'json',
    'origin': '*',
    'generator': 'search',
    'gsrsearch': 'filetype:bitmap $search',
    'gsrnamespace': '6',
    'gsrlimit': '8',
    'prop': 'imageinfo',
    'iiprop': 'url|mime|extmetadata',
    'iiurlwidth': '960',
  });
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) return null;
  final body = jsonDecode(res.body) as Map<String, dynamic>;
  final pages = ((body['query']?['pages'] as Map?)?.values.toList() ?? [])
    ..sort((a, b) => (a['index'] as int).compareTo(b['index'] as int));
  for (final p in pages) {
    final info = (p['imageinfo'] as List?)?.first as Map?;
    final url = info?['thumburl'] as String?;
    if (info == null || url == null || info['mime'] != 'image/jpeg') continue;
    if (!used.add(url)) continue;
    final img = await http
        .get(Uri.parse(url), headers: _headers)
        .timeout(const Duration(seconds: 30));
    if (img.statusCode != 200) continue;
    final meta = info['extmetadata'] as Map?;
    var artist = _plain(meta?['Artist']?['value']);
    if (artist.length > 60) artist = artist.substring(0, 60);
    final licence = _plain(meta?['LicenseShortName']?['value']);
    final credit = [artist, licence, 'Wikimedia Commons']
        .where((x) => x.isNotEmpty)
        .join(', ');
    return _Photo(img.bodyBytes, credit);
  }
  return null;
}

const _items = <_D>[
  _D(["phone", "mobile", "electronics"], "Samsung Galaxy A14 128GB", 2400, "Great condition. Price is slightly negotiable.",
      "Samsung Galaxy smartphone"),
  _D(["car", "vehicle", "motor"], "Toyota Corolla 2012 automatic", 89000, "Available in Lusaka. Delivery can be arranged.",
      "Toyota Corolla sedan"),
  _D(["furniture", "sofa", "home"], "5-seater sofa set, fabric", 6800, "Selling because I am upgrading.",
      "fabric sofa"),
  _D(["fashion", "clothing", "clothes"], "Chitenge dress, custom made", 320, "Quality item at a fair price.",
      "African print dress"),
  _D(["shoes", "footwear"], "Nike Air Force 1, size 42", 950, "Well kept and ready to use.",
      "Nike Air Force 1"),
  _D(["electronics", "computer", "laptop"], "HP laptop 15, 8GB RAM 256GB SSD", 5400, "Great condition. Price is slightly negotiable.",
      "HP laptop"),
  _D(["home", "garden", "household"], "Twin tub washing machine", 2900, "Available in Lusaka. Delivery can be arranged.",
      "twin tub washing machine"),
  _D(["farm", "agri", "livestock"], "Hybrid maize seed, 10kg", 450, "Selling because I am upgrading.",
      "maize seeds"),
  _D(["kitchen", "food"], "Non-stick pot set, 6 piece", 740, "Quality item at a fair price.",
      "cooking pots set"),
  _D(["tools", "building", "hardware"], "Cordless drill with 2 batteries", 1250, "Well kept and ready to use.",
      "cordless drill"),
  _D(["phone", "mobile", "electronics"], "iPhone 11 64GB clean", 5200, "Great condition. Price is slightly negotiable.",
      "iPhone 11"),
  _D(["car", "vehicle", "motor"], "Toyota Hilux double cab 2015", 235000, "Available in Lusaka. Delivery can be arranged.",
      "Toyota Hilux double cab"),
  _D(["furniture", "sofa", "home"], "Queen size bed with mattress", 4200, "Selling because I am upgrading.",
      "bed mattress bedroom"),
  _D(["fashion", "clothing", "clothes"], "Men's two-piece suit, navy", 1250, "Quality item at a fair price.",
      "navy suit jacket"),
  _D(["shoes", "footwear"], "Men's leather office shoes", 620, "Well kept and ready to use.",
      "leather oxford shoes"),
  _D(["electronics", "computer", "laptop"], "32 inch Smart TV", 3100, "Great condition. Price is slightly negotiable.",
      "flat screen television"),
  _D(["home", "garden", "household"], "Gas cooker, 4 burner", 2300, "Available in Lusaka. Delivery can be arranged.",
      "gas stove four burners"),
  _D(["farm", "agri", "livestock"], "Broiler chicks, per 50", 1100, "Selling because I am upgrading.",
      "chicks poultry farm"),
  _D(["kitchen", "food"], "Electric kettle 1.7L", 190, "Quality item at a fair price.",
      "electric kettle"),
  _D(["tools", "building", "hardware"], "Welding machine, 200A", 3400, "Well kept and ready to use.",
      "welding machine"),
  _D(["phone", "mobile", "electronics"], "Tecno Spark 10 Pro", 1850, "Great condition. Price is slightly negotiable.",
      "Tecno smartphone"),
  _D(["car", "vehicle", "motor"], "Nissan Note 2014 low mileage", 64000, "Available in Lusaka. Delivery can be arranged.",
      "Nissan Note"),
  _D(["furniture", "sofa", "home"], "Wooden dining table + 6 chairs", 5500, "Selling because I am upgrading.",
      "wooden dining table chairs"),
  _D(["fashion", "clothing", "clothes"], "Ladies handbag, leather", 460, "Quality item at a fair price.",
      "leather handbag"),
  _D(["shoes", "footwear"], "Ladies heels, size 38", 380, "Well kept and ready to use.",
      "high heel shoes"),
  _D(["electronics", "computer", "laptop"], "JBL Bluetooth speaker", 890, "Great condition. Price is slightly negotiable.",
      "JBL speaker"),
  _D(["home", "garden", "household"], "Chest freezer 200L", 4700, "Available in Lusaka. Delivery can be arranged.",
      "chest freezer"),
  _D(["farm", "agri", "livestock"], "Fresh tomatoes, crate", 280, "Selling because I am upgrading.",
      "tomatoes crate"),
  _D(["kitchen", "food"], "Blender 1.5L, strong motor", 330, "Quality item at a fair price.",
      "kitchen blender"),
  _D(["tools", "building", "hardware"], "Generator 3.5kVA", 7800, "Well kept and ready to use.",
      "portable generator"),
  _D(["phone", "mobile", "electronics"], "Infinix Hot 30 Play", 1450, "Great condition. Price is slightly negotiable.",
      "Infinix smartphone"),
  _D(["car", "vehicle", "motor"], "Honda Fit 2013 hybrid", 72000, "Available in Lusaka. Delivery can be arranged.",
      "Honda Fit hybrid"),
  _D(["furniture", "sofa", "home"], "Wardrobe 3-door, solid wood", 3600, "Selling because I am upgrading.",
      "wooden wardrobe"),
  _D(["fashion", "clothing", "clothes"], "Kids school uniform set", 290, "Quality item at a fair price.",
      "school uniform clothing"),
  _D(["shoes", "footwear"], "Running shoes, size 44", 720, "Well kept and ready to use.",
      "running shoes"),
  _D(["electronics", "computer", "laptop"], "PlayStation 4 + 2 controllers", 4600, "Great condition. Price is slightly negotiable.",
      "PlayStation 4 console"),
  _D(["home", "garden", "household"], "Standing fan, quiet", 360, "Available in Lusaka. Delivery can be arranged.",
      "pedestal fan"),
  _D(["farm", "agri", "livestock"], "Knapsack sprayer 16L", 520, "Selling because I am upgrading.",
      "knapsack sprayer"),
  _D(["kitchen", "food"], "Cake baking tray set", 150, "Quality item at a fair price.",
      "baking tray"),
  _D(["tools", "building", "hardware"], "Builders wheelbarrow", 420, "Well kept and ready to use.",
      "wheelbarrow"),
  _D(["phone", "mobile", "electronics"], "Itel A60s budget phone", 780, "Great condition. Price is slightly negotiable.",
      "Android smartphone"),
  _D(["car", "vehicle", "motor"], "Suzuki Alto 2016 fuel saver", 48000, "Available in Lusaka. Delivery can be arranged.",
      "Suzuki Alto"),
  _D(["furniture", "sofa", "home"], "TV stand with storage", 1400, "Selling because I am upgrading.",
      "TV stand furniture"),
  _D(["fashion", "clothing", "clothes"], "Winter jacket, warm", 540, "Quality item at a fair price.",
      "winter jacket"),
  _D(["shoes", "footwear"], "Kids sneakers, size 30", 260, "Well kept and ready to use.",
      "children sneakers"),
  _D(["electronics", "computer", "laptop"], "Solar power kit 200W", 3800, "Great condition. Price is slightly negotiable.",
      "solar panel kit"),
  _D(["home", "garden", "household"], "Rechargeable lantern pack", 210, "Available in Lusaka. Delivery can be arranged.",
      "LED lantern"),
  _D(["farm", "agri", "livestock"], "Goat, healthy male", 1600, "Selling because I am upgrading.",
      "goat Africa"),
  _D(["kitchen", "food"], "Dinner set, 24 piece", 610, "Quality item at a fair price.",
      "dinnerware set plates"),
  _D(["tools", "building", "hardware"], "Toolbox set, 120 piece", 880, "Well kept and ready to use.",
      "toolbox tools"),
  _D(["phone", "mobile", "electronics"], "Google Pixel 6", 4300, "Great condition. Price is slightly negotiable.",
      "Google Pixel 6"),
  _D(["car", "vehicle", "motor"], "Toyota Vitz 2011", 55000, "Available in Lusaka. Delivery can be arranged.",
      "Toyota Vitz"),
  _D(["furniture", "sofa", "home"], "Office desk", 1100, "Selling because I am upgrading.",
      "office desk"),
  _D(["fashion", "clothing", "clothes"], "Chitenge fabric, 6 yards", 180, "Quality item at a fair price.",
      "African wax print fabric"),
  _D(["shoes", "footwear"], "Work boots, size 43", 560, "Well kept and ready to use.",
      "leather work boots"),
  _D(["electronics", "computer", "laptop"], "Dell desktop computer", 2700, "Great condition. Price is slightly negotiable.",
      "Dell desktop computer"),
  _D(["home", "garden", "household"], "Fridge, double door", 4100, "Available in Lusaka. Delivery can be arranged.",
      "refrigerator"),
  _D(["farm", "agri", "livestock"], "Onions, 10kg bag", 160, "Selling because I am upgrading.",
      "onions sack market"),
  _D(["kitchen", "food"], "Frying pan", 140, "Quality item at a fair price.",
      "frying pan"),
  _D(["tools", "building", "hardware"], "Angle grinder", 690, "Well kept and ready to use.",
      "angle grinder"),
  _D(["phone", "mobile", "electronics"], "Samsung Galaxy tablet", 3200, "Great condition. Price is slightly negotiable.",
      "Samsung Galaxy Tab"),
  _D(["car", "vehicle", "motor"], "Mazda Demio 2013", 61000, "Available in Lusaka. Delivery can be arranged.",
      "Mazda Demio"),
  _D(["furniture", "sofa", "home"], "Office chair, swivel", 750, "Selling because I am upgrading.",
      "office swivel chair"),
  _D(["fashion", "clothing", "clothes"], "Denim jeans", 220, "Quality item at a fair price.",
      "blue jeans"),
  _D(["shoes", "footwear"], "Sandals, size 40", 180, "Well kept and ready to use.",
      "leather sandals"),
  _D(["electronics", "computer", "laptop"], "Printer, all in one", 1300, "Great condition. Price is slightly negotiable.",
      "inkjet printer"),
  _D(["home", "garden", "household"], "Microwave oven", 980, "Available in Lusaka. Delivery can be arranged.",
      "microwave oven"),
  _D(["farm", "agri", "livestock"], "Groundnuts, 5kg", 190, "Selling because I am upgrading.",
      "groundnuts peanuts"),
  _D(["kitchen", "food"], "Pressure cooker", 520, "Quality item at a fair price.",
      "pressure cooker"),
  _D(["tools", "building", "hardware"], "Aluminium ladder", 760, "Well kept and ready to use.",
      "aluminium ladder"),
  _D(["phone", "mobile", "electronics"], "Wireless earbuds", 350, "Great condition. Price is slightly negotiable.",
      "wireless earbuds"),
  _D(["car", "vehicle", "motor"], "Toyota Land Cruiser Prado", 310000, "Available in Lusaka. Delivery can be arranged.",
      "Toyota Land Cruiser Prado"),
  _D(["furniture", "sofa", "home"], "Wooden bookshelf", 690, "Selling because I am upgrading.",
      "wooden bookshelf"),
  _D(["fashion", "clothing", "clothes"], "Wrist watch", 400, "Quality item at a fair price.",
      "wristwatch"),
  _D(["electronics", "computer", "laptop"], "Canon camera", 4900, "Well kept and ready to use.",
      "Canon DSLR camera"),
  _D(["home", "garden", "household"], "Electric iron", 170, "Great condition. Price is slightly negotiable.",
      "clothes iron"),
  _D(["farm", "agri", "livestock"], "Sweet potatoes, bag", 150, "Available in Lusaka. Delivery can be arranged.",
      "sweet potatoes"),
  _D(["kitchen", "food"], "Cutlery set", 210, "Selling because I am upgrading.",
      "cutlery set"),
  _D(["tools", "building", "hardware"], "Cement mixer", 8900, "Quality item at a fair price.",
      "concrete mixer"),
  _D(["phone", "mobile", "electronics"], "Power bank 20000mAh", 280, "Well kept and ready to use.",
      "power bank battery"),
  _D(["car", "vehicle", "motor"], "Motorbike 125cc", 9800, "Great condition. Price is slightly negotiable.",
      "125cc motorcycle"),
  _D(["furniture", "sofa", "home"], "Coffee table", 580, "Available in Lusaka. Delivery can be arranged.",
      "coffee table furniture"),
  _D(["fashion", "clothing", "clothes"], "Sunglasses", 120, "Selling because I am upgrading.",
      "sunglasses"),
  _D(["electronics", "computer", "laptop"], "Home theatre system", 2100, "Quality item at a fair price.",
      "home theater speakers"),
  _D(["home", "garden", "household"], "Vacuum cleaner", 850, "Well kept and ready to use.",
      "vacuum cleaner"),
  _D(["farm", "agri", "livestock"], "Point of lay hens, each", 110, "Great condition. Price is slightly negotiable.",
      "laying hens"),
  _D(["tools", "building", "hardware"], "Shovel and pick set", 230, "Available in Lusaka. Delivery can be arranged.",
      "shovel tool"),
  _D(["phone", "mobile", "electronics"], "Smart watch", 650, "Selling because I am upgrading.",
      "smartwatch wrist"),
  _D(["car", "vehicle", "motor"], "Mountain bicycle", 1700, "Quality item at a fair price.",
      "mountain bike"),
  _D(["electronics", "computer", "laptop"], "WiFi router", 420, "Well kept and ready to use.",
      "wireless router"),
  _D(["home", "garden", "household"], "Charcoal brazier", 130, "Great condition. Price is slightly negotiable.",
      "charcoal stove"),
  _D(["farm", "agri", "livestock"], "Water pump for irrigation", 2600, "Available in Lusaka. Delivery can be arranged.",
      "water pump engine"),
  _D(["phone", "mobile", "electronics"], "Samsung Galaxy S10", 3400, "Great condition. Price is slightly negotiable.",
      "Samsung Galaxy S10"),
  _D(["car", "vehicle", "motor"], "Toyota RAV4 2010", 115000, "Available in Lusaka. Delivery can be arranged.",
      "Toyota RAV4"),
  _D(["furniture", "sofa", "home"], "Single bed, wooden", 1600, "Selling because I am upgrading.",
      "wooden single bed"),
  _D(["fashion", "clothing", "clothes"], "Ladies church dress", 300, "Quality item at a fair price.",
      "women dress clothing"),
  _D(["shoes", "footwear"], "Football boots, size 42", 450, "Well kept and ready to use.",
      "football boots"),
  _D(["home", "garden", "household"], "Water dispenser", 760, "Great condition. Price is slightly negotiable.",
      "water dispenser"),
  _D(["farm", "agri", "livestock"], "Fresh cabbages, bag", 130, "Available in Lusaka. Delivery can be arranged.",
      "cabbages market"),
  _D(["tools", "building", "hardware"], "Cement, per bag", 175, "Selling because I am upgrading.",
      "cement bags"),
  _D(["phone", "mobile", "electronics"], "iPhone XR 128GB", 4600, "Quality item at a fair price.",
      "iPhone XR"),
  _D(["car", "vehicle", "motor"], "Mitsubishi Canter truck", 180000, "Well kept and ready to use.",
      "Mitsubishi Fuso Canter"),
  _D(["furniture", "sofa", "home"], "Plastic chairs, set of 6", 480, "Great condition. Price is slightly negotiable.",
      "plastic chairs"),
  _D(["fashion", "clothing", "clothes"], "Men's formal shirts", 150, "Available in Lusaka. Delivery can be arranged.",
      "dress shirt"),
  _D(["shoes", "footwear"], "Gumboots, size 41", 160, "Selling because I am upgrading.",
      "rubber boots"),
  _D(["home", "garden", "household"], "Sewing machine", 1450, "Quality item at a fair price.",
      "sewing machine"),
  _D(["farm", "agri", "livestock"], "Village chickens, each", 95, "Well kept and ready to use.",
      "free range chickens"),
  _D(["tools", "building", "hardware"], "Roofing sheets", 210, "Great condition. Price is slightly negotiable.",
      "corrugated iron roofing sheets"),
  _D(["phone", "mobile", "electronics"], "Nokia button phone", 250, "Available in Lusaka. Delivery can be arranged.",
      "Nokia mobile phone"),
  _D(["car", "vehicle", "motor"], "Toyota Hiace minibus", 165000, "Selling because I am upgrading.",
      "Toyota HiAce minibus"),
  _D(["furniture", "sofa", "home"], "Kitchen cabinet", 2200, "Quality item at a fair price.",
      "kitchen cabinet"),
  _D(["fashion", "clothing", "clothes"], "School backpack", 170, "Well kept and ready to use.",
      "school backpack"),
  _D(["shoes", "footwear"], "Ladies flat shoes", 190, "Great condition. Price is slightly negotiable.",
      "ballet flats shoes"),
  _D(["home", "garden", "household"], "Mosquito net, double", 120, "Available in Lusaka. Delivery can be arranged.",
      "mosquito net"),
  _D(["farm", "agri", "livestock"], "Pigs, weaners", 900, "Selling because I am upgrading.",
      "piglets farm"),
  _D(["tools", "building", "hardware"], "Burnt bricks, per 1000", 950, "Quality item at a fair price.",
      "clay bricks stack"),
  _D(["phone", "mobile", "electronics"], "Huawei P30 Lite", 2100, "Well kept and ready to use.",
      "Huawei P30"),
  _D(["car", "vehicle", "motor"], "Nissan X-Trail 2012", 98000, "Great condition. Price is slightly negotiable.",
      "Nissan X-Trail"),
  _D(["furniture", "sofa", "home"], "Wall mirror, large", 350, "Available in Lusaka. Delivery can be arranged.",
      "wall mirror"),
  _D(["fashion", "clothing", "clothes"], "Travel suitcase", 520, "Selling because I am upgrading.",
      "suitcase luggage"),
  _D(["shoes", "footwear"], "Canvas sneakers", 230, "Quality item at a fair price.",
      "canvas sneakers"),
  _D(["home", "garden", "household"], "Water storage tank", 1900, "Well kept and ready to use.",
      "plastic water tank"),
  _D(["farm", "agri", "livestock"], "Dried beans, 10kg", 340, "Great condition. Price is slightly negotiable.",
      "dried beans"),
  _D(["tools", "building", "hardware"], "Paint, 20 litres", 620, "Available in Lusaka. Delivery can be arranged.",
      "paint buckets"),
  _D(["phone", "mobile", "electronics"], "Phone charger, fast", 90, "Selling because I am upgrading.",
      "USB charger"),
  _D(["car", "vehicle", "motor"], "Car tyres, set of 4", 2400, "Quality item at a fair price.",
      "car tyres"),
  _D(["furniture", "sofa", "home"], "Curtains, pair", 260, "Well kept and ready to use.",
      "window curtains"),
  _D(["fashion", "clothing", "clothes"], "Head wrap, African print", 80, "Great condition. Price is slightly negotiable.",
      "African head wrap"),
  _D(["home", "garden", "household"], "Garden hose", 140, "Available in Lusaka. Delivery can be arranged.",
      "garden hose"),
  _D(["farm", "agri", "livestock"], "Honey, 1 litre", 110, "Selling because I am upgrading.",
      "honey jar"),
  _D(["tools", "building", "hardware"], "Circular saw", 1150, "Quality item at a fair price.",
      "circular saw"),
  _D(["phone", "mobile", "electronics"], "Headphones, wireless", 420, "Well kept and ready to use.",
      "wireless headphones"),
  _D(["car", "vehicle", "motor"], "Car battery 12V", 950, "Great condition. Price is slightly negotiable.",
      "car battery"),
  _D(["furniture", "sofa", "home"], "Floor carpet", 640, "Available in Lusaka. Delivery can be arranged.",
      "carpet rug"),
  _D(["fashion", "clothing", "clothes"], "Hoodie, unisex", 200, "Selling because I am upgrading.",
      "hoodie sweatshirt"),
  _D(["home", "garden", "household"], "Lawn mower", 2400, "Quality item at a fair price.",
      "lawn mower"),
  _D(["farm", "agri", "livestock"], "Bananas, bunch", 85, "Well kept and ready to use.",
      "banana bunch"),
  _D(["tools", "building", "hardware"], "Hand tool hammer", 95, "Great condition. Price is slightly negotiable.",
      "claw hammer"),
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
      // Skip titles you already have, so pressing Add again only fills gaps.
      final mine = List<Map<String, dynamic>>.from(await supabase
          .from('listings')
          .select('title')
          .eq('seller_id', uid));
      final have = mine.map((r) => r['title']).toSet();
      final usedPhotos = <String>{};
      var made = 0;
      var skipped = 0;
      for (var i = 0; i < _items.length; i++) {
        final d = _items[i];
        if (have.contains(d.title)) continue;
        if (mounted) setState(() => msg = 'Adding ${i + 1} of ${_items.length}...');
        Map<String, dynamic> cat = usable[i % usable.length];
        for (final c in usable) {
          final n = (c['name'] as String).toLowerCase();
          if (d.kw.any((w) => n.contains(w))) {
            cat = c;
            break;
          }
        }
        _Photo? photo;
        try {
          photo = await _findPhoto(d.search, usedPhotos);
        } catch (_) {}
        if (photo == null) {
          skipped++;
          continue;
        }
        final data = <String, dynamic>{
          'seller_id': uid,
          'category_id': cat['id'],
          'title': d.title,
          'description':
              '${d.desc}\nDemo listing, not for sale.\nPhoto: ${photo.credit}',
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
          final path = '$uid/$lid/demo.jpg';
          await supabase.storage.from('listing-images').uploadBinary(path, photo.bytes,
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
      if (mounted) setState(() => msg = 'Done. Added $made demo listings. Pull down on Home to refresh.'
          '${skipped > 0 ? '\n$skipped had no photo yet. Press Add again to retry them.' : ''}');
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
