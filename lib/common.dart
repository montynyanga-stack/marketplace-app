import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final supabase = Supabase.instance.client;

String priceText(Map<String, dynamic> l) {
  final p = (l['price'] as num).toDouble();
  if (p == 0) return 'Ask for price';
  final s = p == p.roundToDouble() ? p.toStringAsFixed(0) : p.toStringAsFixed(2);
  return '${l['currency_code'] ?? 'ZMW'} $s';
}

// Kept short to save data. Includes images for the grid.
const listingCols =
    'id, title, price, currency_code, sale_type, min_order_quantity, unit_label, listing_images(storage_path, display_order)';

List<String> photoUrls(Map<String, dynamic> x) {
  final imgs = (x['listing_images'] as List?) ?? [];
  final sorted = [...imgs]..sort((a, b) => (a['display_order'] ?? 0).compareTo(b['display_order'] ?? 0));
  return sorted.map((e) => supabase.storage.from('listing-images').getPublicUrl(e['storage_path'] as String)).toList();
}

class Photo extends StatelessWidget {
  final String? url;
  const Photo({super.key, this.url});

  @override
  Widget build(BuildContext context) {
    if (url == null) {
      return Container(color: Colors.grey.shade300, child: const Center(child: Icon(LucideIcons.image, color: Colors.grey)));
    }
    return Image.network(
      url!,
      fit: BoxFit.cover,
      cacheWidth: 600,
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : Container(
              color: Colors.grey.shade400,
              child: const Center(
                  child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2)))),
      errorBuilder: (_, __, ___) => Container(color: Colors.grey.shade300, child: const Center(child: Icon(LucideIcons.imageOff, color: Colors.grey))),
    );
  }
}

class PhotoGallery extends StatelessWidget {
  final List<String> urls;
  const PhotoGallery({super.key, required this.urls});

  @override
  Widget build(BuildContext context) {
    if (urls.isEmpty) {
      return Container(color: Colors.grey.shade300, child: const Center(child: Icon(LucideIcons.image, color: Colors.grey, size: 48)));
    }
    return PageView.builder(
      itemCount: urls.length,
      itemBuilder: (_, i) => Photo(url: urls[i]),
    );
  }
}

class FavState extends ChangeNotifier {
  final Set<String> ids = {};

  Future<void> load() async {
    try {
      final rows = await supabase.from('favourites').select('listing_id');
      ids
        ..clear()
        ..addAll(rows.map((r) => r['listing_id'] as String));
      notifyListeners();
    } catch (_) {}
  }

  Future<String?> toggle(String listingId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return 'Please log in.';
    final had = ids.contains(listingId);
    if (had) {
      ids.remove(listingId);
    } else {
      ids.add(listingId);
    }
    notifyListeners();
    try {
      if (had) {
        await supabase
            .from('favourites')
            .delete()
            .eq('user_id', uid)
            .eq('listing_id', listingId);
      } else {
        await supabase
            .from('favourites')
            .insert({'user_id': uid, 'listing_id': listingId});
      }
      return null;
    } catch (e) {
      if (had) {
        ids.add(listingId);
      } else {
        ids.remove(listingId);
      }
      notifyListeners();
      return 'Could not update favourite: $e';
    }
  }
}

final favs = FavState();


/// Logs the person out if the app has not been opened for 5 days.
Future<void> checkInactivity() async {
  try {
    final p = await SharedPreferences.getInstance();
    final last = p.getInt('last_active');
    final now = DateTime.now().millisecondsSinceEpoch;
    const limit = 5 * 24 * 60 * 60 * 1000;
    if (last != null &&
        supabase.auth.currentSession != null &&
        now - last > limit) {
      await supabase.auth.signOut();
    }
    await p.setInt('last_active', now);
  } catch (_) {}
}
